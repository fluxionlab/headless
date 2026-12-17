///|
fn tknode(
  key : String,
  data : String,
  expanded? : Bool = false,
  children? : Array[@reconcile.TreeNodeInput[String, String]] = [],
) -> @reconcile.TreeNodeInput[String, String] {
  @reconcile.TreeNodeInput::new(key~, data~, expanded~, children~)
}

///|
struct TkDomainNode {
  id : String
  label : String
  open : Bool
  kids : Array[TkDomainNode]
}

///|
priv struct TkRefNode {
  mut data : String
  parent : String?
  children : Array[String]
  mut expanded : Bool
  depth : Int32
}

///|
priv struct TkRefTree {
  mut roots : Array[String]
  mut nodes : Map[String, TkRefNode]
}

///|
fn TkRefTree::new() -> TkRefTree {
  { roots: [], nodes: Map([]) }
}

///|
fn TkRefTree::load_inputs(
  self : TkRefTree,
  inputs : Array[@reconcile.TreeNodeInput[String, String]],
  expanded_override : @delta.RxSet[String]?,
) -> Unit {
  self.roots = []
  self.nodes = Map([])
  let stack : Array[(@reconcile.TreeNodeInput[String, String], String?, Int32)] = []
  let mut r = inputs.length() - 1
  while r >= 0 {
    stack.push((inputs[r], None, 0))
    r -= 1
  }
  while !stack.is_empty() {
    let (inp, parent, depth) = stack.pop().unwrap()
    let exp = match expanded_override {
      Some(s) => s.peek_has(inp.key)
      None => inp.expanded
    }
    let ckeys : Array[String] = Array(capacity=inp.children.length())
    for i = 0; i < inp.children.length(); i = i + 1 {
      ckeys.push(inp.children[i].key)
    }
    self.nodes.set(inp.key, {
      data: inp.data,
      parent,
      children: ckeys,
      expanded: exp,
      depth,
    })
    if depth == 0 {
      self.roots.push(inp.key)
    }
    let mut c = inp.children.length() - 1
    while c >= 0 {
      stack.push((inp.children[c], Some(inp.key), depth + 1))
      c -= 1
    }
  }
}

///|
fn TkRefTree::dfs_visible(self : TkRefTree) -> Array[String] {
  let out : Array[String] = []
  let stack : Array[String] = []
  let mut r = self.roots.length() - 1
  while r >= 0 {
    stack.push(self.roots[r])
    r -= 1
  }
  while !stack.is_empty() {
    let k = stack.pop().unwrap()
    out.push(k)
    match self.nodes.get(k) {
      Some(rec) =>
        if rec.expanded {
          let mut c = rec.children.length() - 1
          while c >= 0 {
            stack.push(rec.children[c])
            c -= 1
          }
        }
      None => ()
    }
  }
  out
}

///|
fn TkRefTree::insert_at(
  self : TkRefTree,
  parent : String?,
  idx : Int32,
  inp : @reconcile.TreeNodeInput[String, String],
  expanded_override : @delta.RxSet[String]?,
) -> Unit {
  let base_depth : Int32 = match parent {
    None => 0
    Some(pk) => self.nodes.get(pk).unwrap().depth + 1
  }
  let stack : Array[(@reconcile.TreeNodeInput[String, String], String?, Int32)] = [
    (inp, parent, base_depth),
  ]
  while !stack.is_empty() {
    let (cur, p, d) = stack.pop().unwrap()
    let exp = match expanded_override {
      Some(s) => s.peek_has(cur.key)
      None => cur.expanded
    }
    let ckeys : Array[String] = Array(capacity=cur.children.length())
    for i = 0; i < cur.children.length(); i = i + 1 {
      ckeys.push(cur.children[i].key)
    }
    self.nodes.set(cur.key, {
      data: cur.data,
      parent: p,
      children: ckeys,
      expanded: exp,
      depth: d,
    })
    let mut c = cur.children.length() - 1
    while c >= 0 {
      stack.push((cur.children[c], Some(cur.key), d + 1))
      c -= 1
    }
  }
  match parent {
    None => {
      let arr = self.roots
      arr.push(inp.key)
      let mut i = arr.length() - 1
      while i > idx {
        arr[i] = arr[i - 1]
        i -= 1
      }
      arr[idx] = inp.key
    }
    Some(pk) => {
      let arr = self.nodes.get(pk).unwrap().children
      arr.push(inp.key)
      let mut i = arr.length() - 1
      while i > idx {
        arr[i] = arr[i - 1]
        i -= 1
      }
      arr[idx] = inp.key
    }
  }
}

///|
fn TkRefTree::remove_subtree(self : TkRefTree, key : String) -> Int32 {
  let target = self.nodes.get(key).unwrap()
  match target.parent {
    None => {
      let arr = self.roots
      let mut found = -1
      for i = 0; i < arr.length(); i = i + 1 {
        if arr[i] == key {
          found = i
          break
        }
      }
      if found >= 0 {
        for i = found; i + 1 < arr.length(); i = i + 1 {
          arr[i] = arr[i + 1]
        }
        ignore(arr.pop())
      }
    }
    Some(pk) => {
      let arr = self.nodes.get(pk).unwrap().children
      let mut found = -1
      for i = 0; i < arr.length(); i = i + 1 {
        if arr[i] == key {
          found = i
          break
        }
      }
      if found >= 0 {
        for i = found; i + 1 < arr.length(); i = i + 1 {
          arr[i] = arr[i + 1]
        }
        ignore(arr.pop())
      }
    }
  }
  let stack : Array[String] = [key]
  let mut count : Int32 = 0
  while !stack.is_empty() {
    let k = stack.pop().unwrap()
    match self.nodes.get(k) {
      Some(rec) => {
        for i = 0; i < rec.children.length(); i = i + 1 {
          stack.push(rec.children[i])
        }
        self.nodes.remove(k)
        count += 1
      }
      None => ()
    }
  }
  count
}

///|
fn verify_tk_against_ref(
  proj : @reconcile.TreeKeyProjection[String, String],
  ref_tree : TkRefTree,
) -> Unit raise {
  let expected_vis = ref_tree.dfs_visible()
  assert_eq(proj.visible_keys(), expected_vis)
  assert_eq(proj.target().peek_array(), expected_vis)
  assert_eq(proj.visible_count(), expected_vis.length())
  assert_eq(proj.node_count(), ref_tree.nodes.length())
  assert_eq(proj.diagnostics().active_scopes, 1)
  assert_eq(proj.diagnostics().active_entries, ref_tree.nodes.length())

  let vis_map : Map[String, Int32] = Map([], capacity=expected_vis.length())
  for i = 0; i < expected_vis.length(); i = i + 1 {
    let k = expected_vis[i]
    vis_map.set(k, i)
    assert_eq(proj.visible_key_at(i), Some(k))
    assert_eq(proj.visible_index_of(k), Some(i))
    assert_true(proj.is_visible(k))
  }
  assert_eq(proj.visible_key_at(-1), None)
  assert_eq(proj.visible_key_at(expected_vis.length()), None)

  ref_tree.nodes.each((k, rec) => {
    assert_true(proj.contains_key(k))
    assert_eq(proj.depth(k), Some(rec.depth))
    assert_eq(proj.parent_key(k), rec.parent)
    assert_eq(proj.data(k), Some(rec.data))
    assert_eq(proj.is_expanded(k), rec.expanded)
    assert_eq(proj.has_children(k), !rec.children.is_empty())
    assert_eq(proj.child_count(k), rec.children.length())
    assert_eq(proj.children_of(k), rec.children)
    let is_vis = vis_map.contains(k)
    assert_eq(proj.is_visible(k), is_vis)
    assert_eq(proj.visible_index_of(k), vis_map.get(k))
    match proj.node_snapshot(k) {
      Some(snap) => {
        assert_eq(snap.key, k)
        assert_eq(snap.parent, rec.parent)
        assert_eq(snap.data, rec.data)
        assert_eq(snap.depth, rec.depth)
        assert_eq(snap.expanded, rec.expanded)
        assert_eq(snap.has_children, !rec.children.is_empty())
        assert_eq(snap.child_count, rec.children.length())
        assert_eq(snap.visible, is_vis)
        assert_eq(snap.scope_id, None)
      }
      None => abort("missing node_snapshot for existing key")
    }
  })
}

///|
test "M-03.1 [C-03]: TreeKeyProjection all 15 O(1) queries, try_new_with_accessor, and zero per-row scopes" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  let roots = [
    tknode("r1", "Root 1", expanded=true, children=[
      tknode("c1", "Child 1", expanded=false, children=[
        tknode("g1", "Grandchild 1"),
      ]),
      tknode("c2", "Child 2"),
    ]),
    tknode("r2", "Root 2"),
  ]
  let proj = match @reconcile.TreeKeyProjection::try_new(rt, owner~, roots~) {
    Ok(p) => p
    Err(_) => fail("expected TreeKeyProjection::try_new Ok")
  }

  assert_true(proj.is_alive())
  assert_true(proj.expanded_keys() is None)
  assert_eq(proj.diagnostics().active_scopes, 1)
  assert_eq(proj.diagnostics().active_entries, 5)
  assert_eq(proj.diagnostics().active_subscriptions, 0)
  assert_eq(proj.diagnostics().retained_closures, 0)
  assert_eq(proj.node_count(), 5)
  assert_eq(proj.visible_count(), 4)
  assert_eq(proj.visible_keys(), ["r1", "c1", "c2", "r2"])
  assert_eq(proj.target().peek_array(), ["r1", "c1", "c2", "r2"])
  assert_eq(proj.visible_key_at(0), Some("r1"))
  assert_eq(proj.visible_key_at(3), Some("r2"))
  assert_eq(proj.visible_key_at(-1), None)
  assert_eq(proj.visible_key_at(4), None)

  assert_eq(proj.depth("r1"), Some(0))
  assert_eq(proj.depth("c1"), Some(1))
  assert_eq(proj.depth("g1"), Some(2))
  assert_eq(proj.depth("missing"), None)

  assert_true(proj.has_children("r1"))
  assert_true(proj.has_children("c1"))
  assert_false(proj.has_children("g1"))
  assert_false(proj.has_children("missing"))

  assert_true(proj.is_expanded("r1"))
  assert_false(proj.is_expanded("c1"))
  assert_false(proj.is_expanded("missing"))

  assert_eq(proj.parent_key("r1"), None)
  assert_eq(proj.parent_key("c1"), Some("r1"))
  assert_eq(proj.parent_key("g1"), Some("c1"))
  assert_eq(proj.parent_key("missing"), None)

  assert_eq(proj.data("r1"), Some("Root 1"))
  assert_eq(proj.data("g1"), Some("Grandchild 1"))
  assert_eq(proj.data("missing"), None)

  assert_eq(proj.child_count("r1"), 2)
  assert_eq(proj.child_count("c1"), 1)
  assert_eq(proj.child_count("c2"), 0)
  assert_eq(proj.child_count("missing"), 0)

  let r1_kids = proj.children_of("r1")
  assert_eq(r1_kids, ["c1", "c2"])
  // Defensive copy check
  r1_kids.push("mutated")
  assert_eq(proj.children_of("r1"), ["c1", "c2"])
  assert_eq(proj.children_of("missing"), [])

  let vk_copy = proj.visible_keys()
  vk_copy.push("mutated")
  assert_eq(proj.visible_keys(), ["r1", "c1", "c2", "r2"])

  assert_true(proj.contains_key("g1"))
  assert_false(proj.contains_key("missing"))
  assert_true(proj.is_visible("c1"))
  assert_false(proj.is_visible("g1"))
  assert_eq(proj.visible_index_of("c1"), Some(1))
  assert_eq(proj.visible_index_of("g1"), None)
  assert_eq(proj.visible_index_of("missing"), None)

  match proj.node_snapshot("c1") {
    Some(s) => {
      assert_eq(s.key, "c1")
      assert_eq(s.parent, Some("r1"))
      assert_eq(s.data, "Child 1")
      assert_eq(s.depth, 1)
      assert_eq(s.expanded, false)
      assert_eq(s.has_children, true)
      assert_eq(s.child_count, 1)
      assert_eq(s.visible, true)
      assert_eq(s.scope_id, None)
    }
    None => fail("expected Some snapshot for c1")
  }
  assert_true(proj.node_snapshot("missing") is None)

  // try_new_with_accessor invokes key_of / children_of strictly once per node.
  let key_calls = Ref(0)
  let children_calls = Ref(0)
  let dom_roots : Array[TkDomainNode] = [
    {
      id: "d1",
      label: "D1",
      open: true,
      kids: [{ id: "d1a", label: "D1A", open: false, kids: [] }],
    },
    { id: "d2", label: "D2", open: false, kids: [] },
  ]
  let acc_proj = match
    @reconcile.TreeKeyProjection::try_new_with_accessor(
      rt,
      owner~,
      roots=dom_roots,
      key_of=fn(n) {
        key_calls.val += 1
        n.id
      },
      children_of=fn(n) {
        children_calls.val += 1
        n.kids
      },
      is_expanded=fn(n) { n.open },
    ) {
    Ok(p) => p
    Err(_) => fail("expected try_new_with_accessor Ok")
  }
  assert_eq(key_calls.val, 3)
  assert_eq(children_calls.val, 3)
  assert_eq(acc_proj.visible_keys(), ["d1", "d1a", "d2"])
  assert_eq(acc_proj.depth("d1a"), Some(1))
  assert_eq(acc_proj.data("d1a").unwrap().label, "D1A")
  assert_eq(acc_proj.diagnostics().active_scopes, 1)

  acc_proj.dispose()
  proj.dispose()
  proj.dispose() // idempotent
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(acc_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-03.1 [C-03]: Incremental expand/collapse/toggle/insert/remove/update_data with zero child scopes and minimal splices" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let ext_target : @delta.RxList[String] = owner.with_scope(fn() {
    @delta.rx_list(rt, ["stale"])
  })

  let splice_log : Array[(Int32, Int32, Array[String])] = []
  let sub = owner.with_scope(fn() {
    ext_target.on_change(fn(patches) {
      for i = 0; i < patches.length(); i = i + 1 {
        match patches[i] {
          Splice(start~, delete_count~, inserted~, ..) =>
            splice_log.push((start, delete_count, inserted))
          _ => ()
        }
      }
    })
  })

  let roots = [
    tknode("a", "A", expanded=false, children=[
      tknode("a1", "A1", expanded=true, children=[tknode("a1x", "A1X")]),
      tknode("a2", "A2"),
    ]),
    tknode("b", "B"),
  ]
  let proj = match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots~,
      target=ext_target,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new failed")
  }
  assert_eq(ext_target.peek_array(), ["a", "b"])
  let diag_after_init = rt.diagnostics()

  // Expand "a" -> single local splice inserting ["a1", "a1x", "a2"] at index 1.
  assert_eq(proj.expand("a"), Ok(true))
  assert_eq(proj.expand("a"), Ok(false))
  assert_eq(ext_target.peek_array(), ["a", "a1", "a1x", "a2", "b"])
  assert_eq(splice_log.length(), 1)
  assert_eq(splice_log[0], (1, 0, ["a1", "a1x", "a2"]))
  assert_eq(proj.visible_index_of("b"), Some(4))

  // Toggle "a1" -> collapses ["a1x"] at index 2.
  assert_eq(proj.toggle("a1"), Ok(false))
  assert_eq(ext_target.peek_array(), ["a", "a1", "a2", "b"])
  assert_eq(splice_log.length(), 2)
  assert_eq(splice_log[1], (2, 1, []))

  // Insert visible subtree under "a" at index 1.
  assert_eq(
    proj.insert_subtree(
      parent="a",
      index=1,
      tknode("a_mid", "AMid", expanded=true, children=[tknode("am1", "AM1")]),
    ),
    Ok(()),
  )
  assert_eq(ext_target.peek_array(), ["a", "a1", "a_mid", "am1", "a2", "b"])
  assert_eq(splice_log.length(), 3)
  assert_eq(splice_log[2], (2, 0, ["a_mid", "am1"]))

  // Insert hidden subtree under collapsed "a1" -> zero target splice!
  assert_eq(
    proj.insert_subtree(parent="a1", tknode("a1y", "A1Y")),
    Ok(()),
  )
  assert_eq(splice_log.length(), 3)
  assert_eq(proj.child_count("a1"), 2)
  assert_false(proj.is_visible("a1y"))

  // Insert with accessor as root at index 0 on `proj`.
  assert_eq(
    proj.insert_subtree_with_accessor(
      index=0,
      "Z0",
      key_of=fn(s) { s },
      children_of=fn(_) { [] },
    ),
    Ok(()),
  )
  assert_eq(proj.visible_key_at(0), Some("Z0"))
  assert_eq(splice_log.length(), 4)
  assert_eq(splice_log[3], (0, 0, ["Z0"]))

  // update_data -> zero target splice, payload updated in place.
  assert_eq(proj.update_data("a1y", "A1Y-updated"), Ok(()))
  assert_eq(proj.data("a1y"), Some("A1Y-updated"))
  assert_eq(splice_log.length(), 4)

  // remove_subtree on hidden node -> zero target splice.
  assert_eq(proj.remove_subtree("a1y"), Ok(1))
  assert_eq(splice_log.length(), 4)
  assert_false(proj.contains_key("a1y"))

  // remove_subtree on visible branch -> single splice removing branch + visible descendants.
  assert_eq(proj.remove_subtree("a_mid"), Ok(2))
  assert_eq(splice_log.length(), 5)
  assert_eq(ext_target.peek_array(), ["Z0", "a", "a1", "a2", "b"])

  // Zero child OwnerScopes created across all operations!
  assert_eq(rt.diagnostics().active_scopes, diag_after_init.active_scopes)
  assert_eq(rt.diagnostics().created_scopes, diag_after_init.created_scopes)
  assert_eq(proj.diagnostics().active_scopes, 1)

  // Multi-level insert_subtree_with_accessor & negative guards.
  let acc_proj_dom : @reconcile.TreeKeyProjection[TkDomainNode, String] = match
    @reconcile.TreeKeyProjection::try_new_with_accessor(
      rt,
      owner~,
      roots=[{ id: "r0", label: "R0", open: true, kids: [] }],
      key_of=fn(n) { n.id },
      children_of=fn(n) { n.kids },
      is_expanded=fn(n) { n.open },
    ) {
    Ok(p) => p
    Err(_) => fail("acc_proj_dom try_new failed")
  }
  assert_eq(
    acc_proj_dom.insert_subtree_with_accessor(
      parent="r0",
      index=0,
      {
        id: "z0",
        label: "Z0",
        open: true,
        kids: [{ id: "z0a", label: "Z0A", open: false, kids: [] }],
      },
      key_of=fn(n) { n.id },
      children_of=fn(n) { n.kids },
      is_expanded=fn(n) { n.open },
    ),
    Ok(()),
  )
  assert_eq(acc_proj_dom.visible_keys(), ["r0", "z0", "z0a"])
  assert_eq(acc_proj_dom.depth("z0a"), Some(2))
  assert_eq(acc_proj_dom.parent_key("z0a"), Some("z0"))
  assert_true(
    acc_proj_dom.insert_subtree_with_accessor(
      parent="missing",
      { id: "x", label: "X", open: false, kids: [] },
      key_of=fn(n) { n.id },
      children_of=fn(n) { n.kids },
    )
    is Err(NodeNotFound("missing")),
  )
  assert_true(
    acc_proj_dom.insert_subtree_with_accessor(
      parent="r0",
      index=99,
      { id: "x", label: "X", open: false, kids: [] },
      key_of=fn(n) { n.id },
      children_of=fn(n) { n.kids },
    )
    is Err(InvalidIndex(99)),
  )
  assert_true(
    acc_proj_dom.insert_subtree_with_accessor(
      parent="r0",
      { id: "z0a", label: "dup", open: false, kids: [] },
      key_of=fn(n) { n.id },
      children_of=fn(n) { n.kids },
    )
    is Err(DuplicateKey("z0a")),
  )
  acc_proj_dom.dispose()
  assert_true(acc_proj_dom.diagnostics().is_clean())

  // Disposing proj clears external target without disposing it.
  proj.dispose()
  assert_true(ext_target.is_alive())
  assert_eq(ext_target.peek_length(), 0)
  sub.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-03.1 [C-03, D-07, N-02]: expand_all, collapse_all, replace_roots with shared external expanded_keys and QueueScheduler" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let queue = @delta.QueueScheduler::new()
  let ext_set = owner.with_scope(fn() {
    @delta.rx_set(rt, ["ext_keep_1", "r1", "ext_keep_2"])
  })

  let roots = [
    tknode("r1", "R1", expanded=false, children=[
      tknode("c1", "C1", expanded=false, children=[tknode("g1", "G1")]),
    ]),
    tknode("r2", "R2", expanded=true, children=[tknode("c2", "C2")]),
  ]
  // With external expanded_keys, ext_set is authoritative on init: r1 is expanded, r2 is collapsed.
  let proj = match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots~,
      expanded_keys=ext_set,
      scheduler=queue,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new with external expanded_keys failed")
  }
  assert_true(proj.expanded_keys() is Some(_))
  assert_eq(proj.visible_keys(), ["r1", "c1", "r2"])
  let diag_after_init = rt.diagnostics()

  // expand_all preserves unrelated external keys and adds all tree keys.
  assert_eq(proj.expand_all(), Ok(()))
  queue.flush()
  assert_eq(proj.visible_keys(), ["r1", "c1", "g1", "r2", "c2"])
  assert_true(ext_set.peek_has("ext_keep_1"))
  assert_true(ext_set.peek_has("ext_keep_2"))
  assert_true(ext_set.peek_has("r1"))
  assert_true(ext_set.peek_has("c1"))
  assert_true(ext_set.peek_has("g1"))
  assert_true(ext_set.peek_has("r2"))
  assert_true(ext_set.peek_has("c2"))
  assert_eq(proj.visible_index_of("c2"), Some(4))

  // collapse_all removes only tree keys, preserving unrelated external keys.
  assert_eq(proj.collapse_all(), Ok(()))
  queue.flush()
  assert_eq(proj.visible_keys(), ["r1", "r2"])
  assert_true(ext_set.peek_has("ext_keep_1"))
  assert_true(ext_set.peek_has("ext_keep_2"))
  assert_false(ext_set.peek_has("r1"))
  assert_false(ext_set.peek_has("c1"))
  assert_false(ext_set.peek_has("r2"))
  assert_eq(ext_set.peek_size(), 2)

  // replace_roots uses new roots' input.expanded, removes old tree keys, preserves unrelated external keys.
  assert_eq(proj.expand("r1"), Ok(true))
  queue.flush()
  let next_roots = [
    tknode("r2", "R2-new", expanded=true, children=[tknode("n2", "N2")]),
    tknode("r3", "R3-new", expanded=false, children=[tknode("n3", "N3")]),
  ]
  assert_eq(proj.replace_roots(next_roots), Ok(()))
  queue.flush()
  assert_eq(proj.visible_keys(), ["r2", "n2", "r3"])
  assert_eq(proj.data("r2"), Some("R2-new"))
  assert_false(proj.contains_key("r1"))
  assert_true(ext_set.peek_has("ext_keep_1"))
  assert_true(ext_set.peek_has("ext_keep_2"))
  assert_true(ext_set.peek_has("r2"))
  assert_false(ext_set.peek_has("r1"))
  assert_false(ext_set.peek_has("r3"))
  assert_eq(ext_set.peek_size(), 3)

  // Mixed batch B-01 counterexample under QueueScheduler:
  // proj.expand("r3") -> ext.delete("r3") -> proj.collapse("r3") -> ext.add("r3") -> flush
  assert_eq(proj.expand("r3"), Ok(true))
  ext_set.delete("r3")
  assert_eq(proj.collapse("r3"), Ok(true))
  ext_set.add("r3")
  queue.flush()
  assert_true(proj.is_expanded("r3"))
  assert_eq(proj.visible_keys(), ["r2", "n2", "r3", "n3"])

  // Test clear path when no unrelated external keys exist.
  ext_set.delete("ext_keep_1")
  ext_set.delete("ext_keep_2")
  queue.flush()
  assert_eq(proj.collapse_all(), Ok(()))
  queue.flush()
  assert_eq(ext_set.peek_size(), 0)
  assert_eq(proj.visible_keys(), ["r2", "r3"])

  // Replace with empty roots.
  assert_eq(proj.replace_roots([]), Ok(()))
  queue.flush()
  assert_eq(proj.node_count(), 0)
  assert_eq(proj.visible_count(), 0)
  assert_eq(proj.target().peek_length(), 0)

  assert_eq(rt.diagnostics().active_scopes, diag_after_init.active_scopes)
  assert_eq(rt.diagnostics().created_scopes, diag_after_init.created_scopes)

  // Dispose while self-emitted patches are pending in queue, then flush.
  assert_eq(
    proj.replace_roots([
      tknode("k1", "K1", expanded=true, children=[tknode("k2", "K2")]),
    ]),
    Ok(()),
  )
  proj.dispose()
  queue.flush()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-03.1 [C-03]: Negative guards — duplicates, missing node, invalid index, DISPOSING, readonly/disposed target & expanded_keys" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let errors : Array[@reconcile.ReconcileError[String]] = []

  // 1. Duplicate key inside collapsed subtree rejected atomically with 0 leaked scopes.
  let scopes_before = rt.diagnostics().active_scopes
  match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[
        tknode("r1", "R1", children=[tknode("dup", "D1")]),
        tknode("r2", "R2", children=[tknode("dup", "D2")]),
      ],
    ) {
    Err(DuplicateKey("dup")) => ()
    _ => fail("expected Err(DuplicateKey(\"dup\"))")
  }
  assert_eq(rt.diagnostics().active_scopes, scopes_before)

  // 2. Disposed / readonly external target rejected in try_new.
  let disposed_target : @delta.RxList[String] = @delta.rx_list_empty(rt)
  disposed_target.dispose()
  match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[tknode("r1", "R1")],
      target=disposed_target,
    ) {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) for disposed target")
  }

  let ro_list_src : @delta.RxList[String] = owner.with_scope(fn() {
    @delta.rx_list_empty(rt)
  })
  let ro_target = owner.with_scope(fn() {
    @delta.filter(ro_list_src, fn(_) { true })
  })
  match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[tknode("r1", "R1")],
      target=ro_target,
    ) {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) for readonly target")
  }

  // 3. Disposed external expanded_keys rejected in try_new; readonly accepted for reactive sync.
  let disposed_set : @delta.RxSet[String] = @delta.rx_set_empty(rt)
  disposed_set.dispose()
  match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[tknode("r1", "R1")],
      expanded_keys=disposed_set,
    ) {
    Err(InvalidPatch(_)) => ()
    _ => fail("expected Err(InvalidPatch) for disposed expanded_keys")
  }

  let ro_set_a = owner.with_scope(fn() { @delta.rx_set_empty(rt) })
  let ro_set_b = owner.with_scope(fn() { @delta.rx_set_empty(rt) })
  let ro_set = owner.with_scope(fn() { ro_set_a.union(ro_set_b) })
  assert_true(ro_set.is_readonly())
  let ro_proj = match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[tknode("p", "P", children=[tknode("p1", "P1")])],
      expanded_keys=ro_set,
      on_error=fn(e) { errors.push(e) },
    ) {
    Ok(p) => p
    Err(_) => fail("try_new with readonly expanded_keys should succeed")
  }
  assert_true(ro_proj.set_expanded("p", true) is Err(InvalidPatch(_)))
  assert_true(ro_proj.expand_all() is Err(InvalidPatch(_)))
  assert_true(ro_proj.collapse_all() is Err(InvalidPatch(_)))
  assert_true(ro_proj.replace_roots([tknode("q", "Q")]) is Err(InvalidPatch(_)))
  assert_eq(ro_proj.visible_keys(), ["p"])
  assert_eq(errors.length(), 4)
  assert_true(ro_proj.last_error() is Some(InvalidPatch(_)))
  ro_proj.clear_error()
  assert_true(ro_proj.last_error() is None)
  // Reactive update through upstream still works!
  ro_set_a.add("p")
  assert_eq(ro_proj.visible_keys(), ["p", "p1"])

  // 4. External target disposed after construction -> rejected across all mutations.
  let dyn_target_scope = rt.create_scope()
  let dyn_target : @delta.RxList[String] = dyn_target_scope.with_scope(fn() {
    @delta.rx_list_empty(rt)
  })
  let dyn_set_scope = rt.create_scope()
  let dyn_set : @delta.RxSet[String] = dyn_set_scope.with_scope(fn() {
    @delta.rx_set_empty(rt)
  })
  let p2 = match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[tknode("a", "A", children=[tknode("a1", "A1")])],
      target=dyn_target,
      expanded_keys=dyn_set,
    ) {
    Ok(p) => p
    Err(_) => fail("p2 try_new failed")
  }
  // Missing node, invalid index, duplicate insert & replace_roots checks first.
  assert_true(p2.expand("nope") is Err(NodeNotFound("nope")))
  assert_true(p2.toggle("nope") is Err(NodeNotFound("nope")))
  assert_true(p2.remove_subtree("nope") is Err(NodeNotFound("nope")))
  assert_true(p2.update_data("nope", "X") is Err(NodeNotFound("nope")))
  assert_true(
    p2.insert_subtree(parent="nope", tknode("x", "X")) is Err(NodeNotFound("nope")),
  )
  assert_true(
    p2.insert_subtree(index=-1, tknode("x", "X")) is Err(InvalidIndex(-1)),
  )
  assert_true(
    p2.insert_subtree(index=2, tknode("x", "X")) is Err(InvalidIndex(2)),
  )
  assert_true(
    p2.insert_subtree(tknode("a1", "dup")) is Err(DuplicateKey("a1")),
  )
  assert_true(
    p2.replace_roots([tknode("d", "1"), tknode("d", "2")])
    is Err(DuplicateKey("d")),
  )

  // Dispose external target -> mutations requiring target write rejected cleanly.
  dyn_target_scope.dispose()
  assert_true(p2.expand("a") is Err(InvalidPatch(_)))
  assert_false(p2.is_expanded("a"))
  assert_true(p2.expand_all() is Err(InvalidPatch(_)))
  assert_true(p2.collapse_all() is Err(InvalidPatch(_)))
  assert_true(p2.replace_roots([tknode("z", "Z")]) is Err(InvalidPatch(_)))
  assert_true(p2.insert_subtree(tknode("b", "B")) is Err(InvalidPatch(_)))
  assert_true(p2.remove_subtree("a") is Err(InvalidPatch(_)))
  assert_true(
    p2.apply_expanded_patches([@delta.SetPatch::Add("a")])
    is Err(InvalidPatch(_)),
  )
  assert_false(p2.is_expanded("a"))

  // Dispose external expanded_keys -> set_expanded/expand_all/collapse_all/replace_roots/insert_subtree reject.
  let p3 = match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner~,
      roots=[tknode("a", "A", children=[tknode("a1", "A1")])],
      expanded_keys=dyn_set,
    ) {
    Ok(p) => p
    Err(_) => fail("p3 try_new failed")
  }
  dyn_set_scope.dispose()
  assert_true(p3.set_expanded("a", true) is Err(InvalidPatch(_)))
  assert_true(p3.expand_all() is Err(InvalidPatch(_)))
  assert_true(p3.collapse_all() is Err(InvalidPatch(_)))
  assert_true(p3.replace_roots([tknode("z", "Z")]) is Err(InvalidPatch(_)))
  assert_true(p3.insert_subtree(tknode("b", "B")) is Err(InvalidPatch(_)))

  // 5. Disposed & cross-sibling DISPOSING parent scope rejection.
  let dead_owner = rt.create_scope()
  dead_owner.dispose()
  assert_true(
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner=dead_owner,
      roots=[tknode("a", "A")],
    )
    is Err(ParentScopeDisposed),
  )

  let parent_disp = rt.create_scope()
  let mut disposing_init_rejected = false
  let mut disposing_mut_rejected = false
  let live_child = match
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner=parent_disp,
      roots=[tknode("k", "K", children=[tknode("k1", "K1")])],
    ) {
    Ok(p) => p
    Err(_) => fail("live_child init failed")
  }
  parent_disp.on_cleanup(fn() {
    match
      @reconcile.TreeKeyProjection::try_new(
        rt,
        owner=parent_disp,
        roots=[tknode("x", "X")],
      ) {
      Err(ParentScopeDisposed) => disposing_init_rejected = true
      _ => ()
    }
    match live_child.expand("k") {
      Err(ParentScopeDisposed) => disposing_mut_rejected = true
      _ => ()
    }
  })
  parent_disp.dispose()
  assert_true(disposing_init_rejected)
  assert_true(disposing_mut_rejected)
  assert_false(live_child.is_alive())
  assert_true(live_child.diagnostics().is_clean())

  // Post-dispose mutations return ParentScopeDisposed.
  assert_true(live_child.expand_all() is Err(ParentScopeDisposed))
  assert_true(live_child.collapse_all() is Err(ParentScopeDisposed))
  assert_true(live_child.replace_roots([]) is Err(ParentScopeDisposed))
  assert_true(live_child.update_data("k", "K2") is Err(ParentScopeDisposed))

  // Hostile external target listener disposing owner during try_new -> Err(ParentScopeDisposed), 0 leaks.
  let hostile_owner = rt.create_scope()
  let hostile_target_scope = rt.create_scope()
  let hostile_target : @delta.RxList[String] = hostile_target_scope.with_scope(fn() {
    @delta.rx_list_empty(rt)
  })
  let hostile_sub = hostile_target_scope.with_scope(fn() {
    hostile_target.on_change(fn(_) { hostile_owner.dispose() })
  })
  assert_true(
    @reconcile.TreeKeyProjection::try_new(
      rt,
      owner=hostile_owner,
      roots=[tknode("h1", "H1")],
      target=hostile_target,
    )
    is Err(ParentScopeDisposed),
  )
  assert_eq(hostile_target.peek_length(), 0)
  hostile_sub.dispose()
  hostile_target_scope.dispose()

  p3.dispose()
  p2.dispose()
  ro_proj.dispose()
  owner.dispose()
  assert_true(p3.diagnostics().is_clean())
  assert_true(p2.diagnostics().is_clean())
  assert_true(ro_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-03.1 [C-03]: Adversarial 250-step randomized state machine against DFS reference model (unbound & QueueScheduler bound)" {
  for mode = 0; mode < 2; mode = mode + 1 {
    let rt = @delta.Runtime::new()
    let owner = rt.create_scope()
    let queue = @delta.QueueScheduler::new()
    let ext_set_opt : @delta.RxSet[String]? = if mode == 1 {
      Some(owner.with_scope(fn() { @delta.rx_set(rt, ["unrelated_ext"]) }))
    } else {
      None
    }
    let init_roots = [
      tknode("n0", "D0", expanded=true, children=[
        tknode("n1", "D1", expanded=false, children=[tknode("n2", "D2")]),
      ]),
      tknode("n3", "D3"),
    ]
    let proj = match ext_set_opt {
      Some(s) =>
        match
          @reconcile.TreeKeyProjection::try_new(
            rt,
            owner~,
            roots=init_roots,
            expanded_keys=s,
            scheduler=queue,
          ) {
          Ok(p) => p
          Err(_) => fail("bound try_new failed")
        }
      None =>
        match
          @reconcile.TreeKeyProjection::try_new(rt, owner~, roots=init_roots) {
          Ok(p) => p
          Err(_) => fail("unbound try_new failed")
        }
    }
    let ref_tree = TkRefTree::new()
    ref_tree.load_inputs(init_roots, ext_set_opt)
    verify_tk_against_ref(proj, ref_tree)

    let diag_start = rt.diagnostics()
    let mut seed : Int32 = 1337 + mode * 97
    let mut next_id : Int32 = 10
    let rand_next = fn() -> Int32 {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff
      seed
    }

    for step = 0; step < 125; step = step + 1 {
      let keys : Array[String] = []
      ref_tree.nodes.each(fn(k, _) { keys.push(k) })
      let op = rand_next() % 10
      if op == 0 && !keys.is_empty() {
        let k = keys[rand_next() % keys.length()]
        let want = (rand_next() & 1) == 1
        assert_true(proj.set_expanded(k, want) is Ok(_))
        ref_tree.nodes.get(k).unwrap().expanded = want
      } else if op == 1 && !keys.is_empty() {
        let k = keys[rand_next() % keys.length()]
        let rec = ref_tree.nodes.get(k).unwrap()
        let expected_next = !rec.expanded
        assert_eq(proj.toggle(k), Ok(expected_next))
        rec.expanded = expected_next
      } else if op == 2 {
        // Insert a 1- or 2-node subtree
        let k1 = "k_" + next_id.to_string()
        next_id += 1
        let k2 = "k_" + next_id.to_string()
        next_id += 1
        let use_child = (rand_next() & 1) == 1
        let exp1 = (rand_next() & 1) == 1
        let sub_inp = if use_child {
          tknode(k1, "V_" + k1, expanded=exp1, children=[tknode(k2, "V_" + k2)])
        } else {
          tknode(k1, "V_" + k1, expanded=exp1)
        }
        let parent_opt : String? = if !keys.is_empty() && (rand_next() % 3) != 0 {
          Some(keys[rand_next() % keys.length()])
        } else {
          None
        }
        let sib_len : Int32 = match parent_opt {
          None => ref_tree.roots.length()
          Some(pk) => ref_tree.nodes.get(pk).unwrap().children.length()
        }
        let ins_idx = rand_next() % (sib_len + 1)
        assert_eq(
          proj.insert_subtree(parent?=parent_opt, index=ins_idx, sub_inp),
          Ok(()),
        )
        ref_tree.insert_at(parent_opt, ins_idx, sub_inp, ext_set_opt)
      } else if op == 3 && keys.length() > 1 {
        let k = keys[rand_next() % keys.length()]
        let exp_removed = ref_tree.remove_subtree(k)
        assert_eq(proj.remove_subtree(k), Ok(exp_removed))
      } else if op == 4 && !keys.is_empty() {
        let k = keys[rand_next() % keys.length()]
        let next_data = "U_" + step.to_string()
        assert_eq(proj.update_data(k, next_data), Ok(()))
        ref_tree.nodes.get(k).unwrap().data = next_data
      } else if op == 5 {
        assert_eq(proj.expand_all(), Ok(()))
        ref_tree.nodes.each(fn(_, rec) { rec.expanded = true })
      } else if op == 6 {
        assert_eq(proj.collapse_all(), Ok(()))
        ref_tree.nodes.each(fn(_, rec) { rec.expanded = false })
      } else if op == 7 {
        let a = "rr_" + next_id.to_string()
        next_id += 1
        let b = "rr_" + next_id.to_string()
        next_id += 1
        let c = "rr_" + next_id.to_string()
        next_id += 1
        let next_roots = [
          tknode(a, "RA", expanded=(rand_next() & 1) == 1, children=[
            tknode(b, "RB", expanded=(rand_next() & 1) == 1),
          ]),
          tknode(c, "RC"),
        ]
        assert_eq(proj.replace_roots(next_roots), Ok(()))
        ref_tree.load_inputs(next_roots, None)
      } else if op == 8 && !keys.is_empty() {
        match ext_set_opt {
          Some(ext_set) => {
            // External RxSet mutation mixed with pending self-emitted patches
            let k = keys[rand_next() % keys.length()]
            let want = (rand_next() & 1) == 1
            if want {
              ext_set.add(k)
            } else {
              ext_set.delete(k)
            }
            queue.flush()
            ref_tree.nodes.each(fn(nk, rec) {
              rec.expanded = ext_set.peek_has(nk)
            })
          }
          None => {
            let k = keys[rand_next() % keys.length()]
            let want = (rand_next() & 1) == 1
            let patch : @delta.SetPatch[String] = if want {
              Add(k)
            } else {
              Delete(k)
            }
            assert_eq(proj.apply_expanded_patches([patch]), Ok(()))
            ref_tree.nodes.get(k).unwrap().expanded = want
          }
        }
      } else {
        match ext_set_opt {
          Some(ext_set) => {
            queue.flush()
            assert_true(ext_set.peek_has("unrelated_ext"))
          }
          None => ()
        }
      }

      match ext_set_opt {
        Some(ext_set) => {
          queue.flush()
          assert_true(ext_set.peek_has("unrelated_ext"))
        }
        None => ()
      }
      verify_tk_against_ref(proj, ref_tree)
      assert_eq(rt.diagnostics().active_scopes, diag_start.active_scopes)
      assert_eq(rt.diagnostics().created_scopes, diag_start.created_scopes)
    }

    proj.dispose()
    owner.dispose()
    assert_true(proj.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-03.1 [C-03, R-04]: 100,000-node tree (10,000-deep chain + 90,000 wide branches) expand_all/collapse_all zero child scopes" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // Build 10,000-deep chain iteratively (zero recursion!).
  let chain_len : Int32 = 10000
  let mut chain_node = @reconcile.TreeNodeInput::new(
    key=chain_len - 1,
    data=chain_len - 1,
    expanded=false,
    children=[],
  )
  let mut d = chain_len - 2
  while d >= 0 {
    chain_node = @reconcile.TreeNodeInput::new(
      key=d,
      data=d,
      expanded=false,
      children=[chain_node],
    )
    d -= 1
  }

  // Build 90 wide roots, each with 100 branches × 10 nodes = 90,000 nodes
  // (1 root + 99 * 10 + 9? Let's make exact 90,000: 90 roots, each root + 999 descendants = 1000 nodes each).
  // Structure per wide root: 1 root + 99 groups (each group + 9 leaves = 10 -> 990) + 9 direct leaves = 1000 nodes!
  // Total = 10,000 + 90 * 1,000 = 100,000 nodes!
  let roots : Array[@reconcile.TreeNodeInput[Int32, Int32]] = Array(capacity=91)
  roots.push(chain_node)
  let mut next_key : Int32 = chain_len
  for r = 0; r < 90; r = r + 1 {
    let root_k = next_key
    next_key += 1
    let root_children : Array[@reconcile.TreeNodeInput[Int32, Int32]] = Array(
      capacity=108,
    )
    for g = 0; g < 99; g = g + 1 {
      let group_k = next_key
      next_key += 1
      let leaves : Array[@reconcile.TreeNodeInput[Int32, Int32]] = Array(
        capacity=9,
      )
      for l = 0; l < 9; l = l + 1 {
        let lk = next_key
        next_key += 1
        leaves.push(
          @reconcile.TreeNodeInput::new(
            key=lk,
            data=lk,
            expanded=false,
            children=[],
          ),
        )
      }
      root_children.push(
        @reconcile.TreeNodeInput::new(
          key=group_k,
          data=group_k,
          expanded=false,
          children=leaves,
        ),
      )
    }
    for l = 0; l < 9; l = l + 1 {
      let lk = next_key
      next_key += 1
      root_children.push(
        @reconcile.TreeNodeInput::new(
          key=lk,
          data=lk,
          expanded=false,
          children=[],
        ),
      )
    }
    roots.push(
      @reconcile.TreeNodeInput::new(
        key=root_k,
        data=root_k,
        expanded=false,
        children=root_children,
      ),
    )
  }
  assert_eq(next_key, 100000)

  let proj = match @reconcile.TreeKeyProjection::try_new(rt, owner~, roots~) {
    Ok(p) => p
    Err(_) => fail("100k TreeKeyProjection::try_new failed")
  }
  assert_eq(proj.node_count(), 100000)
  assert_eq(proj.visible_count(), 91)
  assert_eq(proj.target().peek_length(), 91)
  assert_eq(proj.diagnostics().active_scopes, 1)
  assert_eq(proj.diagnostics().active_entries, 100000)
  let diag_before = rt.diagnostics()

  // Expand all 100,000 nodes -> ZERO new OwnerScopes!
  assert_eq(proj.expand_all(), Ok(()))
  let diag_after_expand = rt.diagnostics()
  assert_eq(diag_after_expand.active_scopes, diag_before.active_scopes)
  assert_eq(diag_after_expand.created_scopes, diag_before.created_scopes)
  assert_eq(proj.diagnostics().active_scopes, 1)
  assert_eq(proj.visible_count(), 100000)
  assert_eq(proj.target().peek_length(), 100000)

  // Verify O(1) queries at chain root, deep chain tail (depth 9999), and wide tail (index 99999).
  assert_eq(proj.depth(0), Some(0))
  assert_eq(proj.visible_index_of(0), Some(0))
  assert_eq(proj.depth(9999), Some(9999))
  assert_eq(proj.parent_key(9999), Some(9998))
  assert_false(proj.has_children(9999))
  assert_true(proj.is_expanded(9999))
  assert_eq(proj.visible_index_of(9999), Some(9999))
  assert_eq(proj.visible_key_at(9999), Some(9999))
  assert_eq(proj.data(9999), Some(9999))
  assert_eq(proj.visible_index_of(99999), Some(99999))
  assert_eq(proj.visible_key_at(99999), Some(99999))
  assert_eq(proj.depth(99999), Some(1))
  match proj.node_snapshot(9999) {
    Some(snap) => {
      assert_eq(snap.depth, 9999)
      assert_eq(snap.visible, true)
      assert_eq(snap.scope_id, None)
    }
    None => fail("missing snapshot for deep chain tail")
  }

  // Collapse all 100,000 nodes back to 91 roots -> ZERO new OwnerScopes!
  assert_eq(proj.collapse_all(), Ok(()))
  let diag_after_collapse = rt.diagnostics()
  assert_eq(diag_after_collapse.active_scopes, diag_before.active_scopes)
  assert_eq(diag_after_collapse.created_scopes, diag_before.created_scopes)
  assert_eq(proj.diagnostics().active_scopes, 1)
  assert_eq(proj.visible_count(), 91)
  assert_eq(proj.target().peek_length(), 91)
  assert_false(proj.is_visible(9999))
  assert_eq(proj.visible_index_of(9999), None)
  assert_eq(proj.visible_index_of(10000), Some(1))

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
