///|
fn wb_tk_node(
  key : String,
  data : String,
  expanded? : Bool = false,
  children? : Array[TreeNodeInput[String, String]] = [],
) -> TreeNodeInput[String, String] {
  TreeNodeInput::new(key~, data~, expanded~, children~)
}

///|
test "M-03.1 WB: TreeKeyProjection pure imperative ops trigger 0 redundant apply_expanded_patches under sync rt.batch and QueueScheduler" {
  for mode = 0; mode < 2; mode = mode + 1 {
    let rt = @delta.Runtime::new()
    let owner = rt.create_scope()
    let queue = @delta.QueueScheduler::new()
    let ext_set = owner.with_scope(fn() {
      @delta.rx_set(rt, ["keep_ext_a", "keep_ext_b", "r1"])
    })
    let roots = [
      wb_tk_node("r1", "R1", children=[
        wb_tk_node("c1", "C1", children=[wb_tk_node("g1", "G1")]),
        wb_tk_node("c2", "C2"),
      ]),
      wb_tk_node("r2", "R2", children=[wb_tk_node("c3", "C3")]),
      wb_tk_node("r3", "R3", children=[wb_tk_node("c4", "C4")]),
    ]
    let proj = if mode == 0 {
      match
        TreeKeyProjection::try_new(rt, owner~, roots~, expanded_keys=ext_set) {
        Ok(p) => p
        Err(_) => fail("sync try_new failed")
      }
    } else {
      match
        TreeKeyProjection::try_new(
          rt,
          owner~,
          roots~,
          expanded_keys=ext_set,
          scheduler=queue,
        ) {
        Ok(p) => p
        Err(_) => fail("queued try_new failed")
      }
    }

    assert_eq(proj.expanded_patch_apply_runs, 0)

    // Single imperative ops (sync & queued) -> 0 redundant runs.
    assert_eq(proj.expand("r2"), Ok(true))
    assert_eq(proj.expand("c1"), Ok(true))
    assert_eq(proj.toggle("r1"), Ok(false))
    assert_eq(proj.collapse("r2"), Ok(true))
    if mode == 1 {
      queue.flush()
    }
    assert_eq(proj.expanded_patch_apply_runs, 0)
    assert_true(proj.expanded_filter.self_emitted.is_empty())

    // Nested outer rt.batch combining multiple imperative ops -> 0 redundant runs.
    rt.batch(fn() {
      ignore(proj.expand("r1"))
      ignore(proj.expand("r2"))
      ignore(proj.expand("r3"))
    })
    if mode == 1 {
      queue.flush()
    }
    assert_eq(proj.expanded_patch_apply_runs, 0)
    assert_true(proj.expanded_filter.self_emitted.is_empty())

    // Bulk expand_all / collapse_all / replace_roots (RxSet::replace & clear paths, N-02).
    let relabel_before_bulk = proj.index_relabel_steps
    assert_eq(proj.expand_all(), Ok(()))
    if mode == 1 {
      queue.flush()
    }
    assert_eq(proj.expanded_patch_apply_runs, 0)
    assert_true(proj.expanded_filter.self_emitted.is_empty())
    // Immediate O(1) visible_index_of with 0 lazy relabel steps.
    assert_eq(proj.visible_index_of("c4"), Some(7))
    assert_eq(proj.index_relabel_steps, relabel_before_bulk)

    assert_eq(proj.collapse_all(), Ok(()))
    if mode == 1 {
      queue.flush()
    }
    assert_eq(proj.expanded_patch_apply_runs, 0)
    assert_true(proj.expanded_filter.self_emitted.is_empty())
    assert_eq(proj.visible_index_of("r3"), Some(2))
    assert_eq(proj.index_relabel_steps, relabel_before_bulk)

    let next_roots = [
      wb_tk_node("x1", "X1", expanded=true, children=[
        wb_tk_node("x1a", "X1A", expanded=true),
      ]),
      wb_tk_node("x2", "X2", expanded=false, children=[wb_tk_node("x2a", "X2A")]),
    ]
    assert_eq(proj.replace_roots(next_roots), Ok(()))
    if mode == 1 {
      queue.flush()
    }
    assert_eq(proj.expanded_patch_apply_runs, 0)
    assert_true(proj.expanded_filter.self_emitted.is_empty())
    assert_eq(proj.visible_index_of("x2"), Some(2))
    assert_eq(proj.index_relabel_steps, relabel_before_bulk)
    assert_true(ext_set.peek_has("keep_ext_a"))
    assert_true(ext_set.peek_has("keep_ext_b"))
    assert_true(ext_set.peek_has("x1"))
    assert_true(ext_set.peek_has("x1a"))
    assert_false(ext_set.peek_has("r1"))

    // Clear path (no unrelated keys left in ext_set) -> still 0 redundant runs.
    ext_set.delete("keep_ext_a")
    ext_set.delete("keep_ext_b")
    if mode == 1 {
      queue.flush()
    }
    let runs_after_ext_del = proj.expanded_patch_apply_runs
    assert_eq(proj.collapse_all(), Ok(()))
    if mode == 1 {
      queue.flush()
    }
    assert_eq(proj.expanded_patch_apply_runs, runs_after_ext_del)
    assert_eq(ext_set.peek_size(), 0)
    assert_true(proj.expanded_filter.self_emitted.is_empty())

    proj.dispose()
    owner.dispose()
    assert_true(proj.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-03.1 WB: Mixed batches (B-01, expand_all + external, replace_roots + external) and direct apply_expanded_patches isolation" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let queue = @delta.QueueScheduler::new()
  let ext_set = owner.with_scope(fn() { @delta.rx_set_empty(rt) })
  let roots = [
    wb_tk_node("a", "A", children=[wb_tk_node("a1", "A1")]),
    wb_tk_node("b", "B", children=[wb_tk_node("b1", "B1")]),
  ]
  let proj = match
    TreeKeyProjection::try_new(
      rt,
      owner~,
      roots~,
      expanded_keys=ext_set,
      scheduler=queue,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new failed")
  }

  // 1. B-01 counterexample under QueueScheduler.
  assert_eq(proj.expand("a"), Ok(true))
  ext_set.delete("a")
  assert_eq(proj.collapse("a"), Ok(true))
  ext_set.add("a")
  queue.flush()
  assert_true(proj.is_expanded("a"))
  assert_eq(proj.visible_keys(), ["a", "a1", "b"])
  assert_true(proj.expanded_filter.self_emitted.is_empty())

  // 2. Direct apply_expanded_patches must not be swallowed even with pending self_emitted.
  let runs_before_direct = proj.expanded_patch_apply_runs
  assert_eq(proj.expand("b"), Ok(true))
  assert_false(proj.expanded_filter.self_emitted.is_empty())
  assert_eq(proj.apply_expanded_patches([@delta.SetPatch::Delete("a")]), Ok(()))
  assert_eq(proj.expanded_patch_apply_runs, runs_before_direct + 1)
  assert_false(proj.is_expanded("a"))
  queue.flush()
  // Pending self-emitted Add("b") matched exact fast path -> "a" stays false, "b" stays true.
  assert_false(proj.is_expanded("a"))
  assert_true(proj.is_expanded("b"))
  assert_eq(proj.visible_keys(), ["a", "b", "b1"])

  // 3. Mixed expand_all + external delete before flush converges to ext_set final state.
  assert_eq(proj.expand_all(), Ok(()))
  ext_set.delete("b")
  queue.flush()
  assert_true(proj.is_expanded("a"))
  assert_false(proj.is_expanded("b"))
  assert_eq(proj.visible_keys(), ["a", "a1", "b"])
  assert_true(proj.expanded_filter.self_emitted.is_empty())

  // 4. Mixed replace_roots + external add before flush converges to ext_set final state.
  assert_eq(
    proj.replace_roots([
      wb_tk_node("m", "M", expanded=false, children=[wb_tk_node("m1", "M1")]),
      wb_tk_node("n", "N", expanded=true, children=[wb_tk_node("n1", "N1")]),
    ]),
    Ok(()),
  )
  ext_set.add("m")
  queue.flush()
  assert_true(proj.is_expanded("m"))
  assert_true(proj.is_expanded("n"))
  assert_eq(proj.visible_keys(), ["m", "m1", "n", "n1"])
  assert_true(proj.expanded_filter.self_emitted.is_empty())

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-03.1 WB: 5,000-deep chain with bound external expanded_keys and QueueScheduler triggers 0 redundant runs and 0 child scopes" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let queue = @delta.QueueScheduler::new()
  let ext_set : @delta.RxSet[Int32] = owner.with_scope(fn() {
    @delta.rx_set(rt, [-999])
  })

  let n : Int32 = 5000
  let mut chain = TreeNodeInput::new(key=n - 1, data=n - 1, expanded=false)
  let mut i = n - 2
  while i >= 0 {
    chain = TreeNodeInput::new(key=i, data=i, expanded=false, children=[chain])
    i -= 1
  }

  let proj = match
    TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[chain],
      expanded_keys=ext_set,
      scheduler=queue,
    ) {
    Ok(p) => p
    Err(_) => fail("5k bound try_new failed")
  }
  let diag_before = rt.diagnostics()

  assert_eq(proj.expand_all(), Ok(()))
  queue.flush()
  assert_eq(proj.expanded_patch_apply_runs, 0)
  assert_true(proj.expanded_filter.self_emitted.is_empty())
  assert_eq(proj.visible_count(), n)
  assert_eq(ext_set.peek_size(), n + 1)
  assert_true(ext_set.peek_has(-999))
  assert_eq(rt.diagnostics().active_scopes, diag_before.active_scopes)
  assert_eq(rt.diagnostics().created_scopes, diag_before.created_scopes)

  assert_eq(proj.collapse_all(), Ok(()))
  queue.flush()
  assert_eq(proj.expanded_patch_apply_runs, 0)
  assert_true(proj.expanded_filter.self_emitted.is_empty())
  assert_eq(proj.visible_count(), 1)
  assert_eq(ext_set.peek_size(), 1)
  assert_true(ext_set.peek_has(-999))
  assert_eq(rt.diagnostics().active_scopes, diag_before.active_scopes)
  assert_eq(rt.diagnostics().created_scopes, diag_before.created_scopes)

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
