///|
priv struct DomainNode {
  id : String
  label : String
  expanded : Bool
  kids : Array[DomainNode]
}

///|
fn dnode(
  id : String,
  label : String,
  expanded~ : Bool = false,
  kids~ : Array[DomainNode] = [],
) -> DomainNode {
  { id, label, expanded, kids, }
}

///|
fn tnode(
  key : String,
  data : String,
  expanded~ : Bool = false,
  children~ : Array[@reconcile.TreeNodeInput[String, String]] = [],
) -> @reconcile.TreeNodeInput[String, String] {
  @reconcile.TreeNodeInput::new(key~, data~, expanded~, children~)
}

///|
fn[T, K] target_keys(
  list : @delta.RxList[@reconcile.FlattenedTreeNode[T, K]],
) -> Array[K] {
  let items = list.peek_array()
  let out : Array[K] = Array(capacity=items.length())
  for i = 0; i < items.length(); i = i + 1 {
    out.push(items[i].key)
  }
  out
}

///|
fn[T, K] target_depths(
  list : @delta.RxList[@reconcile.FlattenedTreeNode[T, K]],
) -> Array[Int32] {
  let items = list.peek_array()
  let out : Array[Int32] = Array(capacity=items.length())
  for i = 0; i < items.length(); i = i + 1 {
    out.push(items[i].depth)
  }
  out
}

///|
test "M-02.1 [G1]: TreeProjection dual entrypoints (try_new & try_new_with_accessor)" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // Entrypoint 1: TreeNodeInput
  let roots = [
    tnode("r1", "Root 1", expanded=true, children=[
      tnode("a", "A", expanded=false, children=[tnode("a1", "A1")]),
      tnode("b", "B", expanded=true, children=[tnode("b1", "B1")]),
    ]),
    tnode("r2", "Root 2", expanded=false, children=[tnode("r2a", "R2A")]),
  ]
  let proj = match @reconcile.TreeProjection::try_new(rt, owner~, roots~) {
    Ok(p) => p
    Err(_) => fail("expected TreeProjection::try_new to succeed")
  }

  assert_true(proj.is_alive())
  assert_eq(proj.node_count(), 7)
  assert_eq(proj.visible_count(), 5)
  assert_eq(proj.visible_keys(), ["r1", "a", "b", "b1", "r2"])
  assert_eq(target_keys(proj.target()), ["r1", "a", "b", "b1", "r2"])
  assert_eq(target_depths(proj.target()), [0, 1, 1, 2, 0])
  assert_eq(proj.visible_key_at(0), Some("r1"))
  assert_eq(proj.visible_key_at(4), Some("r2"))
  assert_eq(proj.visible_key_at(-1), None)
  assert_eq(proj.visible_key_at(5), None)
  assert_eq(proj.visible_index_of("b1"), Some(3))
  assert_eq(proj.visible_index_of("a1"), None)
  assert_true(proj.contains_key("a1"))
  assert_false(proj.is_visible("a1"))
  assert_true(proj.is_expanded("r1"))
  assert_false(proj.is_expanded("a"))
  assert_true(proj.expanded_keys().peek_has("r1"))
  assert_true(proj.expanded_keys().peek_has("b"))
  assert_false(proj.expanded_keys().peek_has("a"))

  let snap_b1 = proj.node_snapshot("b1").unwrap()
  assert_eq(snap_b1.key, "b1")
  assert_eq(snap_b1.parent, Some("b"))
  assert_eq(snap_b1.data, "B1")
  assert_eq(snap_b1.depth, 2)
  assert_eq(snap_b1.expanded, false)
  assert_eq(snap_b1.has_children, false)
  assert_eq(snap_b1.child_count, 0)
  assert_eq(snap_b1.visible, true)
  assert_eq(snap_b1.scope_id, proj.visible_scope_id("b1"))

  let snap_a1 = proj.node_snapshot("a1").unwrap()
  assert_eq(snap_a1.visible, false)
  assert_eq(snap_a1.scope_id, None)
  assert_eq(snap_a1.depth, 2)

  // Entrypoint 2: try_new_with_accessor verifies single-pass accessor invocation per node.
  let domain_roots = [
    dnode("d1", "D1", expanded=true, kids=[
      dnode("d1a", "D1A", kids=[dnode("d1a1", "D1A1")]),
      dnode("d1b", "D1B"),
    ]),
    dnode("d2", "D2"),
  ]
  let key_calls : Ref[Int32] = Ref(0)
  let child_calls : Ref[Int32] = Ref(0)
  let proj2 = match
    @reconcile.TreeProjection::try_new_with_accessor(
      rt,
      owner~,
      roots=domain_roots,
      key_of=fn(n) {
        key_calls.val += 1
        n.id
      },
      children_of=fn(n) {
        child_calls.val += 1
        n.kids
      },
      is_expanded=fn(n) { n.expanded },
    ) {
    Ok(p) => p
    Err(_) => fail("expected TreeProjection::try_new_with_accessor to succeed")
  }
  assert_eq(key_calls.val, 5)
  assert_eq(child_calls.val, 5)
  assert_eq(proj2.node_count(), 5)
  assert_eq(proj2.visible_keys(), ["d1", "d1a", "d1b", "d2"])
  assert_eq(target_keys(proj2.target()), ["d1", "d1a", "d1b", "d2"])
  assert_eq(proj2.target().peek_at(0).unwrap().data.peek().label, "D1")
  assert_eq(
    proj2.insert_subtree_with_accessor(
      parent="d1",
      index=1,
      dnode("d1m", "D1M", expanded=true, kids=[dnode("d1m1", "D1M1")]),
      key_of=fn(n) { n.id },
      children_of=fn(n) { n.kids },
      is_expanded=fn(n) { n.expanded },
    ),
    Ok(()),
  )
  assert_eq(proj2.node_count(), 7)
  assert_eq(proj2.visible_keys(), ["d1", "d1a", "d1m", "d1m1", "d1b", "d2"])

  proj.dispose()
  proj2.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(proj2.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [G3]: Local single-Splice expand/collapse with zero SetAt/ReplaceAll and surviving sibling preservation" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  let roots = [
    tnode("r1", "R1", expanded=false, children=[
      tnode("r1a", "R1A", expanded=true, children=[
        tnode("r1a1", "R1A1"),
        tnode("r1a2", "R1A2"),
      ]),
      tnode("r1b", "R1B"),
    ]),
    tnode("r2", "R2", expanded=false, children=[tnode("r2a", "R2A")]),
    tnode("r3", "R3"),
  ]

  let proj = match
    @reconcile.TreeProjection::try_new(rt, owner~, roots~, data_eq=fn(a, b) {
      a == b
    }) {
    Ok(p) => p
    Err(_) => fail("try_new failed")
  }

  let sid_r1 = proj.visible_scope_id("r1").unwrap()
  let sid_r2 = proj.visible_scope_id("r2").unwrap()
  let sid_r3 = proj.visible_scope_id("r3").unwrap()
  let node_r1 = proj.target().peek_at(0).unwrap()
  let node_r2 = proj.target().peek_at(1).unwrap()
  let node_r3 = proj.target().peek_at(2).unwrap()

  // Track sibling autoruns to prove zero spurious sibling rebuilds/re-fires.
  let r2_fires : Ref[Int32] = Ref(0)
  let r3_fires : Ref[Int32] = Ref(0)
  let r1_exp_log : Array[Bool] = []
  let obs_scope = rt.create_scope()
  let patches_log : Array[
    Array[@delta.ListPatch[@reconcile.FlattenedTreeNode[String, String]]],
  ] = []
  obs_scope.with_scope(fn() {
    ignore(
      @delta.autorun(rt, fn() {
        ignore(node_r2.data.get())
        ignore(node_r2.expanded.get())
        ignore(node_r2.has_children.get())
        r2_fires.val += 1
      }),
    )
    ignore(
      @delta.autorun(rt, fn() {
        ignore(node_r3.data.get())
        ignore(node_r3.expanded.get())
        ignore(node_r3.has_children.get())
        r3_fires.val += 1
      }),
    )
    ignore(@delta.autorun(rt, fn() { r1_exp_log.push(node_r1.expanded.get()) }))
    ignore(proj.target().on_change(fn(batch) { patches_log.push(batch) }))
  })
  assert_eq(r2_fires.val, 1)
  assert_eq(r3_fires.val, 1)
  assert_eq(r1_exp_log, [false])

  // Expand r1: must emit strictly 1 local Splice inserting 4 visible descendants (r1a, r1a1, r1a2, r1b).
  assert_eq(proj.expand("r1"), Ok(true))
  assert_eq(proj.visible_keys(), [
    "r1", "r1a", "r1a1", "r1a2", "r1b", "r2", "r3",
  ])
  assert_eq(target_keys(proj.target()), [
    "r1", "r1a", "r1a1", "r1a2", "r1b", "r2", "r3",
  ])
  assert_eq(patches_log.length(), 1)
  assert_eq(patches_log[0].length(), 1)
  match patches_log[0][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 1)
      assert_eq(delete_count, 0)
      assert_eq(deleted.length(), 0)
      assert_eq(inserted.length(), 4)
      assert_eq(inserted[0].key, "r1a")
      assert_eq(inserted[1].key, "r1a1")
      assert_eq(inserted[2].key, "r1a2")
      assert_eq(inserted[3].key, "r1b")
    }
    _ => fail("expected strictly a single ListPatch::Splice on expand")
  }
  assert_eq(r1_exp_log, [false, true])
  assert_eq(proj.visible_scope_id("r1"), Some(sid_r1))
  assert_eq(proj.visible_scope_id("r2"), Some(sid_r2))
  assert_eq(proj.visible_scope_id("r3"), Some(sid_r3))
  assert_eq(r2_fires.val, 1)
  assert_eq(r3_fires.val, 1)

  // Idempotent expand on already expanded r1 emits zero patches.
  assert_eq(proj.expand("r1"), Ok(false))
  assert_eq(patches_log.length(), 1)

  // Collapse r1: must emit strictly 1 local Splice deleting 4 descendants, preserving r1a's remembered expanded=true.
  assert_eq(proj.collapse("r1"), Ok(true))
  assert_eq(proj.visible_keys(), ["r1", "r2", "r3"])
  assert_eq(target_keys(proj.target()), ["r1", "r2", "r3"])
  assert_eq(patches_log.length(), 2)
  assert_eq(patches_log[1].length(), 1)
  match patches_log[1][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 1)
      assert_eq(delete_count, 4)
      assert_eq(deleted.length(), 4)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected strictly a single ListPatch::Splice on collapse")
  }
  assert_eq(r1_exp_log, [false, true, false])
  assert_eq(proj.visible_scope_id("r1"), Some(sid_r1))
  assert_eq(proj.visible_scope_id("r2"), Some(sid_r2))
  assert_eq(proj.visible_scope_id("r3"), Some(sid_r3))
  assert_eq(r2_fires.val, 1)
  assert_eq(r3_fires.val, 1)
  assert_true(proj.is_expanded("r1a"))
  assert_false(proj.is_visible("r1a"))

  // Mutating hidden child r1a while r1 is collapsed emits zero patches, and takes effect on next r1 expand.
  assert_eq(proj.collapse("r1a"), Ok(true))
  assert_eq(patches_log.length(), 2)
  assert_false(proj.is_expanded("r1a"))

  assert_eq(proj.toggle("r1"), Ok(true))
  assert_eq(proj.visible_keys(), ["r1", "r1a", "r1b", "r2", "r3"])
  assert_eq(patches_log.length(), 3)
  assert_eq(patches_log[2].length(), 1)
  match patches_log[2][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 1)
      assert_eq(delete_count, 0)
      assert_eq(deleted.length(), 0)
      assert_eq(inserted.length(), 2)
    }
    _ => fail("expected single local Splice on re-expand")
  }

  // Incremental insert_subtree (including middle index after expanded sibling),
  // insert_subtree_with_accessor, update_data, and remove_subtree preserve sibling ScopeIds.
  assert_eq(
    proj.insert_subtree(
      index=1,
      tnode("r1_5", "R1.5", expanded=true, children=[tnode("r1_5a", "R1.5A")]),
    ),
    Ok(()),
  )
  // Must insert right after r1's entire visible subtree (r1, r1a, r1b), before r2!
  assert_eq(proj.visible_keys(), [
    "r1", "r1a", "r1b", "r1_5", "r1_5a", "r2", "r3",
  ])
  assert_eq(patches_log.length(), 4)
  assert_eq(proj.visible_scope_id("r1"), Some(sid_r1))
  assert_eq(proj.visible_scope_id("r2"), Some(sid_r2))
  assert_eq(proj.visible_scope_id("r3"), Some(sid_r3))
  assert_eq(proj.remove_subtree("r1_5"), Ok(2))
  assert_eq(proj.visible_keys(), ["r1", "r1a", "r1b", "r2", "r3"])
  assert_eq(patches_log.length(), 5)

  assert_eq(
    proj.insert_subtree(
      parent="r3",
      tnode("r3a", "R3A", children=[tnode("r3a1", "R3A1")]),
    ),
    Ok(()),
  )
  assert_eq(node_r3.has_children.peek(), true)
  // r3 is collapsed so inserting r3a emits zero target Splices.
  assert_eq(patches_log.length(), 5)
  assert_eq(proj.expand("r3"), Ok(true))
  assert_eq(proj.visible_keys(), ["r1", "r1a", "r1b", "r2", "r3", "r3a"])
  assert_eq(patches_log.length(), 6)

  // update_data updates fine-grained data Atom with zero target Splices.
  assert_eq(proj.update_data("r1", "R1-updated"), Ok(()))
  assert_eq(node_r1.data.peek(), "R1-updated")
  assert_eq(patches_log.length(), 6)
  assert_eq(proj.visible_scope_id("r1"), Some(sid_r1))

  // remove_subtree emits a single Splice and removes both visible r3a and collapsed child r3a1,
  // updating parent has_children Atom back to false.
  assert_eq(proj.remove_subtree("r3a"), Ok(2))
  assert_eq(node_r3.has_children.peek(), false)
  assert_eq(proj.visible_keys(), ["r1", "r1a", "r1b", "r2", "r3"])
  assert_eq(patches_log.length(), 7)
  assert_eq(proj.visible_scope_id("r2"), Some(sid_r2))
  assert_eq(proj.visible_scope_id("r3"), Some(sid_r3))

  obs_scope.dispose()
  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [G4]: External RxSet initial merge authority, bidirectional sync, anti-reentrancy, and QueueScheduler" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // External RxSet is the single initial source of truth:
  // Input says a=true, b=false; ext_set says only ["b"] -> b expanded, a collapsed!
  let ext_set = owner.with_scope(() => @delta.rx_set(rt, ["b"]))
  let roots = [
    tnode("a", "A", expanded=true, children=[tnode("a1", "A1")]),
    tnode("b", "B", expanded=false, children=[
      tnode("b1", "B1", expanded=true, children=[tnode("b1a", "B1A")]),
    ]),
  ]
  let proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots~,
      expanded_keys=ext_set,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new with external RxSet failed")
  }

  assert_false(proj.is_expanded("a"))
  assert_true(proj.is_expanded("b"))
  assert_false(proj.is_expanded("b1"))
  assert_eq(proj.visible_keys(), ["a", "b", "b1"])

  let splice_batches : Ref[Int32] = Ref(0)
  let obs_scope = rt.create_scope()
  obs_scope.with_scope(fn() {
    ignore(proj.target().on_change(fn(_) { splice_batches.val += 1 }))
  })

  // External RxSet::add drives TreeProjection reactively.
  ext_set.add("a")
  assert_true(proj.is_expanded("a"))
  assert_eq(proj.visible_keys(), ["a", "a1", "b", "b1"])
  assert_eq(splice_batches.val, 1)

  // Imperative collapse updates external RxSet without re-entrant double splice.
  assert_eq(proj.collapse("b"), Ok(true))
  assert_false(ext_set.peek_has("b"))
  assert_eq(proj.visible_keys(), ["a", "a1", "b"])
  assert_eq(splice_batches.val, 2)

  // External RxSet::replace with multiple keys (child before parent) reconciles cleanly.
  ext_set.replace(["b1", "b"])
  assert_eq(proj.visible_keys(), ["a", "b", "b1", "b1a"])
  assert_false(proj.is_expanded("a"))
  assert_true(proj.is_expanded("b"))
  assert_true(proj.is_expanded("b1"))

  // External RxSet::clear collapses everything cleanly.
  ext_set.clear()
  assert_eq(proj.visible_keys(), ["a", "b"])

  // Test QueueScheduler anti-reentrancy + mixed rt.batch imperative & RxSet calls.
  let queue = @delta.QueueScheduler::new()
  let q_set = owner.with_scope(() => @delta.rx_set_empty(rt))
  let q_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("x", "X", children=[tnode("x1", "X1")])],
      expanded_keys=q_set,
      scheduler=queue,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new with QueueScheduler failed")
  }
  let q_splices : Ref[Int32] = Ref(0)
  obs_scope.with_scope(fn() {
    ignore(q_proj.target().on_change(fn(_) { q_splices.val += 1 }))
  })
  assert_eq(q_proj.expand("x"), Ok(true))
  assert_eq(q_proj.visible_keys(), ["x", "x1"])
  assert_eq(q_splices.val, 1)
  // Flushing queued Add("x") emitted by our own expand("x") must be an idempotent no-op.
  queue.flush()
  assert_eq(q_proj.visible_keys(), ["x", "x1"])
  assert_eq(q_splices.val, 1)

  // Mixed batch: q_set.delete("x") then imperative q_proj.expand("x") before flush.
  q_set.delete("x")
  assert_eq(q_proj.expand("x"), Ok(false))
  assert_true(q_set.peek_has("x"))
  queue.flush()
  assert_eq(q_proj.visible_keys(), ["x", "x1"])
  assert_eq(q_splices.val, 1)

  // Readonly derived RxSet allows reactive expansion but rejects imperative expand without abort.
  let ro_base = owner.with_scope(() => @delta.rx_set_empty(rt))
  let ro_other = owner.with_scope(() => @delta.rx_set_empty(rt))
  let ro_derived = owner.with_scope(() => ro_base.union(ro_other))
  assert_true(ro_derived.is_readonly())
  let ro_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("p", "P", children=[tnode("p1", "P1")])],
      expanded_keys=ro_derived,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new with readonly derived RxSet should succeed")
  }
  match ro_proj.expand("p") {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected InvalidPatch when imperatively mutating readonly RxSet")
  }
  ro_base.add("p")
  assert_eq(ro_proj.visible_keys(), ["p", "p1"])

  obs_scope.dispose()
  ro_proj.dispose()
  q_proj.dispose()
  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(q_proj.diagnostics().is_clean())
  assert_true(ro_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [G5]: Duplicate key (collapsed/visible), missing node, invalid index, DISPOSING, and invalid external target guards" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. Duplicate key hidden inside collapsed subtree rejected atomically with zero leaked scopes.
  let scopes_before = rt.diagnostics().active_scopes
  let dup_roots = [
    tnode("r1", "R1", expanded=false, children=[
      tnode("hidden", "H1", children=[tnode("dup", "D1")]),
    ]),
    tnode("r2", "R2", expanded=false, children=[tnode("dup", "D2")]),
  ]
  match @reconcile.TreeProjection::try_new(rt, owner~, roots=dup_roots) {
    Err(DuplicateKey("dup")) => ()
    _ => fail("expected Err(DuplicateKey(\"dup\")) for hidden duplicate")
  }
  assert_eq(rt.diagnostics().active_scopes, scopes_before)

  // 2. Disposed or readonly external target rejected atomically without abort.
  let disposed_target : @delta.RxList[
    @reconcile.FlattenedTreeNode[String, String],
  ] = @delta.rx_list_empty(rt)
  disposed_target.dispose()
  match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("r1", "R1")],
      target=disposed_target,
    ) {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) for disposed external target")
  }
  assert_eq(rt.diagnostics().active_scopes, scopes_before)

  let ro_src : @delta.RxList[@reconcile.FlattenedTreeNode[String, String]] = owner.with_scope(() => {
      @delta.rx_list_empty(rt)
    },
  )
  let ro_target = owner.with_scope(() => @delta.filter(ro_src, fn(_) { true }))
  assert_true(ro_target.is_readonly())
  match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("r1", "R1")],
      target=ro_target,
    ) {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) for readonly external target")
  }

  // 3. Disposed external expanded_keys rejected atomically.
  let disposed_set : @delta.RxSet[String] = @delta.rx_set_empty(rt)
  disposed_set.dispose()
  match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("r1", "R1")],
      expanded_keys=disposed_set,
    ) {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) for disposed expanded_keys")
  }

  // 4. Runtime duplicate key, NodeNotFound, and InvalidIndex leave existing tree intact.
  let errors : Array[@reconcile.ReconcileError[String]] = []
  let proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("r1", "R1", expanded=false, children=[tnode("c1", "C1")])],
      on_error=fn(e) { errors.push(e) },
    ) {
    Ok(p) => p
    Err(_) => fail("try_new failed")
  }
  assert_eq(
    proj.insert_subtree(tnode("r2", "R2", children=[tnode("c1", "DUP")])),
    Err(DuplicateKey("c1")),
  )
  assert_eq(proj.node_count(), 2)
  assert_eq(proj.visible_keys(), ["r1"])
  assert_eq(proj.expand("missing"), Err(NodeNotFound("missing")))
  assert_eq(proj.remove_subtree("missing"), Err(NodeNotFound("missing")))
  assert_eq(proj.update_data("missing", "X"), Err(NodeNotFound("missing")))
  assert_eq(
    proj.insert_subtree(parent="missing", tnode("x", "X")),
    Err(NodeNotFound("missing")),
  )
  assert_eq(
    proj.insert_subtree(index=-1, tnode("x", "X")),
    Err(InvalidIndex(-1)),
  )
  assert_eq(proj.insert_subtree(index=2, tnode("x", "X")), Err(InvalidIndex(2)))
  assert_eq(errors.length(), 7)
  assert_eq(proj.stats().rejected_ops, 7)
  assert_eq(proj.last_error(), Some(InvalidIndex(2)))
  proj.clear_error()
  assert_eq(proj.last_error(), None)
  proj.dispose()

  // 5. Parent disposed & DISPOSING sibling cleanup late callback rejection with zero Arena allocation.
  let empty_roots : Array[@reconcile.TreeNodeInput[String, String]] = []
  let dead_owner = rt.create_scope()
  dead_owner.dispose()
  match
    @reconcile.TreeProjection::try_new(rt, owner=dead_owner, roots=empty_roots) {
    Err(ParentScopeDisposed) => ()
    _ => fail("expected ParentScopeDisposed on already-disposed owner")
  }

  let parent_scope = rt.create_scope()
  let ext_exp = rt.create_scope()
  let late_exp_set = ext_exp.with_scope(() => @delta.rx_set_empty(rt))
  let disposing_try_new_rejected : Ref[Bool] = Ref(false)
  let disposing_expand_rejected : Ref[Bool] = Ref(false)
  let disposing_insert_rejected : Ref[Bool] = Ref(false)
  let disposing_rxset_rejected : Ref[Bool] = Ref(false)

  // Create projection first, then register a sibling scope whose cleanup fires during parent DISPOSING.
  let late_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner=parent_scope,
      roots=[tnode("k1", "K1", expanded=false, children=[tnode("k1a", "K1A")])],
      expanded_keys=late_exp_set,
      on_error=fn(err) {
        if err == ParentScopeDisposed {
          disposing_rxset_rejected.val = true
        }
      },
    ) {
    Ok(p) => p
    Err(_) => fail("late_proj try_new failed")
  }
  let sibling = rt.try_create_child_scope(owner=parent_scope).unwrap()
  sibling.on_cleanup(fn() {
    match
      @reconcile.TreeProjection::try_new(
        rt,
        owner=parent_scope,
        roots=empty_roots,
      ) {
      Err(ParentScopeDisposed) => disposing_try_new_rejected.val = true
      _ => ()
    }
    match late_proj.expand("k1") {
      Err(ParentScopeDisposed) => disposing_expand_rejected.val = true
      _ => ()
    }
    match late_proj.insert_subtree(tnode("k2", "K2")) {
      Err(ParentScopeDisposed) => disposing_insert_rejected.val = true
      _ => ()
    }
    disposing_rxset_rejected.val = false
    // Mutating external RxSet during DISPOSING must not allocate any node scopes.
    late_exp_set.add("k1")
    // Direct patch delivery during DISPOSING must also reject with ParentScopeDisposed.
    match late_proj.apply_expanded_patches([@delta.SetPatch::Add("k1")]) {
      Err(ParentScopeDisposed) => ()
      _ => disposing_rxset_rejected.val = false
    }
  })

  parent_scope.dispose()
  assert_true(disposing_try_new_rejected.val)
  assert_true(disposing_expand_rejected.val)
  assert_true(disposing_insert_rejected.val)
  assert_true(disposing_rxset_rejected.val)
  assert_true(late_proj.diagnostics().is_clean())

  // 6. External target disposed mid-flight rejected safely without abort.
  let ext_target_scope = rt.create_scope()
  let ext_target : @delta.RxList[@reconcile.FlattenedTreeNode[String, String]] = ext_target_scope.with_scope(() => {
      @delta.rx_list_empty(rt)
    },
  )
  let live_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("m1", "M1", children=[tnode("m1a", "M1A")])],
      target=ext_target,
    ) {
    Ok(p) => p
    Err(_) => fail("live_proj try_new failed")
  }
  ext_target.dispose()
  match live_proj.expand("m1") {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) when external target was disposed")
  }
  live_proj.dispose()

  ext_target_scope.dispose()
  ext_exp.dispose()
  owner.dispose()
  assert_true(live_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [G6]: Collapse releases hidden node scopes/Atoms immediately and dual disposal paths reach double is_clean()" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // Path A: Internal target + explicit dispose + collapse release precision.
  let roots = [
    tnode("r1", "R1", expanded=false, children=[
      tnode("c1", "C1", expanded=true, children=[
        tnode("g1", "G1"),
        tnode("g2", "G2"),
      ]),
      tnode("c2", "C2"),
    ]),
    tnode("r2", "R2"),
  ]
  let proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots~,
      data_eq=fn(a, b) { a == b },
      on_error=fn(_) { () },
    ) {
    Ok(p) => p
    Err(_) => fail("try_new failed")
  }

  let diag_collapsed = rt.diagnostics()
  assert_eq(proj.diagnostics().active_entries, 2)
  assert_eq(proj.diagnostics().active_scopes, 3) // projection_scope + 2 visible nodes
  assert_eq(proj.diagnostics().active_subscriptions, 1)
  assert_eq(proj.diagnostics().retained_closures, 2)

  // Expand r1 -> adds 4 visible nodes (4 scopes, 4*3 = 12 Atoms).
  assert_eq(proj.expand("r1"), Ok(true))
  let diag_expanded = rt.diagnostics()
  assert_eq(proj.diagnostics().active_entries, 6)
  assert_eq(proj.diagnostics().active_scopes, 7)
  assert_eq(diag_expanded.active_scopes, diag_collapsed.active_scopes + 4)
  assert_eq(diag_expanded.active_atoms, diag_collapsed.active_atoms + 12)

  // Collapse r1 -> immediately disposes all 4 descendant node_scopes and 12 Atoms.
  assert_eq(proj.collapse("r1"), Ok(true))
  let diag_after_collapse = rt.diagnostics()
  assert_eq(proj.diagnostics().active_entries, 2)
  assert_eq(proj.diagnostics().active_scopes, 3)
  assert_eq(diag_after_collapse.active_scopes, diag_collapsed.active_scopes)
  assert_eq(diag_after_collapse.active_atoms, diag_collapsed.active_atoms)

  proj.dispose()
  assert_false(proj.is_alive())
  assert_true(proj.diagnostics().is_clean())

  // Path B: External target & external expanded_keys; explicit dispose clears external target without disposing it.
  let ext_scope = rt.create_scope()
  let ext_target : @delta.RxList[@reconcile.FlattenedTreeNode[String, String]] = ext_scope.with_scope(() => {
      @delta.rx_list_empty(rt)
    },
  )
  let ext_set = ext_scope.with_scope(() => @delta.rx_set(rt, ["x1"]))
  let rt_before_ext_proj = rt.diagnostics()
  let ext_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[tnode("x1", "X1", children=[tnode("x1a", "X1A")])],
      target=ext_target,
      expanded_keys=ext_set,
      on_error=fn(_) { () },
    ) {
    Ok(p) => p
    Err(_) => fail("ext_proj try_new failed")
  }
  assert_eq(ext_target.peek_length(), 2)
  ext_proj.dispose()
  assert_true(ext_proj.diagnostics().is_clean())
  // External target cleared but still alive; external expanded_keys untouched and alive.
  assert_true(ext_target.is_alive())
  assert_eq(ext_target.peek_length(), 0)
  assert_true(ext_set.is_alive())
  assert_true(ext_set.peek_has("x1"))
  // Runtime counters returned strictly to baseline before ext_proj was created.
  let rt_after_ext_proj = rt.diagnostics()
  assert_eq(rt_after_ext_proj.active_scopes, rt_before_ext_proj.active_scopes)
  assert_eq(rt_after_ext_proj.active_atoms, rt_before_ext_proj.active_atoms)
  assert_eq(rt_after_ext_proj.active_effects, rt_before_ext_proj.active_effects)

  // Path C: Cascading parent owner.dispose() cleans up projection and all closures/scopes.
  let cascade_owner = rt.create_scope()
  let cascade_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner=cascade_owner,
      roots=[tnode("z1", "Z1", expanded=true, children=[tnode("z1a", "Z1A")])],
      data_eq=fn(a, b) { a == b },
      on_error=fn(_) { () },
    ) {
    Ok(p) => p
    Err(_) => fail("cascade_proj try_new failed")
  }
  assert_eq(cascade_proj.visible_count(), 2)
  cascade_owner.dispose()
  assert_false(cascade_proj.is_alive())
  assert_true(cascade_proj.diagnostics().is_clean())

  ext_scope.dispose()
  owner.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P1-1: TreeProjection rejects all 9 mutating methods in cross-sibling DISPOSING window with zero side effects" {
  let rt = @delta.Runtime::new()

  // Test both direct parent teardown (depth = 0) and grandparent teardown (depth = 1).
  for depth = 0; depth < 2; depth = depth + 1 {
    let root = rt.create_scope()
    let parent = if depth == 0 {
      root
    } else {
      rt.try_create_child_scope(owner=root).unwrap()
    }
    let ext_scope = rt.create_scope()
    let ext_target : @delta.RxList[@reconcile.FlattenedTreeNode[String, String]] = ext_scope.with_scope(() => {
        @delta.rx_list_empty(rt)
      },
    )
    let ext_exp = ext_scope.with_scope(() => @delta.rx_set(rt, ["r1"]))
    let errors : Array[@reconcile.ReconcileError[String]] = []

    let proj = match
      @reconcile.TreeProjection::try_new(
        rt,
        owner=parent,
        roots=[
          tnode("r1", "R1", expanded=true, children=[
            tnode("c1", "C1"),
            tnode("c2", "C2"),
          ]),
          tnode("leaf", "LEAF", expanded=false),
        ],
        expanded_keys=ext_exp,
        target=ext_target,
        on_error=fn(err) { errors.push(err) },
      ) {
      Ok(p) => p
      Err(_) => fail("expected TreeProjection")
    }
    assert_eq(proj.visible_keys(), ["r1", "c1", "c2", "leaf"])
    assert_eq(ext_target.peek_length(), 4)

    let sibling = rt.try_create_child_scope(owner=root).unwrap()
    let mut ran_cleanup = false
    let mut parent_alive_raw = false
    let mut scope_alive_raw = false
    let mut proj_alive_in_window = true
    let mut diag_scopes_in_window : Int32 = -1
    let mut res_collapse : Result[Bool, @reconcile.ReconcileError[String]] = Ok(
      true,
    )
    let mut res_expand_leaf : Result[Bool, @reconcile.ReconcileError[String]] = Ok(
      true,
    )
    let mut res_toggle : Result[Bool, @reconcile.ReconcileError[String]] = Ok(
      true,
    )
    let mut res_set_exp : Result[Bool, @reconcile.ReconcileError[String]] = Ok(
      true,
    )
    let mut res_patches : Result[Unit, @reconcile.ReconcileError[String]] = Ok(
      (),
    )
    let mut res_update : Result[Unit, @reconcile.ReconcileError[String]] = Ok(
      (),
    )
    let mut res_remove : Result[Int32, @reconcile.ReconcileError[String]] = Ok(0)
    let mut res_insert : Result[Unit, @reconcile.ReconcileError[String]] = Ok(
      (),
    )
    let mut res_insert_acc : Result[Unit, @reconcile.ReconcileError[String]] = Ok(
      (),
    )
    let mut vis_after : Array[String] = []
    let mut node_count_after : Int32 = -1
    let mut ext_target_len_after : Int32 = -1
    let mut r1_data_after = ""
    let mut r1_exp_after = false
    let mut leaf_exp_after = true
    let mut ext_exp_has_r1 = false
    let mut ext_exp_has_leaf = true
    let mut scope_alloc_delta : Int32 = -1
    let mut stats_splices : Int32 = -1
    let mut stats_ops_sum : Int32 = -1
    let mut errors_in_window : Int32 = -1

    sibling.on_cleanup(fn() {
      ran_cleanup = true
      parent_alive_raw = parent.is_alive()
      scope_alive_raw = proj.scope().is_alive()
      proj_alive_in_window = proj.is_alive()
      diag_scopes_in_window = proj.diagnostics().active_scopes

      let scopes_before = rt.diagnostics().created_scopes
      let e0 = errors.length()

      // Non-allocating mutating methods (previously bypassed allocation guards):
      res_collapse = proj.collapse("r1")
      res_expand_leaf = proj.expand("leaf")
      res_toggle = proj.toggle("r1")
      res_set_exp = proj.set_expanded("r1", false)
      res_patches = proj.apply_expanded_patches([
        @delta.SetPatch::Delete("r1"),
        @delta.SetPatch::Add("leaf"),
      ])
      res_update = proj.update_data("r1", "GHOST_DATA")
      res_remove = proj.remove_subtree("c1")
      // Allocating mutating methods:
      res_insert = proj.insert_subtree(tnode("g1", "G1"))
      res_insert_acc = proj.insert_subtree_with_accessor(
        parent="r1",
        "g2",
        key_of=fn(s) { s },
        children_of=fn(_) { [] },
      )

      vis_after = proj.visible_keys()
      node_count_after = proj.node_count()
      ext_target_len_after = ext_target.peek_length()
      r1_data_after = proj.node_snapshot("r1").unwrap().data
      r1_exp_after = proj.is_expanded("r1")
      leaf_exp_after = proj.is_expanded("leaf")
      ext_exp_has_r1 = ext_exp.peek_has("r1")
      ext_exp_has_leaf = ext_exp.peek_has("leaf")
      scope_alloc_delta = rt.diagnostics().created_scopes - scopes_before
      let st = proj.stats()
      stats_splices = st.total_splices
      stats_ops_sum = st.expand_ops +
        st.collapse_ops +
        st.insert_ops +
        st.remove_ops +
        st.update_ops
      errors_in_window = errors.length() - e0
    })

    root.dispose()

    assert_true(ran_cleanup)
    if depth == 0 {
      assert_false(parent_alive_raw)
    } else {
      assert_true(parent_alive_raw)
    }
    assert_true(scope_alive_raw)
    assert_false(proj_alive_in_window)
    assert_eq(diag_scopes_in_window, 0)
    assert_eq(res_collapse, Err(ParentScopeDisposed))
    assert_eq(res_expand_leaf, Err(ParentScopeDisposed))
    assert_eq(res_toggle, Err(ParentScopeDisposed))
    assert_eq(res_set_exp, Err(ParentScopeDisposed))
    assert_eq(res_patches, Err(ParentScopeDisposed))
    assert_eq(res_update, Err(ParentScopeDisposed))
    assert_eq(res_remove, Err(ParentScopeDisposed))
    assert_eq(res_insert, Err(ParentScopeDisposed))
    assert_eq(res_insert_acc, Err(ParentScopeDisposed))
    assert_eq(vis_after, ["r1", "c1", "c2", "leaf"])
    assert_eq(node_count_after, 4)
    assert_eq(ext_target_len_after, 4)
    assert_eq(r1_data_after, "R1")
    assert_true(r1_exp_after)
    assert_false(leaf_exp_after)
    assert_true(ext_exp_has_r1)
    assert_false(ext_exp_has_leaf)
    assert_eq(scope_alloc_delta, 0)
    assert_eq(stats_splices, 0)
    assert_eq(stats_ops_sum, 0)
    assert_eq(errors_in_window, 9)
    for i = 0; i < errors.length(); i = i + 1 {
      assert_eq(errors[i], ParentScopeDisposed)
    }
    assert_false(proj.is_alive())
    assert_true(proj.diagnostics().is_clean())
    ext_scope.dispose()
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-02.1 [C-02 / B-01]: Black-box mixed external & imperative expanded_set batches converge cleanly under QueueScheduler and rt.batch" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let queue = @delta.QueueScheduler::new()
  let ext_set = owner.with_scope(() => @delta.rx_set_empty(rt))
  let proj = @reconcile.TreeProjection::try_new(
    rt,
    owner~,
    roots=[
      tnode("a", "A", children=[tnode("a1", "A1")]),
      tnode("b", "B", children=[tnode("b1", "B1")]),
      tnode("c", "C", children=[tnode("c1", "C1")]),
    ],
    expanded_keys=ext_set,
    scheduler=queue,
  ).unwrap()

  // 1. B-01 counterexample under QueueScheduler
  assert_eq(proj.expand("a"), Ok(true))
  ext_set.delete("a")
  assert_eq(proj.collapse("a"), Ok(true))
  ext_set.add("a")
  queue.flush()
  assert_true(proj.is_expanded("a"))
  assert_true(ext_set.peek_has("a"))
  assert_eq(proj.visible_keys(), ["a", "a1", "b", "c"])
  assert_eq(target_keys(proj.target()), ["a", "a1", "b", "c"])

  // 2. Replace mixed with imperative expand/collapse in one deferred wave
  assert_eq(proj.expand("b"), Ok(true))
  ext_set.replace(["b", "c", "unknown_key"])
  assert_eq(proj.collapse("b"), Ok(true))
  queue.flush()
  assert_false(proj.is_expanded("a"))
  assert_false(proj.is_expanded("b"))
  assert_true(proj.is_expanded("c"))
  assert_false(ext_set.peek_has("a"))
  assert_false(ext_set.peek_has("b"))
  assert_true(ext_set.peek_has("c"))
  assert_eq(proj.visible_keys(), ["a", "b", "c", "c1"])
  assert_eq(target_keys(proj.target()), ["a", "b", "c", "c1"])

  // 3. External add -> imperative expand, and imperative collapse -> external add
  ext_set.add("a")
  assert_eq(proj.expand("a"), Ok(true))
  assert_eq(proj.collapse("c"), Ok(true))
  ext_set.add("c")
  queue.flush()
  assert_true(proj.is_expanded("a"))
  assert_false(proj.is_expanded("b"))
  assert_true(proj.is_expanded("c"))
  assert_eq(proj.visible_keys(), ["a", "a1", "b", "c", "c1"])

  // 4. Synchronous outer rt.batch mixed wave (Replace + clear + imperative)
  let sync_set = owner.with_scope(() => @delta.rx_set(rt, ["a"]))
  let sync_proj = @reconcile.TreeProjection::try_new(
    rt,
    owner~,
    roots=[
      tnode("a", "A", children=[tnode("a1", "A1")]),
      tnode("b", "B", children=[tnode("b1", "B1")]),
      tnode("c", "C", children=[tnode("c1", "C1")]),
    ],
    expanded_keys=sync_set,
  ).unwrap()
  let splice_events : Ref[Int32] = Ref(0)
  let obs_scope = rt.create_scope()
  obs_scope.with_scope(fn() {
    ignore(sync_proj.target().on_change(fn(_) { splice_events.val += 1 }))
  })
  rt.batch(fn() {
    ignore(sync_proj.expand("b"))
    sync_set.replace(["c"])
    ignore(sync_proj.expand("a"))
  })
  assert_true(sync_proj.is_expanded("a"))
  assert_false(sync_proj.is_expanded("b"))
  assert_true(sync_proj.is_expanded("c"))
  assert_eq(sync_proj.visible_keys(), ["a", "a1", "b", "c", "c1"])
  assert_eq(target_keys(sync_proj.target()), ["a", "a1", "b", "c", "c1"])

  // Pure imperative batch emits strictly one coalesced target on_change and zero redundant re-applies.
  let before_pure = splice_events.val
  rt.batch(fn() {
    ignore(sync_proj.collapse("a"))
    ignore(sync_proj.expand("b"))
  })
  assert_eq(splice_events.val, before_pure + 1)
  assert_eq(sync_proj.visible_keys(), ["a", "b", "b1", "c", "c1"])

  // 5. Public apply_expanded_patches works while deferred self-emitted patch is queued,
  //    and dispose while pending leaves both diagnostics clean.
  assert_eq(proj.collapse("a"), Ok(true))
  assert_eq(proj.apply_expanded_patches([@delta.SetPatch::Add("b")]), Ok(()))
  assert_true(proj.is_expanded("b"))
  proj.dispose()
  queue.flush()
  assert_true(proj.diagnostics().is_clean())

  obs_scope.dispose()
  sync_proj.dispose()
  owner.dispose()
  assert_true(sync_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
