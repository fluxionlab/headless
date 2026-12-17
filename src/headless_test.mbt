///|
priv struct FacadeRow {
  id : Int32
  label : String
}

///|
fn facade_row(id : Int32, label : String) -> FacadeRow {
  { id, label, }
}

///|
fn facade_row_eq(a : FacadeRow, b : FacadeRow) -> Bool {
  a.id == b.id && a.label == b.label
}

///|
priv struct ClosureEditCmd {
  before : String
  after : String
  apply_undo : () -> Unit
  apply_redo : () -> Unit
}

///|
fn make_edit_cmd(
  doc : Ref[String],
  before : String,
  after : String,
) -> ClosureEditCmd {
  {
    before,
    after,
    apply_undo: fn() { doc.val = before },
    apply_redo: fn() { doc.val = after },
  }
}

///|
fn next_prng(state : Ref[UInt32]) -> UInt32 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state.val = x
  x
}

///|
fn rand_bound(state : Ref[UInt32], bound : Int32) -> Int32 {
  let raw = (next_prng(state) % bound.reinterpret_as_uint()).reinterpret_as_int()
  if raw < 0 {
    -raw % bound
  } else {
    raw
  }
}

///|
test "workspace smoke check with @delta runtime" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let items = @delta.rx_list(rt, [1, 2, 3])
    assert_eq(items.peek_length(), 3)
  })
  scope.dispose()
  assert_eq(@headless.version(), "0.1.0")
  assert_true(rt.diagnostics().is_clean())
}

///|
test "facade completeness: all 5 subpackages accessible via @headless" {
  assert_eq(@headless.version(), "0.1.0")

  // 1. FenwickHeights, FenwickSizes alias, SpanMaxTree (+ query_max), scroll anchor,
  //    sanitize_size, validate_reorder_info
  assert_eq(@headless.sanitize_size(-5.0), 0.0)
  assert_eq(@headless.sanitize_size(0.0 / 0.0), 0.0)
  assert_eq(@headless.sanitize_size(24.5), 24.5)

  let fh = @headless.FenwickHeights::new(4, 20.0)
  assert_eq(fh.length(), 4)
  assert_eq(fh.total_size(), 80.0)
  assert_eq(fh.index_at_offset(25.0), 1)
  assert_eq(fh.visible_range(10.0, 35.0, overscan=0), (0, 3))

  let fs : @headless.FenwickSizes = @headless.FenwickSizes::from_sizes([
    16.0, 24.0, 32.0, 40.0,
  ])
  let fs_as_heights : @headless.FenwickHeights = fs
  assert_eq(fs_as_heights.length(), 4)
  assert_eq(fs_as_heights.total_size(), 112.0)
  assert_true(fs.set_size(1, 30.0))
  assert_eq(fs.offset_of(2), 46.0)
  assert_eq(fs.visible_range(10.0, 40.0, overscan=0), (0, 3))
  let fs_uniform = @headless.FenwickSizes::new(3, 12.0)
  assert_eq(fs_uniform.total_size(), 36.0)

  let smt = @headless.SpanMaxTree::new(4, 100.0)
  assert_true(smt.set_span(2, 260.0))
  assert_eq(smt.max_span(), 260.0)
  assert_eq(smt.query_max(0, 2), 100.0)
  assert_eq(smt.query_max(2, 4), 260.0)
  assert_eq(smt.query_max(0, 4), 260.0)
  assert_eq(smt.query_max(3, 3), 0.0)

  let adj = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=40.0,
    anchor_old_offset=40.0,
    anchor_new_offset=64.0,
    max_scroll=200.0,
    preserve_at_top=true,
  )
  assert_eq(adj, 64.0)

  let valid_swap = @delta.ReorderInfo::from_swap(0, 3, 1)
  assert_true(@headless.validate_reorder_info(valid_swap, 4) is Ok(_))
  assert_true(@headless.validate_reorder_info(valid_swap, 2) is Err(_))
  assert_true(@headless.validate_reorder_info(valid_swap, 0) is Err(_))

  // 2. KeyedReconciler, TreeProjection, ReconcileError variants, stats & diagnostics
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let dead_scope = rt.create_scope()
  dead_scope.dispose()

  let rows = owner.with_scope(() => {
    @delta.rx_list(rt, [facade_row(1, "one"), facade_row(2, "two")])
  })
  assert_true(
    @headless.KeyedReconciler::try_new(
      rt,
      owner=dead_scope,
      source=rows,
      key_of=fn(r) { r.id },
      mount=fn(_ctx) { () },
    )
    is Err(@headless.ReconcileError::ParentScopeDisposed),
  )

  let seen_keys : Array[Int32] = []
  let reconciler = @headless.KeyedReconciler::try_new(
    rt,
    owner~,
    source=rows,
    key_of=fn(r) { r.id },
    mount=fn(ctx : @headless.KeyedMountCtx[FacadeRow, Int32]) {
      seen_keys.push(ctx.key)
    },
    item_eq=facade_row_eq,
  ).unwrap()
  assert_eq(seen_keys, [1, 2])
  let entry1 : @headless.MountedEntry = reconciler.entry(1).unwrap()
  assert_true(entry1.is_alive)
  let rstats : @headless.ReconcilerStats = reconciler.stats()
  assert_eq(rstats.mounted_count, 2)
  let rdiag : @headless.RetainedDiagnostics = reconciler.diagnostics()
  assert_true(!rdiag.is_clean())

  let root_input : @headless.TreeNodeInput[String, String] = @headless.TreeNodeInput::new(
    key="root",
    data="Root",
    expanded=true,
    children=[@headless.TreeNodeInput::new(key="leaf", data="Leaf")],
  )
  let tree = @headless.TreeProjection::try_new(rt, owner~, roots=[root_input]).unwrap()
  let snap : @headless.TreeNodeSnapshot[String, String] = tree
    .node_snapshot("leaf")
    .unwrap()
  assert_eq(snap.depth, 1)
  assert_true(snap.visible)
  let flat_node : @headless.FlattenedTreeNode[String, String] = tree
    .target()
    .peek_at(1)
    .unwrap()
  assert_eq(flat_node.key, "leaf")
  let tstats : @headless.TreeProjectionStats = tree.stats()
  assert_eq(tstats.visible_count, 2)
  assert_true(
    tree.expand("missing") is Err(@headless.ReconcileError::NodeNotFound(_)),
  )
  assert_true(
    tree.insert_subtree(
      parent="root",
      index=99,
      @headless.TreeNodeInput::new(key="bad", data="Bad"),
    )
    is Err(@headless.ReconcileError::InvalidIndex(_)),
  )
  assert_true(
    tree.insert_subtree(@headless.TreeNodeInput::new(key="root", data="Dup"))
    is Err(@headless.ReconcileError::DuplicateKey(_)),
  )
  let bad_patch_err : @headless.ReconcileError[Int32] = @headless.ReconcileError::InvalidPatch(
    "probe",
  )
  assert_true(bad_patch_err is @headless.ReconcileError::InvalidPatch(_))

  let key_tree : @headless.TreeKeyProjection[String, String] = @headless.TreeKeyProjection::try_new(
    rt,
    owner~,
    roots=[
      @headless.TreeNodeInput::new(
        key="k-root",
        data="KeyRoot",
        expanded=false,
        children=[@headless.TreeNodeInput::new(key="k-leaf", data="KeyLeaf")],
      ),
    ],
  ).unwrap()
  assert_eq(key_tree.visible_keys(), ["k-root"])
  assert_eq(key_tree.expand_all(), Ok(()))
  assert_eq(key_tree.visible_keys(), ["k-root", "k-leaf"])
  assert_eq(key_tree.depth("k-leaf"), Some(1))
  assert_true(!key_tree.diagnostics().is_clean())

  // 3. All 27 UTF-16 pure functions
  let text = "a\r\n🚀世界"
  let len = @headless.utf16_len(text)
  assert_eq(len, 7)
  assert_true(@headless.is_high_surrogate(0xD83D))
  assert_true(@headless.is_low_surrogate(0xDE80))
  assert_eq(@headless.clamp_offset(text, -5), 0)
  assert_eq(@headless.clamp_offset(text, 99), len)
  assert_true(@headless.is_valid_offset(text, 3))
  assert_true(!@headless.is_valid_offset(text, 4)) // inside surrogate pair
  assert_eq(@headless.snap_offset_down(text, 4), 3)
  assert_eq(@headless.snap_offset_up(text, 4), 5)
  assert_eq(@headless.next_code_point_offset(text, 3), 5)
  assert_eq(@headless.prev_code_point_offset(text, 5), 3)
  assert_true(@headless.is_grapheme_boundary(text, 1))
  assert_true(!@headless.is_grapheme_boundary(text, 2)) // inside CRLF
  assert_eq(@headless.snap_grapheme_down(text, 2), 1)
  assert_eq(@headless.snap_grapheme_up(text, 2), 3)
  assert_eq(@headless.next_grapheme_offset(text, 1), 3)
  assert_eq(@headless.prev_grapheme_offset(text, 3), 1)
  assert_eq(@headless.grapheme_count(text), 5)
  assert_eq(@headless.line_start_offset(text, 5), 3)
  assert_eq(@headless.line_end_offset(text, 0), 1)
  assert_eq(@headless.slice_utf16(text, 3, 5), "🚀")
  assert_eq(@headless.slice_utf16_codepoints("e\u{0301}x", 0, 1), "e")
  assert_eq(@headless.slice_utf16_codepoints(text, 3, 4), "🚀")
  assert_eq(@headless.replace_utf16_range(text, 4, 5, "✨"), "a\r\n✨世界")
  assert_eq(@headless.sanitize_single_line("a\r\nb\nc\rd"), "abcd")
  let zwj_lines = "a\r\n👨‍👩‍👧‍👦世界\nend"
  assert_eq(@headless.cluster_column_on_line(zwj_lines, 15), 2)
  assert_eq(@headless.offset_at_cluster_column(zwj_lines, 3, 16, 1), 14)
  assert_eq(@headless.offset_at_cluster_column(zwj_lines, 3, 16, 2), 15)
  assert_eq(@headless.word_range_at("foo 世界!", 1), (0, 3))
  assert_eq(@headless.word_range_at("foo 世界!", 5), (4, 6))
  assert_eq(@headless.next_word_offset("foo 世界", 0), 3)
  assert_eq(@headless.prev_word_offset("foo 世界", 6), 4)
  assert_eq(@headless.saturating_range_end(2147483640, 100, max_len=len), len)

  // 4. UndoStack & UndoDiagnostics
  let dead_undo : @headless.UndoStack[Int32]? = @headless.UndoStack::try_new(
    rt,
    owner=dead_scope,
  )
  assert_true(dead_undo is None)
  let stack : @headless.UndoStack[Int32] = @headless.UndoStack::try_new(
    rt,
    owner~,
    max_entries=8,
  ).unwrap()
  assert_true(stack.push(42))
  let udiag_live : @headless.UndoDiagnostics = stack.diagnostics()
  assert_eq(udiag_live.retained_undo_entries, 1)
  assert_true(!udiag_live.is_clean())

  // 5. Overlay geometry types, enums, and functions
  assert_eq(@headless.sanitize_finite(0.0 / 0.0, fallback=3.0), 3.0)
  assert_eq(@headless.sanitize_non_negative(-12.0), 0.0)
  let placements = @headless.OverlayPlacement::all()
  assert_eq(placements.length(), 12)
  assert_eq(
    @headless.OverlayPlacement::TopStart.flip_main(),
    @headless.OverlayPlacement::BottomStart,
  )
  assert_eq(
    @headless.OverlayPlacement::TopStart.flip_cross(),
    @headless.OverlayPlacement::TopEnd,
  )
  assert_true(!@headless.FlipAxisPolicy::None.allows_main())
  assert_true(@headless.FlipAxisPolicy::MainOnly.allows_main())
  assert_true(@headless.FlipAxisPolicy::CrossOnly.allows_cross())
  assert_true(@headless.FlipAxisPolicy::Both.allows_main())

  let rect_z = @headless.OverlayRect::zero()
  let size_z = @headless.OverlaySize::zero()
  let edges_z = @headless.OverlayEdges::zero()
  assert_true(rect_z.is_empty() && size_z.is_empty() && edges_z.top() == 0.0)

  let res : @headless.OverlayLayoutResult = @headless.compute_overlay_layout(
    @headless.OverlayRect::from_origin_size(
      100.0,
      100.0,
      @headless.OverlaySize::new(60.0, 24.0),
    ),
    @headless.OverlaySize::new(120.0, 80.0),
    @headless.OverlayRect::new(0.0, 0.0, 600.0, 400.0),
    placement=@headless.OverlayPlacement::BottomCenter,
    viewport_padding=@headless.OverlayEdges::symmetric(
      horizontal=8.0,
      vertical=8.0,
    ),
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_eq(res.resolved_placement, @headless.OverlayPlacement::BottomCenter)
  let pt_res = @headless.compute_overlay_layout_for_point(
    200.0,
    180.0,
    @headless.OverlaySize::new(100.0, 60.0),
    @headless.OverlayRect::new(0.0, 0.0, 600.0, 400.0),
    viewport_padding=@headless.OverlayEdges::new(
      top=4.0,
      right=4.0,
      bottom=4.0,
      left=4.0,
    ),
    main_axis_fit=@headless.MainAxisFitPolicy::Shift,
  )
  assert_true(pt_res.rect.width() == 100.0 && pt_res.rect.height() == 60.0)

  let tight_vp = @headless.OverlayRect::new(0.0, 0.0, 400.0, 200.0)
  let mid_anchor = @headless.OverlayRect::new(160.0, 90.0, 80.0, 20.0)
  let tall_menu = @headless.OverlaySize::new(120.0, 140.0)
  let tight_pad = @headless.OverlayEdges::all(8.0)
  let shift_res = @headless.compute_overlay_layout(
    mid_anchor,
    tall_menu,
    tight_vp,
    placement=@headless.OverlayPlacement::BottomCenter,
    viewport_padding=tight_pad,
    flip=@headless.FlipAxisPolicy::Both,
    main_axis_fit=@headless.MainAxisFitPolicy::Shift,
  )
  let shrink_res = @headless.compute_overlay_layout(
    mid_anchor,
    tall_menu,
    tight_vp,
    placement=@headless.OverlayPlacement::BottomCenter,
    viewport_padding=tight_pad,
    flip=@headless.FlipAxisPolicy::Both,
    main_axis_fit=@headless.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(shift_res.rect.height(), 140.0)
  assert_eq(shrink_res.rect.height(), 82.0)
  assert_eq(shrink_res.max_size.height(), 82.0)
  let shrink_pt = @headless.compute_overlay_layout_for_point(
    200.0,
    100.0,
    tall_menu,
    tight_vp,
    placement=@headless.OverlayPlacement::BottomCenter,
    viewport_padding=tight_pad,
    main_axis_fit=@headless.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(shrink_pt.rect.height(), 92.0)

  // Clean disposal across all runtime-bound instances
  owner.dispose()
  assert_true(reconciler.diagnostics().is_clean())
  assert_true(tree.diagnostics().is_clean())
  assert_true(key_tree.diagnostics().is_clean())
  assert_true(stack.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "integration: 100k virtual list, tree projection, utf16 undo, and 12-placement overlay" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // =========================================================================
  // 1. 100,000-item variable-height FenwickHeights + SpanMaxTree + Anchor Math
  // =========================================================================
  let item_count : Int32 = 100000
  let sizes : Array[Double] = Array(capacity=item_count)
  let spans : Array[Double] = Array(capacity=item_count)
  for i = 0; i < item_count; i = i + 1 {
    sizes.push(24.0 + (i % 5 * 6).to_double()) // 24, 30, 36, 42, 48 (cycle sum = 180)
    spans.push(200.0 + (i % 7 * 35).to_double())
  }
  spans[99500] = 1280.0 // offscreen ultra-wide row driving horizontal scroll extent

  let heights = @headless.FenwickHeights::from_sizes(sizes)
  let span_tree = @headless.SpanMaxTree::from_spans(spans)
  assert_eq(heights.length(), 100000)
  assert_eq(span_tree.length(), 100000)
  assert_eq(heights.total_size(), 3600000.0)
  assert_eq(span_tree.max_span(), 1280.0)

  let anchor_idx : Int32 = 50000
  let anchor_old = heights.offset_of(anchor_idx)
  assert_eq(anchor_old, 1800000.0)
  assert_eq(heights.index_at_offset(anchor_old), anchor_idx)
  assert_eq(heights.index_at_offset(anchor_old + 12.0), anchor_idx)

  let viewport_h = 640.0
  let (vis_start, vis_end) = heights.visible_range(
    anchor_old,
    viewport_h,
    overscan=4,
  )
  assert_eq(vis_start, anchor_idx - 4)
  assert_true(vis_end > anchor_idx + 12)
  assert_true(vis_end - vis_start >= 20 && vis_end - vis_start <= 48)

  // Grow a row above the anchor by +36.0 and verify zero-jump scroll adjustment
  let above_idx : Int32 = 49990
  let above_old = heights.size_at(above_idx).unwrap()
  assert_true(heights.set_size(above_idx, above_old + 36.0))
  let anchor_after_grow = heights.offset_of(anchor_idx)
  assert_eq(anchor_after_grow, anchor_old + 36.0)
  let scroll_after_grow = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=anchor_old,
    anchor_old_offset=anchor_old,
    anchor_new_offset=anchor_after_grow,
    max_scroll=heights.total_size() - viewport_h,
  )
  assert_eq(scroll_after_grow, anchor_old + 36.0)

  // Head-prepend 2 rows (including a wider span) and verify anchor compensation
  assert_true(heights.splice(0, 0, [44.0, 56.0]))
  assert_true(span_tree.splice(0, 0, [320.0, 1440.0]))
  assert_eq(heights.length(), 100002)
  assert_eq(span_tree.length(), 100002)
  assert_eq(span_tree.max_span(), 1440.0)
  let shifted_anchor = anchor_idx + 2
  let anchor_after_prepend = heights.offset_of(shifted_anchor)
  assert_eq(anchor_after_prepend, anchor_after_grow + 100.0)
  let scroll_after_prepend = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll_after_grow,
    anchor_old_offset=anchor_after_grow,
    anchor_new_offset=anchor_after_prepend,
    max_scroll=heights.total_size() - viewport_h,
  )
  assert_eq(scroll_after_prepend, anchor_old + 136.0)

  // At scroll 0: preserve_at_top=false stays pinned at 0.0; preserve_at_top=true compensates +100.0
  let top_pinned = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=0.0,
    anchor_old_offset=0.0,
    anchor_new_offset=100.0,
    max_scroll=heights.total_size() - viewport_h,
    preserve_at_top=false,
  )
  assert_eq(top_pinned, 0.0)
  let top_preserved = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=0.0,
    anchor_old_offset=0.0,
    anchor_new_offset=100.0,
    max_scroll=heights.total_size() - viewport_h,
    preserve_at_top=true,
  )
  assert_eq(top_preserved, 100.0)

  // Shrinking the prepended wide row restores offscreen 99502's 1280.0 max span
  assert_true(span_tree.set_span(1, 360.0))
  assert_eq(span_tree.max_span(), 1280.0)

  // =========================================================================
  // 2. Viewport-Slice KeyedReconciler (same-batch survival, Reorder, SetAt, Dup)
  // =========================================================================
  let slice_rows : Array[FacadeRow] = []
  for idx = vis_start; idx < vis_end; idx = idx + 1 {
    slice_rows.push(facade_row(idx, "row-\{idx}"))
  }
  let viewport_list = owner.with_scope(() => @delta.rx_list(rt, slice_rows))

  let unmounted_keys : Array[Int32] = []
  let cleanup_keys : Array[Int32] = []
  let reconcile_errors : Array[@headless.ReconcileError[Int32]] = []
  let mounted_items : Map[Int32, @delta.Atom[FacadeRow]] = Map([])
  let mounted_indices : Map[Int32, @delta.Atom[Int32]] = Map([])

  let reconciler = @headless.KeyedReconciler::try_new(
    rt,
    owner~,
    source=viewport_list,
    key_of=fn(r) { r.id },
    mount=fn(ctx) {
      mounted_items.set(ctx.key, ctx.item)
      mounted_indices.set(ctx.key, ctx.index)
      let k = ctx.key
      ctx.scope.on_cleanup(fn() { cleanup_keys.push(k) })
    },
    item_eq=facade_row_eq,
    on_unmount=fn(k, _sid) { unmounted_keys.push(k) },
    on_error=fn(e) { reconcile_errors.push(e) },
  ).unwrap()

  let slice_len = vis_end - vis_start
  assert_eq(reconciler.length(), slice_len)

  // Same-batch remove + reinsert: moved_key keeps ScopeId, evicted_key unmounts
  let moved_key = vis_start + 3
  let evicted_key = vis_start + 4
  let brand_new_key : Int32 = 200001
  let moved_scope_before = reconciler.entry(moved_key).unwrap().scope_id
  let survivor_key = vis_start
  let survivor_scope_before = reconciler.entry(survivor_key).unwrap().scope_id

  @delta.batch(rt, () => {
    ignore(viewport_list.splice(3, 2)) // removes moved_key and evicted_key
    ignore(
      viewport_list.splice(0, 0, inserted=[
        facade_row(moved_key, "row-\{moved_key}-moved"),
        facade_row(brand_new_key, "row-new"),
      ]),
    )
  })
  assert_eq(reconciler.length(), slice_len)
  assert_eq(reconciler.entry(moved_key).unwrap().scope_id, moved_scope_before)
  assert_eq(
    reconciler.entry(survivor_key).unwrap().scope_id,
    survivor_scope_before,
  )
  assert_eq(mounted_indices.get(moved_key).unwrap().peek(), 0)
  assert_eq(
    mounted_items.get(moved_key).unwrap().peek().label,
    "row-\{moved_key}-moved",
  )
  assert_true(reconciler.contains_key(brand_new_key))
  assert_true(!reconciler.contains_key(evicted_key))
  assert_eq(unmounted_keys, [evicted_key])
  assert_eq(cleanup_keys, [evicted_key])

  // Reorder (swap + reposition) preserves all ScopeIds with zero unmounts
  let key_at_1 = reconciler.key_at(1).unwrap()
  let key_at_6 = reconciler.key_at(6).unwrap()
  let sid_1 = reconciler.entry(key_at_1).unwrap().scope_id
  let sid_6 = reconciler.entry(key_at_6).unwrap().scope_id
  let moves_before = reconciler.stats().total_moves
  viewport_list.swap(1, 6)
  assert_eq(reconciler.key_at(1), Some(key_at_6))
  assert_eq(reconciler.key_at(6), Some(key_at_1))
  assert_eq(reconciler.entry(key_at_1).unwrap().scope_id, sid_1)
  assert_eq(reconciler.entry(key_at_6).unwrap().scope_id, sid_6)
  viewport_list.reposition(6, 1, limit=1)
  assert_eq(reconciler.key_at(1), Some(key_at_1))
  assert_eq(reconciler.entry(key_at_1).unwrap().scope_id, sid_1)
  assert_eq(reconciler.entry(key_at_6).unwrap().scope_id, sid_6)
  assert_true(reconciler.stats().total_moves > moves_before)
  assert_eq(unmounted_keys.length(), 1)

  // SetAt updates item payload in place while keeping ScopeId intact
  let key_at_2 = reconciler.key_at(2).unwrap()
  let sid_2 = reconciler.entry(key_at_2).unwrap().scope_id
  let updates_before = reconciler.stats().total_updates
  viewport_list.set(2, facade_row(key_at_2, "row-in-place-edit"))
  assert_eq(reconciler.entry(key_at_2).unwrap().scope_id, sid_2)
  assert_eq(
    mounted_items.get(key_at_2).unwrap().peek().label,
    "row-in-place-edit",
  )
  assert_eq(reconciler.stats().total_updates, updates_before + 1)

  // Duplicate key batch is atomically rejected, preserving ScopeIds & rolling back
  let active_scopes_before_dup = rt.diagnostics().active_scopes
  viewport_list.push(facade_row(moved_key, "duplicate-row"))
  assert_eq(
    reconciler.last_error(),
    Some(@headless.ReconcileError::DuplicateKey(moved_key)),
  )
  assert_eq(reconcile_errors.length(), 1)
  assert_eq(reconciler.length(), slice_len)
  assert_eq(reconciler.entry(moved_key).unwrap().scope_id, moved_scope_before)
  assert_eq(rt.diagnostics().active_scopes, active_scopes_before_dup)

  // Repair source by removing duplicate tail and resync cleanly
  ignore(viewport_list.pop())
  assert_true(reconciler.resync() is Ok(_))
  assert_eq(reconciler.length(), slice_len)
  assert_eq(reconciler.entry(moved_key).unwrap().scope_id, moved_scope_before)

  // =========================================================================
  // 3. Collapsible Hierarchical TreeProjection (O(|Δ_visible|) local Splices)
  // =========================================================================
  let tree = @headless.TreeProjection::try_new(rt, owner~, roots=[
    @headless.TreeNodeInput::new(
      key="workspace",
      data="Workspace",
      expanded=true,
      children=[
        @headless.TreeNodeInput::new(key="src", data="src/", expanded=false, children=[
          @headless.TreeNodeInput::new(
            key="src/fenwick",
            data="fenwick",
            expanded=true,
            children=[
              @headless.TreeNodeInput::new(
                key="src/fenwick/heights.mbt",
                data="heights.mbt",
              ),
              @headless.TreeNodeInput::new(
                key="src/fenwick/span.mbt",
                data="span.mbt",
              ),
            ],
          ),
          @headless.TreeNodeInput::new(key="src/reconcile", data="reconcile"),
        ]),
        @headless.TreeNodeInput::new(key="readme", data="README.mbt.md"),
      ],
    ),
    @headless.TreeNodeInput::new(key="docs", data="docs/", expanded=false, children=[
      @headless.TreeNodeInput::new(key="docs/arch", data="arch.md"),
    ]),
  ]).unwrap()

  assert_eq(tree.visible_keys(), ["workspace", "src", "readme", "docs"])
  // Collapsed branches retain zero visible scopes/subscriptions
  assert_true(tree.visible_scope_id("src/fenwick") is None)
  assert_true(tree.visible_scope_id("src/fenwick/heights.mbt") is None)
  assert_true(tree.visible_scope_id("docs/arch") is None)
  let collapsed_tree_scopes = tree.diagnostics().active_scopes

  let splice_events : Array[(Int32, Int32, Int32)] = [] // (start, del, ins)
  let non_splice_events : Ref[Int32] = Ref(0)
  let _tree_sub = owner.with_scope(() => {
    tree
    .target()
    .on_change(fn(patches) {
      for p in patches {
        match p {
          @delta.ListPatch::Splice(start~, delete_count~, inserted~, ..) =>
            splice_events.push((start, delete_count, inserted.length()))
          _ => non_splice_events.val += 1
        }
      }
    })
  })

  // Expand "src" -> inserts 4 visible descendants locally at index 2
  assert_eq(tree.expand("src"), Ok(true))
  assert_eq(non_splice_events.val, 0)
  assert_eq(splice_events, [(2, 0, 4)])
  assert_eq(tree.visible_keys(), [
    "workspace", "src", "src/fenwick", "src/fenwick/heights.mbt", "src/fenwick/span.mbt",
    "src/reconcile", "readme", "docs",
  ])
  assert_true(tree.visible_scope_id("src/fenwick/heights.mbt") is Some(_))
  assert_eq(tree.diagnostics().active_scopes, collapsed_tree_scopes + 4)

  // update_data updates visible node's Atom in place with zero Splice emissions
  let splices_before_update = splice_events.length()
  assert_eq(
    tree.update_data("src/fenwick/heights.mbt", "heights_v2.mbt"),
    Ok(()),
  )
  assert_eq(splice_events.length(), splices_before_update)
  assert_eq(tree.target().peek_at(3).unwrap().data.peek(), "heights_v2.mbt")
  assert_eq(tree.stats().update_ops, 1)

  // Collapse "src" -> removes exactly the 4 descendants locally and disposes their scopes
  assert_eq(tree.collapse("src"), Ok(true))
  assert_eq(non_splice_events.val, 0)
  assert_eq(splice_events, [(2, 0, 4), (2, 4, 0)])
  assert_eq(tree.visible_keys(), ["workspace", "src", "readme", "docs"])
  assert_true(tree.visible_scope_id("src/fenwick") is None)
  assert_true(tree.visible_scope_id("src/fenwick/heights.mbt") is None)
  assert_eq(tree.diagnostics().active_scopes, collapsed_tree_scopes)

  // =========================================================================
  // 4. UTF-16 Text Clusters (Surrogates, ZWJ, CRLF, CJK/ASCII) + UndoStack
  // =========================================================================
  let base_text = "Hello 世界!\r\n🚀👨‍👩‍👧‍👦 代码_edit"
  let total_u16 = @headless.utf16_len(base_text)

  // CRLF is at indices [9, 11)
  assert_eq(@headless.line_end_offset(base_text, 0), 9)
  assert_eq(@headless.next_grapheme_offset(base_text, 9), 11)
  assert_eq(@headless.snap_grapheme_down(base_text, 10), 9)
  assert_eq(@headless.snap_grapheme_up(base_text, 10), 11)
  assert_eq(@headless.line_start_offset(base_text, 15), 11)

  // Surrogate pair "🚀" is at [11, 13); never split
  assert_true(!@headless.is_valid_offset(base_text, 12))
  assert_eq(@headless.snap_offset_down(base_text, 12), 11)
  assert_eq(@headless.snap_offset_up(base_text, 12), 13)
  assert_eq(@headless.slice_utf16(base_text, 11, 13), "🚀")

  // ZWJ family emoji "👨‍👩‍👧‍👦" starts at 13 (11 UTF-16 code units -> [13, 24))
  let zwj_start : Int32 = 13
  let zwj_end = @headless.next_grapheme_offset(base_text, zwj_start)
  assert_eq(zwj_end, 24)
  assert_eq(
    @headless.slice_utf16(base_text, zwj_start, zwj_end),
    "👨‍👩‍👧‍👦",
  )
  assert_eq(@headless.prev_grapheme_offset(base_text, zwj_end), zwj_start)
  assert_eq(@headless.snap_grapheme_down(base_text, zwj_start + 5), zwj_start)
  assert_eq(@headless.snap_grapheme_up(base_text, zwj_start + 5), zwj_end)

  // CJK + ASCII word boundaries
  assert_eq(@headless.next_word_offset(base_text, 0), 5) // "Hello"
  assert_eq(@headless.next_word_offset(base_text, 6), 8) // "世界"
  assert_eq(@headless.prev_word_offset(base_text, 8), 6)
  let tail_word_start = @headless.prev_word_offset(base_text, total_u16)
  assert_eq(
    @headless.slice_utf16(base_text, tail_word_start, total_u16),
    "_edit",
  )
  let cjk_word_start = @headless.prev_word_offset(base_text, tail_word_start)
  assert_eq(
    @headless.slice_utf16(base_text, cjk_word_start, tail_word_start),
    "代码",
  )

  // Saturating range end protects against Int32 overflow
  assert_eq(
    @headless.saturating_range_end(2147483640, 200, max_len=total_u16),
    total_u16,
  )

  // Scope-bound UndoStack with closure-capturing commands, coalescing, reentrancy guard & eviction
  let doc : Ref[String] = Ref(base_text)
  let released_cmds : Ref[Int32] = Ref(0)
  let undo_stack : @headless.UndoStack[ClosureEditCmd] = @headless.UndoStack::try_new(
    rt,
    owner~,
    max_entries=3,
    coalesce_window_ms=400.0,
    coalesce=fn(prev, next) {
      Some(make_edit_cmd(doc, prev.before, next.after))
    },
    on_release=fn(_cmd) { released_cmds.val += 1 },
  ).unwrap()

  // Two rapid edits with same coalesce_key merge into 1 entry
  let edit1 = @headless.slice_utf16(base_text, 0, zwj_end) + " 代码_edit1"
  let edit2 = @headless.slice_utf16(base_text, 0, zwj_end) + " 代码_edit12"
  assert_true(
    undo_stack.push(
      make_edit_cmd(doc, base_text, edit1),
      timestamp_ms=100.0,
      coalesce_key="typing",
    ),
  )
  assert_true(
    undo_stack.push(
      make_edit_cmd(doc, edit1, edit2),
      timestamp_ms=280.0,
      coalesce_key="typing",
    ),
  )
  doc.val = edit2
  assert_eq(undo_stack.undo_len(), 1)
  assert_eq(undo_stack.diagnostics().coalesced_entries, 1)

  // Reentrancy guard during undo + round-trip undo/redo
  let reentrant_push_blocked : Ref[Bool] = Ref(false)
  let reentrant_undo_blocked : Ref[Bool] = Ref(false)
  let reentrant_redo_blocked : Ref[Bool] = Ref(false)
  assert_true(
    undo_stack.undo(cmd => {
      assert_true(undo_stack.is_replaying())
      reentrant_push_blocked.val = !undo_stack.push(
        make_edit_cmd(doc, "x", "y"),
        timestamp_ms=300.0,
      )
      reentrant_undo_blocked.val = !undo_stack.undo(fn(_) { () })
      reentrant_redo_blocked.val = !undo_stack.redo(fn(_) { () })
      (cmd.apply_undo)()
    }),
  )
  assert_true(reentrant_push_blocked.val)
  assert_true(reentrant_undo_blocked.val)
  assert_true(reentrant_redo_blocked.val)
  assert_true(!undo_stack.is_replaying())
  assert_eq(doc.val, base_text)

  assert_true(undo_stack.redo(fn(cmd) { (cmd.apply_redo)() }))
  assert_eq(doc.val, edit2)

  // Bounded capacity eviction (max_entries = 3): push 4 more distinct entries -> 2 evicted
  let mut expected_slots : Int32 = 1 // the coalesced entry currently on undo stack
  for step = 1; step <= 4; step = step + 1 {
    let prev_s = doc.val
    let next_s = "\{edit2}-s\{step}"
    assert_true(
      undo_stack.push(
        make_edit_cmd(doc, prev_s, next_s),
        timestamp_ms=1000.0 + (step * 600).to_double(),
        coalesce_key="op-\{step}",
      ),
    )
    doc.val = next_s
    expected_slots += 1
  }
  assert_eq(undo_stack.undo_len(), 3)
  assert_eq(undo_stack.diagnostics().evicted_entries, 2)
  assert_eq(released_cmds.val, 2)

  // =========================================================================
  // 5. 12-Placement Overlay Flipping, max_size, Negative-Monitor Clamping
  // =========================================================================
  let roomy_vp = @headless.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  let center_anchor = @headless.OverlayRect::new(360.0, 280.0, 80.0, 28.0)
  let menu_sz = @headless.OverlaySize::new(140.0, 90.0)
  let pad = @headless.OverlayEdges::all(8.0)

  let all_placements = @headless.OverlayPlacement::all()
  assert_eq(all_placements.length(), 12)
  for p in all_placements {
    let r = @headless.compute_overlay_layout(
      center_anchor,
      menu_sz,
      roomy_vp,
      placement=p,
      main_offset=6.0,
      viewport_padding=pad,
      flip=@headless.FlipAxisPolicy::Both,
    )
    assert_eq(r.resolved_placement, p)
    assert_true(!r.flipped_main && !r.flipped_cross)
    assert_true(!r.clamped_x && !r.clamped_y)
    assert_true(r.arrow_in_overlap)
  }

  // Four-corner / edge main & cross axis flipping
  let br_anchor = @headless.OverlayRect::new(710.0, 565.0, 76.0, 24.0)
  let br_res = @headless.compute_overlay_layout(
    br_anchor,
    menu_sz,
    roomy_vp,
    placement=@headless.OverlayPlacement::BottomStart,
    main_offset=6.0,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(br_res.flipped_main)
  assert_eq(br_res.resolved_placement, @headless.OverlayPlacement::TopEnd)
  assert_true(br_res.flipped_cross)
  assert_true(br_res.rect.max_x() <= 792.0 && br_res.rect.max_y() <= 592.0)

  let tl_anchor = @headless.OverlayRect::new(12.0, 12.0, 76.0, 24.0)
  let tl_res = @headless.compute_overlay_layout(
    tl_anchor,
    menu_sz,
    roomy_vp,
    placement=@headless.OverlayPlacement::TopEnd,
    main_offset=6.0,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(tl_res.flipped_main)
  assert_eq(tl_res.resolved_placement, @headless.OverlayPlacement::BottomStart)
  assert_true(tl_res.flipped_cross)

  let left_anchor = @headless.OverlayRect::new(10.0, 260.0, 30.0, 28.0)
  let left_res = @headless.compute_overlay_layout(
    left_anchor,
    menu_sz,
    roomy_vp,
    placement=@headless.OverlayPlacement::LeftStart,
    main_offset=6.0,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(left_res.flipped_main)
  assert_eq(left_res.resolved_placement, @headless.OverlayPlacement::RightStart)

  let right_anchor = @headless.OverlayRect::new(760.0, 260.0, 30.0, 28.0)
  let right_res = @headless.compute_overlay_layout(
    right_anchor,
    menu_sz,
    roomy_vp,
    placement=@headless.OverlayPlacement::RightEnd,
    main_offset=6.0,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(right_res.flipped_main)
  assert_eq(right_res.resolved_placement, @headless.OverlayPlacement::LeftEnd)

  // Insufficient-space max_size clamping
  let tiny_vp = @headless.OverlayRect::new(0.0, 0.0, 200.0, 160.0)
  let huge_menu = @headless.OverlaySize::new(320.0, 240.0)
  let tiny_res = @headless.compute_overlay_layout(
    @headless.OverlayRect::new(80.0, 70.0, 40.0, 20.0),
    huge_menu,
    tiny_vp,
    placement=@headless.OverlayPlacement::BottomStart,
    viewport_padding=@headless.OverlayEdges::all(10.0),
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(tiny_res.max_size.width() <= 180.0)
  assert_true(tiny_res.max_size.height() <= 140.0)
  assert_true(tiny_res.clamped_x || tiny_res.clamped_y)

  // Secondary negative-coordinate monitor clamping & arrow_in_overlap
  let neg_monitor = @headless.OverlayRect::new(-1920.0, -1080.0, 1920.0, 1080.0)
  let neg_rect_res = @headless.compute_overlay_layout(
    @headless.OverlayRect::new(-1908.0, -40.0, 80.0, 24.0),
    menu_sz,
    neg_monitor,
    placement=@headless.OverlayPlacement::BottomStart,
    main_offset=6.0,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_eq(
    neg_rect_res.resolved_placement,
    @headless.OverlayPlacement::TopStart,
  )
  assert_true(neg_rect_res.rect.min_x() >= -1912.0)
  assert_true(neg_rect_res.rect.min_y() >= -1072.0)
  assert_true(neg_rect_res.rect.max_x() <= -8.0)
  assert_true(neg_rect_res.rect.max_y() <= -8.0)
  assert_true(neg_rect_res.arrow_in_overlap)

  let neg_pt_res = @headless.compute_overlay_layout_for_point(
    -1915.0,
    -1075.0,
    menu_sz,
    neg_monitor,
    placement=@headless.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(neg_pt_res.rect.min_x() >= -1912.0)
  assert_true(neg_pt_res.rect.min_y() >= -1072.0)
  assert_true(neg_pt_res.rect.max_x() <= -8.0)
  assert_true(neg_pt_res.rect.max_y() <= -8.0)

  let neg_br_pt_res = @headless.compute_overlay_layout_for_point(
    -12.0,
    -12.0,
    menu_sz,
    neg_monitor,
    placement=@headless.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_true(neg_br_pt_res.flipped_main && neg_br_pt_res.flipped_cross)
  assert_true(neg_br_pt_res.rect.max_x() <= -8.0)
  assert_true(neg_br_pt_res.rect.max_y() <= -8.0)

  // =========================================================================
  // 6. Joint OwnerScope Disposal & 4-Layer Zero-Leak Assertion
  // =========================================================================
  owner.dispose()
  assert_true(reconciler.diagnostics().is_clean())
  assert_true(tree.diagnostics().is_clean())
  assert_true(undo_stack.diagnostics().is_clean())
  assert_eq(released_cmds.val, expected_slots)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "soak: 200 deterministic mount-operate-dispose rounds with 4-layer zero-leak assertions" {
  let rt = @delta.Runtime::new()
  let prng : Ref[UInt32] = Ref(0x5EED0200U)
  let placements = @headless.OverlayPlacement::all()
  let samples = [
    "Alpha βeta\r\n🚀👨‍👩‍👧‍👦 词边界", "Hello 世界!\r\nLine2_test",
    "🎉✨中文English\r\nEnd", "👩‍👩‍👧‍👦+a\r\n测试_42",
  ]
  let mut rounds_completed : Int32 = 0
  let mut total_slots_allocated : Int32 = 0
  let mut total_slots_released : Int32 = 0

  for round = 0; round < 200; round = round + 1 {
    let round_scope = rt.create_scope()

    // 1. FenwickHeights + SpanMaxTree + anchor math
    let row_n : Int32 = 48
    let heights = @headless.FenwickHeights::new(row_n, 28.0)
    let spans = @headless.SpanMaxTree::new(row_n, 240.0)
    let target_idx = rand_bound(prng, row_n)
    let new_h = 29.0 + rand_bound(prng, 40).to_double()
    let new_w = 241.0 + rand_bound(prng, 600).to_double()
    let old_anchor = heights.offset_of(row_n - 1)
    assert_true(heights.set_size(target_idx, new_h))
    assert_true(spans.set_span(target_idx, new_w))
    let new_anchor = heights.offset_of(row_n - 1)
    let _ = @headless.compute_anchor_scroll_adjustment(
      current_scroll_offset=old_anchor,
      anchor_old_offset=old_anchor,
      anchor_new_offset=new_anchor,
      max_scroll=heights.total_size(),
    )
    assert_true(heights.splice(0, 1, [32.0, 36.0]))
    assert_true(spans.splice(0, 1, [300.0, 500.0]))
    assert_eq(heights.length(), row_n + 1)
    assert_true(spans.max_span() >= 500.0)
    let (vs, ve) = heights.visible_range(120.0, 320.0, overscan=2)
    assert_true(vs >= 0 && ve <= heights.length() && vs <= ve)

    // 2. KeyedReconciler inside round_scope (all RxList owned by round_scope)
    let base_key = round * 100
    let init_rows : Array[FacadeRow] = []
    for k = 0; k < 12; k = k + 1 {
      init_rows.push(facade_row(base_key + k, "r-\{round}-\{k}"))
    }
    let rx_rows = round_scope.with_scope(() => @delta.rx_list(rt, init_rows))
    let mounted_count : Ref[Int32] = Ref(0)
    let unmounted_count : Ref[Int32] = Ref(0)
    let reconciler = @headless.KeyedReconciler::try_new(
      rt,
      owner=round_scope,
      source=rx_rows,
      key_of=fn(r) { r.id },
      mount=fn(ctx) {
        mounted_count.val += 1
        ctx.scope.on_cleanup(fn() { unmounted_count.val += 1 })
      },
      item_eq=facade_row_eq,
    ).unwrap()

    // Interleaved same-batch remove+reinsert, swap, and set
    let pick = rand_bound(prng, 10) + 1
    let moved_k = base_key + pick
    let moved_sid = reconciler.entry(moved_k).unwrap().scope_id
    @delta.batch(rt, () => {
      ignore(rx_rows.splice(pick, 1))
      ignore(rx_rows.splice(0, 0, inserted=[facade_row(moved_k, "kept")]))
    })
    assert_eq(reconciler.entry(moved_k).unwrap().scope_id, moved_sid)
    let swap_a = rand_bound(prng, 12)
    let swap_b = (swap_a + 3) % 12
    rx_rows.swap(swap_a, swap_b)
    let set_i = rand_bound(prng, 12)
    let set_k = reconciler.key_at(set_i).unwrap()
    rx_rows.set(set_i, facade_row(set_k, "edited-\{round}"))
    if round % 5 == 0 {
      ignore(
        rx_rows.splice(11, 1, inserted=[facade_row(base_key + 99, "tail")]),
      )
    }

    // 3. TreeProjection + external RxSet expanded keys inside round_scope
    let exp_set = round_scope.with_scope(() => @delta.rx_set(rt, ["r0"]))
    let tree = @headless.TreeProjection::try_new(
      rt,
      owner=round_scope,
      expanded_keys=exp_set,
      roots=[
        @headless.TreeNodeInput::new(
          key="r0",
          data="R0-\{round}",
          expanded=true,
          children=[
            @headless.TreeNodeInput::new(key="b0", data="B0", expanded=false, children=[
              @headless.TreeNodeInput::new(key="l0", data="L0"),
              @headless.TreeNodeInput::new(key="l1", data="L1"),
            ]),
            @headless.TreeNodeInput::new(key="b1", data="B1"),
          ],
        ),
        @headless.TreeNodeInput::new(
          key="r1",
          data="R1-\{round}",
          expanded=false,
          children=[@headless.TreeNodeInput::new(key="l2", data="L2")],
        ),
      ],
    ).unwrap()
    let tree_patches : Ref[Int32] = Ref(0)
    let _tree_obs = round_scope.with_scope(() => {
      tree.target().on_change(fn(ps) { tree_patches.val += ps.length() })
    })
    assert_true(tree.expand("b0") is Ok(_))
    assert_true(tree.update_data("l0", "L0-updated-\{round}") is Ok(_))
    if round % 2 == 0 {
      assert_true(tree.expand("r1") is Ok(_))
      assert_true(tree.collapse("b0") is Ok(_))
    } else {
      assert_true(tree.toggle("b0") is Ok(_))
    }
    assert_true(tree_patches.val >= 2)

    // 4. UTF-16 + scope-bound UndoStack with closure-capturing entries
    let sample = samples[rand_bound(prng, 4)]
    let slen = @headless.utf16_len(sample)
    let probe_off = rand_bound(prng, slen + 1)
    let g_down = @headless.snap_grapheme_down(sample, probe_off)
    let g_up = @headless.snap_grapheme_up(sample, probe_off)
    assert_true(g_down <= g_up && g_up <= slen)
    let w_next = @headless.next_word_offset(sample, g_down)
    assert_true(w_next >= g_down && w_next <= slen)

    let doc : Ref[String] = Ref(sample)
    let round_released : Ref[Int32] = Ref(0)
    let undo : @headless.UndoStack[ClosureEditCmd] = @headless.UndoStack::try_new(
      rt,
      owner=round_scope,
      max_entries=3,
      coalesce_window_ms=300.0,
      coalesce=fn(prev, next) {
        Some(make_edit_cmd(doc, prev.before, next.after))
      },
      on_release=fn(_cmd) { round_released.val += 1 },
    ).unwrap()

    // 2 coalesced typing edits (1 slot) + 3 distinct edits (3 slots) = 4 slots total
    let s1 = "\{sample}-a"
    let s2 = "\{sample}-ab"
    assert_true(
      undo.push(
        make_edit_cmd(doc, sample, s1),
        timestamp_ms=10.0,
        coalesce_key="type",
      ),
    )
    assert_true(
      undo.push(
        make_edit_cmd(doc, s1, s2),
        timestamp_ms=110.0,
        coalesce_key="type",
      ),
    )
    doc.val = s2
    let mut round_slots : Int32 = 1
    for e = 0; e < 3; e = e + 1 {
      let prev_d = doc.val
      let next_d = "\{s2}-\{e}"
      assert_true(
        undo.push(
          make_edit_cmd(doc, prev_d, next_d),
          timestamp_ms=500.0 + (e * 500).to_double(),
          coalesce_key="cmd-\{e}",
        ),
      )
      doc.val = next_d
      round_slots += 1
    }
    assert_true(undo.undo(fn(cmd) { (cmd.apply_undo)() }))
    assert_true(undo.redo(fn(cmd) { (cmd.apply_redo)() }))
    total_slots_allocated += round_slots

    // 5. Overlay geometry across positive and negative monitors
    let neg_mode = round % 2 == 1
    let vp = if neg_mode {
      @headless.OverlayRect::new(-1920.0, -1080.0, 1920.0, 1080.0)
    } else {
      @headless.OverlayRect::new(0.0, 0.0, 1280.0, 720.0)
    }
    let ax = vp.min_x() + rand_bound(prng, 1200).to_double()
    let ay = vp.min_y() + rand_bound(prng, 680).to_double()
    let pl = placements[rand_bound(prng, 12)]
    let ov = if round % 2 == 0 {
      @headless.compute_overlay_layout(
        @headless.OverlayRect::new(ax, ay, 48.0, 24.0),
        @headless.OverlaySize::new(160.0, 100.0),
        vp,
        placement=pl,
        main_offset=4.0,
        viewport_padding=@headless.OverlayEdges::all(8.0),
        flip=@headless.FlipAxisPolicy::Both,
      )
    } else {
      @headless.compute_overlay_layout_for_point(
        ax,
        ay,
        @headless.OverlaySize::new(160.0, 100.0),
        vp,
        placement=pl,
        viewport_padding=@headless.OverlayEdges::all(8.0),
        flip=@headless.FlipAxisPolicy::Both,
      )
    }
    assert_true(ov.rect.min_x() >= vp.min_x() + 8.0)
    assert_true(ov.rect.min_y() >= vp.min_y() + 8.0)
    assert_true(ov.rect.max_x() <= vp.max_x() - 8.0)
    assert_true(ov.rect.max_y() <= vp.max_y() - 8.0)

    // 6. Dispose round scope and verify 4-layer zero-leak on EVERY round
    round_scope.dispose()
    assert_true(reconciler.diagnostics().is_clean())
    assert_true(tree.diagnostics().is_clean())
    assert_true(undo.diagnostics().is_clean())
    assert_eq(unmounted_count.val, mounted_count.val)
    assert_eq(round_released.val, round_slots)
    assert_true(rt.diagnostics().is_clean())
    total_slots_released += round_released.val
    rounds_completed += 1
  }

  assert_eq(rounds_completed, 200)
  assert_eq(total_slots_released, total_slots_allocated)
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P2-3 [C-03]: @fenwick and @reconcile validate_reorder_info equivalence matrix" {
  // Every case lists (info, len, expected_ok) across all 4 representations
  // (PERM, SWAP, REPOSITION, EXPLICIT) and degenerate/out-of-bounds variants.
  let cases : Array[(@delta.ReorderInfo, Int32, Bool)] = [
    // Negative length
    (
      @delta.ReorderInfo::from_permutation(Sort, FixedArray::from_array([0, 1])),
      -1,
      false,
    ),
    (@delta.ReorderInfo::from_swap(0, 1, 1), -1, false),
    (@delta.ReorderInfo::from_reposition(0, 1, 1), -1, false),
    (@delta.ReorderInfo::from_moves(Reorder, []), -1, false),
    // PERM
    (
      @delta.ReorderInfo::from_permutation(Sort, FixedArray::from_array([])),
      0,
      true,
    ),
    (
      @delta.ReorderInfo::from_permutation(
        Sort,
        FixedArray::from_array([0, 1, 2]),
      ),
      3,
      true,
    ),
    (
      @delta.ReorderInfo::from_permutation(Sort, FixedArray::from_array([1, 0])),
      4,
      true,
    ),
    (
      @delta.ReorderInfo::from_permutation(
        Sort,
        FixedArray::from_array([0, 1, 2]),
      ),
      2,
      false,
    ),
    (
      @delta.ReorderInfo::from_permutation(Sort, FixedArray::from_array([1, 0])),
      0,
      false,
    ),
    // Canonical SWAP
    (@delta.ReorderInfo::from_swap(0, 3, 2), 5, true),
    (@delta.ReorderInfo::from_swap(0, 3, 2), 4, false),
    (@delta.ReorderInfo::from_swap(0, 3, 2), 0, false),
    // Degenerate EXPLICIT SWAP
    (@delta.ReorderInfo::from_swap(2, 2, 1), 3, true),
    (@delta.ReorderInfo::from_swap(0, 2, 0), 3, true),
    (@delta.ReorderInfo::from_swap(0, 0, 0), 0, true),
    (@delta.ReorderInfo::from_swap(3, 3, 0), 3, true),
    (@delta.ReorderInfo::from_swap(99, 99, 1), 3, false),
    (@delta.ReorderInfo::from_swap(2, 2, 2), 3, false),
    (@delta.ReorderInfo::from_swap(0, 2, -1), 3, false),
    (@delta.ReorderInfo::from_swap(0, 2, -1), 0, false),
    (@delta.ReorderInfo::from_swap(0, 2, 0), 0, false),
    (@delta.ReorderInfo::from_swap(4, 0, 0), 3, false),
    // Canonical REPOSITION
    (@delta.ReorderInfo::from_reposition(0, 3, 2), 5, true),
    (@delta.ReorderInfo::from_reposition(0, 3, 2), 4, false),
    (@delta.ReorderInfo::from_reposition(0, 3, 2), 0, false),
    // Degenerate EXPLICIT REPOSITION
    (@delta.ReorderInfo::from_reposition(1, 1, 2), 3, true),
    (@delta.ReorderInfo::from_reposition(0, 2, 0), 3, true),
    (@delta.ReorderInfo::from_reposition(0, 0, 0), 0, true),
    (@delta.ReorderInfo::from_reposition(99, 99, 1), 3, false),
    (@delta.ReorderInfo::from_reposition(2, 2, 2), 3, false),
    (@delta.ReorderInfo::from_reposition(0, 2, -1), 3, false),
    (@delta.ReorderInfo::from_reposition(0, 2, 0), 0, false),
    // EXPLICIT moves with metadata (incl. overlapping swap metadata & negative start)
    (
      @delta.ReorderInfo::from_moves(
        Swap,
        [(0, 1), (1, 0)],
        start=0,
        new_start=1,
        limit=2,
      ),
      3,
      false,
    ),
    (
      @delta.ReorderInfo::from_moves(Swap, [], start=0, new_start=1, limit=2),
      3,
      false,
    ),
    (
      @delta.ReorderInfo::from_moves(
        Reposition,
        [],
        start=-1,
        new_start=0,
        limit=0,
      ),
      3,
      false,
    ),
    // EXPLICIT moves valid & invalid
    (@delta.ReorderInfo::from_moves(Reorder, []), 0, true),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 2), (2, 0)]), 3, true),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 0), (2, 2)]), 3, true),
    (
      @delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 0), (2, 2)]),
      2,
      false,
    ),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 5), (5, 0)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(-1, 0), (0, -1)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(99, 99)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 0)]), 0, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(-1, -1)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 0), (0, 0)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 1), (0, 2)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 2), (1, 2)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 2)]), 5, false),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 1)]), 5, false),
    (
      @delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 2), (2, 0)]),
      0,
      false,
    ),
    // Fast-path mlen == 2 valid/invalid & sparse large-span fallback
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 4), (4, 0)]), 5, true),
    (@delta.ReorderInfo::from_moves(Reorder, [(0, 4), (4, 1)]), 5, false),
    (
      @delta.ReorderInfo::from_moves(Reorder, [(0, 70000), (70000, 1), (1, 0)]),
      70001,
      true,
    ),
    (
      @delta.ReorderInfo::from_moves(Reorder, [(0, 70000), (70000, 1), (2, 0)]),
      70001,
      false,
    ),
  ]

  assert_true(cases.length() >= 45)
  for i = 0; i < cases.length(); i = i + 1 {
    let (info, len, expected_ok) = cases[i]
    let f_ok = @fenwick.validate_reorder_info(info, len) is Ok(_)
    let r_ok = @reconcile.validate_reorder_info(info, len) is Ok(_)
    let h_ok = @headless.validate_reorder_info(info, len) is Ok(_)
    assert_eq(f_ok, expected_ok)
    assert_eq(r_ok, expected_ok)
    assert_eq(h_ok, expected_ok)
    assert_eq(f_ok, r_ok)
    assert_eq(h_ok, r_ok)
  }
}

///|
test "v2 cross-platform 100k TreeKeyProjection + FenwickSizes + SpanMaxTree::query_max + KeyedReconciler viewport zero-leak" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. Build 100,000-node tree iteratively (2,000-deep chain + 98 wide roots * 1,000 = 100,000).
  let chain_len : Int32 = 2000
  let mut chain_node = @headless.TreeNodeInput::new(
    key=chain_len - 1,
    data=chain_len - 1,
    expanded=false,
    children=[],
  )
  let mut d = chain_len - 2
  while d >= 0 {
    chain_node = @headless.TreeNodeInput::new(key=d, data=d, expanded=false, children=[
      chain_node,
    ])
    d -= 1
  }

  let roots : Array[@headless.TreeNodeInput[Int32, Int32]] = Array(capacity=99)
  roots.push(chain_node)
  let mut next_key : Int32 = chain_len
  for _r = 0; _r < 98; _r = _r + 1 {
    let root_k = next_key
    next_key += 1
    let root_children : Array[@headless.TreeNodeInput[Int32, Int32]] = Array(
      capacity=108,
    )
    for _g = 0; _g < 99; _g = _g + 1 {
      let group_k = next_key
      next_key += 1
      let leaves : Array[@headless.TreeNodeInput[Int32, Int32]] = Array(
        capacity=9,
      )
      for _l = 0; _l < 9; _l = _l + 1 {
        let lk = next_key
        next_key += 1
        leaves.push(
          @headless.TreeNodeInput::new(key=lk, data=lk, expanded=false, children=[]),
        )
      }
      root_children.push(
        @headless.TreeNodeInput::new(
          key=group_k,
          data=group_k,
          expanded=false,
          children=leaves,
        ),
      )
    }
    for _l = 0; _l < 9; _l = _l + 1 {
      let lk = next_key
      next_key += 1
      root_children.push(
        @headless.TreeNodeInput::new(key=lk, data=lk, expanded=false, children=[]),
      )
    }
    roots.push(
      @headless.TreeNodeInput::new(
        key=root_k,
        data=root_k,
        expanded=false,
        children=root_children,
      ),
    )
  }
  assert_eq(next_key, 100000)

  let key_tree = match
    @headless.TreeKeyProjection::try_new(rt, owner~, roots~) {
    Ok(kt) => kt
    Err(_) => fail("100k TreeKeyProjection::try_new failed")
  }
  assert_eq(key_tree.node_count(), 100000)
  assert_eq(key_tree.visible_count(), 99)
  assert_eq(key_tree.diagnostics().active_scopes, 1)
  assert_eq(key_tree.diagnostics().active_entries, 100000)

  // Expand all 100,000 nodes -> ZERO per-row child OwnerScopes allocated!
  let diag_before_expand = rt.diagnostics()
  assert_eq(key_tree.expand_all(), Ok(()))
  let diag_after_expand = rt.diagnostics()
  assert_eq(diag_after_expand.active_scopes, diag_before_expand.active_scopes)
  assert_eq(diag_after_expand.created_scopes, diag_before_expand.created_scopes)
  assert_eq(key_tree.diagnostics().active_scopes, 1)
  assert_eq(key_tree.visible_count(), 100000)
  assert_eq(key_tree.target().peek_length(), 100000)

  // 2. FenwickSizes viewport localization + SpanMaxTree::query_max offscreen placeholders
  let total : Int32 = 100000
  let sizes : @headless.FenwickSizes = @headless.FenwickSizes::new(total, 32.0)
  let spans = @headless.SpanMaxTree::new(total, 240.0)

  // Plant distinct maxima in upper offscreen, visible window, and lower offscreen regions.
  assert_true(spans.set_span(1234, 987.5))
  assert_true(spans.set_span(5000, 1450.25))
  assert_true(spans.set_span(50010, 640.0))
  assert_true(sizes.set_size(50015, 64.0))
  assert_true(spans.set_span(88888, 2345.75))
  assert_true(spans.set_span(99999, 1800.0))

  let (vis_start, vis_end) = sizes.visible_range(1600000.0, 640.0, overscan=2)
  assert_true(vis_start > 5000 && vis_end < 88888)
  assert_true(vis_start <= 50010 && 50010 < vis_end)
  assert_eq(spans.query_max(0, vis_start), 1450.25)
  assert_eq(spans.query_max(vis_start, vis_end), 640.0)
  assert_eq(spans.query_max(vis_end, total), 2345.75)
  assert_eq(spans.max_span(), 2345.75)

  // Offscreen upper growth updates upper placeholder max in O(log N) without affecting lower.
  assert_true(spans.set_span(4000, 1999.5))
  assert_eq(spans.query_max(0, vis_start), 1999.5)
  assert_eq(spans.query_max(vis_end, total), 2345.75)

  // 3. KeyedReconciler over the visible viewport slice: scroll slide, same-batch
  //    remove+reinsert preservation, and DuplicateKey rejected-batch cursor self-healing.
  let init_window : Array[Int32] = []
  for i = vis_start; i < vis_end; i = i + 1 {
    init_window.push(key_tree.visible_key_at(i).unwrap())
  }
  let window_source = owner.with_scope(() => @delta.rx_list(rt, init_window))
  let mounted : Ref[Int32] = Ref(0)
  let unmounted : Ref[Int32] = Ref(0)
  let reconciler = match
    @headless.KeyedReconciler::try_new(
      rt,
      owner~,
      source=window_source,
      key_of=fn(k) { k },
      mount=fn(_ctx) { mounted.val += 1 },
      on_unmount=fn(_k, _sid) { unmounted.val += 1 },
    ) {
    Ok(r) => r
    Err(_) => fail("viewport KeyedReconciler::try_new failed")
  }
  assert_eq(reconciler.length(), vis_end - vis_start)
  assert_eq(reconciler.keys(), init_window)

  // Scroll down by 320px: overlapping rows keep their exact ScopeId.
  let (vis_start2, vis_end2) = sizes.visible_range(1600320.0, 640.0, overscan=2)
  assert_true(
    vis_start2 > vis_start && vis_start2 < vis_end && vis_end2 > vis_end,
  )
  let overlap_key = key_tree.visible_key_at(vis_start2 + 1).unwrap()
  let overlap_sid = reconciler.entry(overlap_key).unwrap().scope_id
  let drop_front = vis_start2 - vis_start
  let tail_enter : Array[Int32] = []
  for i = vis_end; i < vis_end2; i = i + 1 {
    tail_enter.push(key_tree.visible_key_at(i).unwrap())
  }
  @delta.batch(rt, () => {
    ignore(window_source.splice(0, drop_front))
    ignore(
      window_source.splice(window_source.peek_length(), 0, inserted=tail_enter),
    )
  })
  assert_eq(reconciler.length(), vis_end2 - vis_start2)
  assert_eq(reconciler.entry(overlap_key).unwrap().scope_id, overlap_sid)
  assert_eq(spans.query_max(0, vis_start2), 1999.5)
  assert_eq(spans.query_max(vis_end2, total), 2345.75)

  // Same-batch remove + reinsert preserves OwnerScope without spurious unmount.
  let move_key = reconciler.key_at(5).unwrap()
  let move_sid = reconciler.entry(move_key).unwrap().scope_id
  let unmounts_before_move = unmounted.val
  @delta.batch(rt, () => {
    ignore(window_source.splice(5, 1))
    ignore(window_source.splice(0, 0, inserted=[move_key]))
  })
  assert_eq(reconciler.key_at(0), Some(move_key))
  assert_eq(reconciler.entry(move_key).unwrap().scope_id, move_sid)
  assert_eq(unmounted.val, unmounts_before_move)

  // Inject DuplicateKey -> batch rejected without tearing down mounted scopes,
  // then fix the duplicate -> cursor auto-resyncs cleanly.
  let len_before_dup = reconciler.length()
  window_source.push(move_key)
  assert_eq(reconciler.last_error(), Some(DuplicateKey(move_key)))
  assert_false(reconciler.is_cursor_in_sync())
  assert_eq(reconciler.length(), len_before_dup)
  assert_eq(reconciler.entry(move_key).unwrap().scope_id, move_sid)

  let heal_key = key_tree.visible_key_at(vis_end2).unwrap()
  window_source.set(window_source.peek_length() - 1, heal_key)
  assert_true(reconciler.is_cursor_in_sync())
  assert_eq(reconciler.length(), len_before_dup + 1)
  assert_true(reconciler.contains_key(heal_key))
  assert_eq(reconciler.entry(move_key).unwrap().scope_id, move_sid)

  // Collapse all 100k nodes -> zero extra OwnerScope allocations.
  let created_before_collapse = rt.diagnostics().created_scopes
  assert_eq(key_tree.collapse_all(), Ok(()))
  assert_eq(rt.diagnostics().created_scopes, created_before_collapse)
  assert_eq(key_tree.visible_count(), 99)

  // 4. Dispose OwnerScope and verify 3-layer zero-leak diagnostics.
  owner.dispose()
  assert_true(key_tree.diagnostics().is_clean())
  assert_true(reconciler.diagnostics().is_clean())
  assert_eq(unmounted.val, mounted.val)
  assert_true(rt.diagnostics().is_clean())
}
