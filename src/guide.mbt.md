# headless guide

The detailed reference behind the [README](../README.mbt.md). Every `mbt check` block on this page is compiled and run by the test suite.

Platform-agnostic headless UI algorithms and incremental state structures for MoonBit 1.0, built on `fluxionlab/delta` (`@delta`) as part of the FluxionLab **L2 cross-platform core**.

100% pure MoonBit with zero platform FFI (`native` / `js` / `wasm-gc` isomorphic), decoupled from DOM, OS widgets, and host rendering lifecycles.

- **Project Profile**: [`docs/agent-project-profile.md`](../docs/agent-project-profile.md)
- **Cross-Repo L2/L3 Seam Contract**: [`docs/l2-architecture-and-seam-contract.md`](../docs/l2-architecture-and-seam-contract.md)

## Packages & Facade

Import the unified root facade `"fluxionlab/headless"` (`@headless`) for all 5 isomorphic domains, or import individual subpackages on demand:

| Package | Role & Core Exports |
| --- | --- |
| `fluxionlab/headless` | Unified root facade (`@headless`) re-exporting all 57 distinct public symbols from the 5 subpackages plus `FenwickSizes` (`= @fenwick.FenwickHeights`) and `version()` (59 total exports) |
| `fluxionlab/headless/fenwick` | `O(log N)` dynamic 1D prefix sums (`FenwickHeights`, aliased as `FenwickSizes` on `@headless`), max-span segment tree (`SpanMaxTree` with `O(log N)` `query_max`), scroll anchor compensation (`compute_anchor_scroll_adjustment`), `sanitize_size`, `validate_reorder_info` |
| `fluxionlab/headless/reconcile` | Keyed `ListPatch` reconciler with end-of-batch deferred `OwnerScope` disposal and rejected-batch cursor auto-resync (`KeyedReconciler`), iterative incremental tree flattener (`TreeProjection`), zero-per-row-scope key projection (`TreeKeyProjection`), `RetainedDiagnostics`, `validate_reorder_info` |
| `fluxionlab/headless/utf16` | Zero-dependency UTF-16 code-unit navigation, surrogate/`CRLF`/extended grapheme cluster snapping, CJK/ASCII word boundaries (`word_range_at`), range slicing/editing (`slice_utf16_codepoints`, `replace_utf16_range`, `sanitize_single_line`), cluster column mapping (`cluster_column_on_line`, `offset_at_cluster_column`), and saturating range helpers (27 pure functions) |
| `fluxionlab/headless/undo` | Scope-bound, self-clearing coalescing undo/redo stack (`UndoStack`, `UndoDiagnostics`) with replay reentrancy guard and automatic closure release on `OwnerScope` disposal |
| `fluxionlab/headless/overlay` | Zero-dependency 12-placement anchored overlay flipping, main-axis fit policies (`MainAxisFitPolicy::Shift` / `ShrinkToAvailable`), negative-coordinate multi-monitor clamping, safe viewport padding, and arrow offset geometry (`compute_overlay_layout`, `compute_overlay_layout_for_point`) |

> **Symbol Disambiguation Note**: Both `@fenwick` and `@reconcile` define `validate_reorder_info`. The root facade `@headless.validate_reorder_info` re-exports `@reconcile::validate_reorder_info` (the allocation-free `mlen <= 2` and `FixedArray[Int32]` bitmap fast-path implementation, 100% behaviorally equivalent to `@fenwick::validate_reorder_info`). If you specifically need the `@fenwick` variant, import `"fluxionlab/headless/fenwick"` directly.

### Importing in `moon.pkg`

```text
// Unified root facade
import {
  "fluxionlab/delta",
  "fluxionlab/headless",
}

// Or import individual subpackages directly
import {
  "fluxionlab/headless/fenwick",
  "fluxionlab/headless/utf16",
  "fluxionlab/headless/overlay",
}
```

## End-to-End Composition Example

The following `mbt check` example runs across `native`, `js`, and `wasm-gc` via `bash scripts/ci.sh`. It consumes only `@headless` and `@delta`, composing all five modules inside a single `@delta.OwnerScope` and verifying zero Perceus RC retention on disposal:

```mbt check
///|
test "guide: unified facade end-to-end composition and zero-leak disposal" {
  assert_eq(@headless.version(), "0.1.0")

  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. FenwickSizes (axis-neutral alias) + SpanMaxTree::query_max + scroll anchor
  let sizes : @headless.FenwickSizes = @headless.FenwickSizes::from_sizes([
    32.0, 40.0, 48.0, 36.0,
  ])
  let spans = @headless.SpanMaxTree::from_spans([240.0, 520.0, 310.0, 410.0])
  assert_eq(sizes.total_size(), 156.0)
  assert_eq(spans.max_span(), 520.0)
  assert_eq(spans.query_max(2, 4), 410.0)
  assert_eq(sizes.visible_range(35.0, 80.0, overscan=1), (0, 4))

  let anchor_old = sizes.offset_of(2) // 72.0
  assert_true(sizes.set_size(0, 52.0)) // Row 0 above anchor grows by +20.0
  let anchor_new = sizes.offset_of(2) // 92.0
  let adjusted_scroll = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=72.0,
    anchor_old_offset=anchor_old,
    anchor_new_offset=anchor_new,
    max_scroll=200.0,
  )
  assert_eq(adjusted_scroll, 92.0)

  // 2. KeyedReconciler (same-batch remove+reinsert & DuplicateKey auto cursor resync)
  let rows = owner.with_scope(() => @delta.rx_list(rt, ["r1", "r2", "r3"]))
  let reconciler = match
    @headless.KeyedReconciler::try_new(
      rt,
      owner~,
      source=rows,
      key_of=fn(k) { k },
      mount=fn(_ctx) { () },
    ) {
    Ok(r) => r
    Err(_) => fail("expected KeyedReconciler::try_new to succeed")
  }
  let r2_scope_before = reconciler.entry("r2").unwrap().scope_id
  @delta.batch(rt, () => {
    ignore(rows.splice(1, 1))
    ignore(rows.splice(0, 0, inserted=["r2"]))
  })
  assert_eq(reconciler.keys(), ["r2", "r1", "r3"])
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_scope_before)

  // Inject duplicate key -> batch rejected without tearing down mounted scopes,
  // then fixing the duplicate self-heals the cursor automatically.
  rows.push("r1")
  assert_eq(reconciler.last_error(), Some(DuplicateKey("r1")))
  assert_false(reconciler.is_cursor_in_sync())
  assert_eq(reconciler.keys(), ["r2", "r1", "r3"])
  rows.set(3, "r4")
  assert_true(reconciler.is_cursor_in_sync())
  assert_eq(reconciler.keys(), ["r2", "r1", "r3", "r4"])
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_scope_before)

  // 3. TreeProjection & zero-per-row-scope TreeKeyProjection
  let tree = match
    @headless.TreeProjection::try_new(rt, owner~, roots=[
      @headless.TreeNodeInput::new(key="docs", data="Docs", expanded=false, children=[
        @headless.TreeNodeInput::new(key="guide", data="Guide"),
      ]),
    ]) {
    Ok(t) => t
    Err(_) => fail("expected TreeProjection::try_new to succeed")
  }
  assert_eq(tree.visible_keys(), ["docs"])
  assert_eq(tree.expand("docs"), Ok(true))
  assert_eq(tree.visible_keys(), ["docs", "guide"])
  assert_eq(tree.collapse("docs"), Ok(true))
  assert_eq(tree.visible_keys(), ["docs"])

  let key_tree = match
    @headless.TreeKeyProjection::try_new(rt, owner~, roots=[
      @headless.TreeNodeInput::new(key="src", data="src", expanded=false, children=[
        @headless.TreeNodeInput::new(key="fenwick", data="fenwick"),
        @headless.TreeNodeInput::new(key="reconcile", data="reconcile"),
      ]),
    ]) {
    Ok(kt) => kt
    Err(_) => fail("expected TreeKeyProjection::try_new to succeed")
  }
  let scopes_before_expand = rt.diagnostics().active_scopes
  assert_eq(key_tree.expand_all(), Ok(()))
  assert_eq(rt.diagnostics().active_scopes, scopes_before_expand)
  assert_eq(key_tree.visible_keys(), ["src", "fenwick", "reconcile"])

  // 4. UTF-16 grapheme/word/edit/column helpers + coalescing UndoStack
  let sample = "Hello 👩‍👩‍👧‍👦 世界"
  assert_eq(@headless.grapheme_count(sample), 10)
  let (w_start, w_end) = @headless.word_range_at(sample, 2)
  assert_eq(@headless.slice_utf16_codepoints(sample, w_start, w_end), "Hello")
  let emoji_start = @headless.next_word_offset(sample, 0) + 1 // after "Hello "
  let emoji_end = @headless.next_grapheme_offset(sample, emoji_start)
  assert_eq(
    @headless.slice_utf16(sample, emoji_start, emoji_end),
    "👩‍👩‍👧‍👦",
  )
  let edited = @headless.replace_utf16_range(sample, w_start, w_end, "Hi")
  assert_eq(edited, "Hi 👩‍👩‍👧‍👦 世界")
  assert_eq(@headless.sanitize_single_line("line1\r\nline2"), "line1line2")
  let col = @headless.cluster_column_on_line(sample, emoji_end)
  assert_eq(
    @headless.offset_at_cluster_column(
      sample,
      0,
      @headless.utf16_len(sample),
      col,
    ),
    emoji_end,
  )

  let released : Ref[Int32] = Ref(0)
  let doc : Ref[String] = Ref(sample)
  let undo : @headless.UndoStack[(String, String)] = @headless.UndoStack::try_new(
    rt,
    owner~,
    coalesce_window_ms=500.0,
    coalesce=fn(prev, next) { Some((prev.0, next.1)) },
    on_release=fn(_) { released.val += 1 },
  ).unwrap()
  assert_true(
    undo.push(
      (sample, "Hello 👩‍👩‍👧‍👦 世界!"),
      timestamp_ms=100.0,
      coalesce_key="typing",
    ),
  )
  assert_true(
    undo.push(
      (
        "Hello 👩‍👩‍👧‍👦 世界!", "Hello 👩‍👩‍👧‍👦 世界!!",
      ),
      timestamp_ms=250.0,
      coalesce_key="typing",
    ),
  )
  doc.val = "Hello 👩‍👩‍👧‍👦 世界!!"
  assert_eq(undo.undo_len(), 1)
  assert_true(undo.undo(fn(entry) { doc.val = entry.0 }))
  assert_eq(doc.val, sample)
  assert_true(undo.redo(fn(entry) { doc.val = entry.1 }))
  assert_eq(doc.val, "Hello 👩‍👩‍👧‍👦 世界!!")

  // 5. 12-placement overlay flipping, MainAxisFitPolicy & negative-coordinate clamping
  let viewport = @headless.OverlayRect::new(0.0, 0.0, 400.0, 300.0)
  let anchor = @headless.OverlayRect::new(20.0, 270.0, 80.0, 24.0)
  let menu_size = @headless.OverlaySize::new(140.0, 80.0)
  let layout_res = @headless.compute_overlay_layout(
    anchor,
    menu_size,
    viewport,
    placement=@headless.OverlayPlacement::BottomStart,
    main_offset=6.0,
    viewport_padding=@headless.OverlayEdges::all(8.0),
    flip=@headless.FlipAxisPolicy::Both,
    main_axis_fit=@headless.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(layout_res.resolved_placement, @headless.OverlayPlacement::TopStart)
  assert_true(layout_res.flipped_main)
  assert_true(layout_res.arrow_in_overlap)

  let tight_anchor = @headless.OverlayRect::new(20.0, 140.0, 80.0, 24.0)
  let shrunk = @headless.compute_overlay_layout(
    tight_anchor,
    @headless.OverlaySize::new(140.0, 200.0),
    viewport,
    placement=@headless.OverlayPlacement::BottomStart,
    main_offset=6.0,
    viewport_padding=@headless.OverlayEdges::all(8.0),
    flip=@headless.FlipAxisPolicy::Both,
    main_axis_fit=@headless.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_true(shrunk.rect.height() < 200.0)
  assert_true(shrunk.rect.max_y() <= viewport.max_y() - 8.0)

  let left_monitor = @headless.OverlayRect::new(
    -1920.0, -1080.0, 1920.0, 1080.0,
  )
  let ctx_menu = @headless.compute_overlay_layout_for_point(
    -1910.0,
    -1070.0,
    menu_size,
    left_monitor,
    viewport_padding=@headless.OverlayEdges::all(8.0),
  )
  assert_true(ctx_menu.x >= -1912.0 && ctx_menu.y >= -1072.0)

  // 6. Dispose OwnerScope and verify zero retained handles/closures across all layers
  owner.dispose()
  assert_true(reconciler.diagnostics().is_clean())
  assert_true(tree.diagnostics().is_clean())
  assert_true(key_tree.diagnostics().is_clean())
  assert_true(undo.diagnostics().is_clean())
  assert_eq(released.val, 1)
  assert_true(rt.diagnostics().is_clean())
}
```

## Development & Verification Gates

```bash
# Regenerate package .mbti files and format src/ + README.mbt.md
bash scripts/update-mbti.sh

# Full local CI gate (deps self-heal, src/README.mbt.md consistency, format check, .mbti drift check, native/js/wasm-gc --deny-warn check & test, .deps/delta cleanliness)
bash scripts/ci.sh
```
