///|
priv struct FlatChainNode {
  key : String
  label : String
  expanded : Bool
  child_idx : Int32
}

///|
priv struct NaiveTreeNode {
  mut data : String
  parent : String?
  children : Array[String]
  mut expanded : Bool
  depth : Int32
}

///|
priv struct NaiveFlatRow {
  key : String
  parent : String?
  depth : Int32
  data : String
  expanded : Bool
  has_children : Bool
}

///|
priv struct NaiveTreeRefModel {
  nodes : Map[String, NaiveTreeNode]
  root_keys : Array[String]
}

///|
fn NaiveTreeRefModel::new() -> NaiveTreeRefModel {
  { nodes: Map([]), root_keys: [], }
}

///|
fn NaiveTreeRefModel::node_count(self : NaiveTreeRefModel) -> Int32 {
  self.nodes.length()
}

///|
fn NaiveTreeRefModel::all_keys(self : NaiveTreeRefModel) -> Array[String] {
  let out : Array[String] = []
  let stack : Array[String] = []
  let mut i = self.root_keys.length() - 1
  while i >= 0 {
    stack.push(self.root_keys[i])
    i -= 1
  }
  while !stack.is_empty() {
    let k = stack.pop().unwrap()
    out.push(k)
    match self.nodes.get(k) {
      Some(rec) => {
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
/// Recomputes the full flattened visible rows strictly from scratch via an
/// independent explicit-stack DFS traversal (no incremental caches shared with
/// `TreeProjection`).
fn NaiveTreeRefModel::flatten_visible(
  self : NaiveTreeRefModel,
) -> Array[NaiveFlatRow] {
  let out : Array[NaiveFlatRow] = []
  let stack : Array[String] = []
  let mut i = self.root_keys.length() - 1
  while i >= 0 {
    stack.push(self.root_keys[i])
    i -= 1
  }
  while !stack.is_empty() {
    let k = stack.pop().unwrap()
    let rec = self.nodes.get(k).unwrap()
    out.push({
      key: k,
      parent: rec.parent,
      depth: rec.depth,
      data: rec.data,
      expanded: rec.expanded,
      has_children: !rec.children.is_empty(),
    })
    if rec.expanded {
      let mut c = rec.children.length() - 1
      while c >= 0 {
        stack.push(rec.children[c])
        c -= 1
      }
    }
  }
  out
}

///|
fn naive_insert_at(arr : Array[String], index : Int32, val : String) -> Unit {
  let n = arr.length()
  arr.push(val)
  let mut i = n
  while i > index {
    arr[i] = arr[i - 1]
    i -= 1
  }
  arr[index] = val
}

///|
fn naive_remove_key(arr : Array[String], key : String) -> Unit {
  let mut idx : Int32 = -1
  for i = 0; i < arr.length(); i = i + 1 {
    if arr[i] == key {
      idx = i
      break
    }
  }
  if idx >= 0 {
    for i = idx; i + 1 < arr.length(); i = i + 1 {
      arr[i] = arr[i + 1]
    }
    ignore(arr.pop())
  }
}

///|
fn NaiveTreeRefModel::insert_input(
  self : NaiveTreeRefModel,
  parent : String?,
  index : Int32,
  input : @reconcile.TreeNodeInput[String, String],
  ext_set : @delta.RxSet[String]?,
) -> Unit {
  let base_depth : Int32 = match parent {
    None => 0
    Some(pk) => self.nodes.get(pk).unwrap().depth + 1
  }
  match parent {
    None => naive_insert_at(self.root_keys, index, input.key)
    Some(pk) => {
      let prec = self.nodes.get(pk).unwrap()
      naive_insert_at(prec.children, index, input.key)
    }
  }
  let stack : Array[(@reconcile.TreeNodeInput[String, String], String?, Int32)] = [
    (input, parent, base_depth),
  ]
  while !stack.is_empty() {
    let (cur, p, d) = stack.pop().unwrap()
    let exp = match ext_set {
      Some(s) => s.peek_has(cur.key)
      None => cur.expanded
    }
    let kids : Array[String] = Array(capacity=cur.children.length())
    for i = 0; i < cur.children.length(); i = i + 1 {
      kids.push(cur.children[i].key)
    }
    self.nodes.set(cur.key, {
      data: cur.data,
      parent: p,
      children: kids,
      expanded: exp,
      depth: d,
    })
    let mut c = cur.children.length() - 1
    while c >= 0 {
      stack.push((cur.children[c], Some(cur.key), d + 1))
      c -= 1
    }
  }
}

///|
fn NaiveTreeRefModel::remove_subtree(
  self : NaiveTreeRefModel,
  key : String,
) -> Int32 {
  let rec = self.nodes.get(key).unwrap()
  match rec.parent {
    None => naive_remove_key(self.root_keys, key)
    Some(pk) => naive_remove_key(self.nodes.get(pk).unwrap().children, key)
  }
  let stack : Array[String] = [key]
  let mut removed : Int32 = 0
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    match self.nodes.get(cur) {
      Some(r) => {
        let mut c = r.children.length() - 1
        while c >= 0 {
          stack.push(r.children[c])
          c -= 1
        }
        self.nodes.remove(cur)
        removed += 1
      }
      None => ()
    }
  }
  removed
}

///|
fn NaiveTreeRefModel::set_expanded(
  self : NaiveTreeRefModel,
  key : String,
  expanded : Bool,
) -> Bool {
  let rec = self.nodes.get(key).unwrap()
  let changed = rec.expanded != expanded
  rec.expanded = expanded
  changed
}

///|
fn NaiveTreeRefModel::sync_from_set(
  self : NaiveTreeRefModel,
  ext_set : @delta.RxSet[String],
) -> Unit {
  self.nodes.each(fn(k, rec) { rec.expanded = ext_set.peek_has(k) })
}

///|
fn assert_tree_matches_model(
  proj : @reconcile.TreeProjection[String, String],
  model : NaiveTreeRefModel,
  rt : @delta.Runtime,
  base_scopes : Int32,
  base_atoms : Int32,
) -> Unit raise {
  let expected_rows = model.flatten_visible()
  let expected_keys : Array[String] = Array(capacity=expected_rows.length())
  let vis_set : Map[String, Unit] = Map([], capacity=expected_rows.length())
  for i = 0; i < expected_rows.length(); i = i + 1 {
    expected_keys.push(expected_rows[i].key)
    vis_set.set(expected_rows[i].key, ())
  }

  assert_eq(proj.node_count(), model.node_count())
  assert_eq(proj.visible_count(), expected_rows.length())
  assert_eq(proj.visible_keys(), expected_keys)
  assert_eq(target_keys(proj.target()), expected_keys)

  let target_arr = proj.target().peek_array()
  assert_eq(target_arr.length(), expected_rows.length())
  for i = 0; i < expected_rows.length(); i = i + 1 {
    let exp = expected_rows[i]
    let got = target_arr[i]
    assert_eq(got.key, exp.key)
    assert_eq(got.parent, exp.parent)
    assert_eq(got.depth, exp.depth)
    assert_eq(got.data.peek(), exp.data)
    assert_eq(got.expanded.peek(), exp.expanded)
    assert_eq(got.has_children.peek(), exp.has_children)
    assert_eq(proj.visible_scope_id(exp.key), Some(got.scope_id))
  }

  model.nodes.each(fn(k, rec) {
    if proj.is_expanded(k) != rec.expanded {
      abort("is_expanded mismatch for " + k)
    }
    let exp_vis = vis_set.contains(k)
    if proj.is_visible(k) != exp_vis {
      abort("is_visible mismatch for " + k)
    }
    let snap = proj.node_snapshot(k).unwrap()
    if snap.data != rec.data ||
      snap.depth != rec.depth ||
      snap.parent != rec.parent ||
      snap.child_count != rec.children.length() ||
      snap.visible != exp_vis {
      abort("node_snapshot mismatch for " + k)
    }
  })

  // Exact retained diagnostics & Runtime scope/Atom accounting.
  let pd = proj.diagnostics()
  assert_eq(pd.active_entries, expected_rows.length())
  assert_eq(pd.active_scopes, 1 + expected_rows.length())
  let rd = rt.diagnostics()
  assert_eq(rd.active_scopes, base_scopes + 1 + expected_rows.length())
  assert_eq(rd.active_atoms, base_atoms + expected_rows.length() * 3)
}

///|
fn assert_only_single_splice_if_emitted(
  patches : Array[
    Array[@delta.ListPatch[@reconcile.FlattenedTreeNode[String, String]]],
  ],
  prev_len : Int32,
) -> Unit raise {
  assert_true(patches.length() <= prev_len + 1)
  if patches.length() == prev_len + 1 {
    let batch = patches[prev_len]
    assert_eq(batch.length(), 1)
    match batch[0] {
      Splice(..) => ()
      _ => fail("expected strictly ListPatch::Splice, got non-Splice patch")
    }
  }
}

///|
fn build_random_subtree_input(
  rng : LcgRng,
  next_id : Ref[Int32],
  max_depth : Int32,
) -> @reconcile.TreeNodeInput[String, String] {
  let id_num = next_id.val
  next_id.val += 1
  let root_key = "n" + id_num.to_string()
  let root_exp = rng.next_int(2) == 0
  if max_depth <= 0 {
    return tnode(root_key, "D-" + root_key, expanded=root_exp)
  }
  let child_count = rng.next_int(3)
  let children : Array[@reconcile.TreeNodeInput[String, String]] = []
  for _c = 0; _c < child_count; _c = _c + 1 {
    let cid = next_id.val
    next_id.val += 1
    let ckey = "n" + cid.to_string()
    let cexp = rng.next_int(2) == 0
    let grandkids : Array[@reconcile.TreeNodeInput[String, String]] = []
    if max_depth >= 2 && rng.next_int(2) == 0 {
      let gc_count = rng.next_int(2) + 1
      for _g = 0; _g < gc_count; _g = _g + 1 {
        let gid = next_id.val
        next_id.val += 1
        let gkey = "n" + gid.to_string()
        grandkids.push(tnode(gkey, "D-" + gkey, expanded=rng.next_int(2) == 0))
      }
    }
    children.push(tnode(ckey, "D-" + ckey, expanded=cexp, children=grandkids))
  }
  tnode(root_key, "D-" + root_key, expanded=root_exp, children~)
}

///|
fn build_random_accessor_subtree(
  rng : LcgRng,
  next_id : Ref[Int32],
) -> (
  @reconcile.TreeNodeInput[String, String],
  Map[String, Array[String]],
  Map[String, Bool],
) {
  let children_map : Map[String, Array[String]] = Map([])
  let exp_map : Map[String, Bool] = Map([])
  let rid = next_id.val
  next_id.val += 1
  let rkey = "a" + rid.to_string()
  let rexp = rng.next_int(2) == 0
  exp_map.set(rkey, rexp)
  let ccount = rng.next_int(3)
  let ckeys : Array[String] = []
  let cinputs : Array[@reconcile.TreeNodeInput[String, String]] = []
  for _c = 0; _c < ccount; _c = _c + 1 {
    let cid = next_id.val
    next_id.val += 1
    let ckey = "a" + cid.to_string()
    let cexp = rng.next_int(2) == 0
    ckeys.push(ckey)
    exp_map.set(ckey, cexp)
    let gkeys : Array[String] = []
    let ginputs : Array[@reconcile.TreeNodeInput[String, String]] = []
    if rng.next_int(2) == 0 {
      let gid = next_id.val
      next_id.val += 1
      let gkey = "a" + gid.to_string()
      let gexp = rng.next_int(2) == 0
      gkeys.push(gkey)
      exp_map.set(gkey, gexp)
      children_map.set(gkey, [])
      ginputs.push(tnode(gkey, gkey, expanded=gexp))
    }
    children_map.set(ckey, gkeys)
    cinputs.push(tnode(ckey, ckey, expanded=cexp, children=ginputs))
  }
  children_map.set(rkey, ckeys)
  (tnode(rkey, rkey, expanded=rexp, children=cinputs), children_map, exp_map)
}

///|
test "M-02.2 [G2 / R-04]: 5,000+ deep single-chain tree & wide tree non-recursive stress, single-Splice, and exact scope drop" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // =========================================================================
  // Part A: 5,005-node deep single-chain tree via TreeNodeInput (zero recursion)
  // =========================================================================
  let depth_n : Int32 = 5005
  let mut chain = tnode(
    "c" + (depth_n - 1).to_string(),
    "C" + (depth_n - 1).to_string(),
    expanded=true,
  )
  let mut idx = depth_n - 2
  while idx >= 0 {
    let k = "c" + idx.to_string()
    // Root c0 starts collapsed; c1..c5004 start expanded so expanding c0
    // flattens all 5,004 descendants in one explicit-stack pass.
    chain = tnode(k, "C" + idx.to_string(), expanded=idx > 0, children=[chain])
    idx -= 1
  }

  let roots = [
    tnode("sib_before", "Before"),
    chain,
    tnode("sib_after", "After"),
  ]
  let proj = match @reconcile.TreeProjection::try_new(rt, owner~, roots~) {
    Ok(p) => p
    Err(_) => fail("5,005-deep chain try_new failed")
  }
  assert_eq(proj.node_count(), depth_n + 2)
  assert_eq(proj.visible_count(), 3)
  assert_eq(proj.visible_keys(), ["sib_before", "c0", "sib_after"])
  assert_eq(proj.node_snapshot("c5004").unwrap().depth, 5004)
  assert_false(proj.is_visible("c5004"))

  let sid_before = proj.visible_scope_id("sib_before").unwrap()
  let sid_c0 = proj.visible_scope_id("c0").unwrap()
  let sid_after = proj.visible_scope_id("sib_after").unwrap()
  let node_before = proj.target().peek_at(0).unwrap()
  let node_after = proj.target().peek_at(2).unwrap()

  let obs_scope = rt.create_scope()
  let before_fires : Ref[Int32] = Ref(0)
  let after_fires : Ref[Int32] = Ref(0)
  let patches_log : Array[
    Array[@delta.ListPatch[@reconcile.FlattenedTreeNode[String, String]]],
  ] = []
  obs_scope.with_scope(fn() {
    ignore(
      @delta.autorun(rt, fn() {
        ignore(node_before.data.get())
        ignore(node_before.expanded.get())
        ignore(node_before.has_children.get())
        before_fires.val += 1
      }),
    )
    ignore(
      @delta.autorun(rt, fn() {
        ignore(node_after.data.get())
        ignore(node_after.expanded.get())
        ignore(node_after.has_children.get())
        after_fires.val += 1
      }),
    )
    ignore(proj.target().on_change(fn(batch) { patches_log.push(batch) }))
  })
  assert_eq(before_fires.val, 1)
  assert_eq(after_fires.val, 1)

  let base_diag = rt.diagnostics()

  // 1. Root expand c0 -> strictly 1 local Splice inserting 5,004 descendants.
  assert_eq(proj.expand("c0"), Ok(true))
  assert_eq(proj.visible_count(), depth_n + 2)
  assert_eq(proj.visible_key_at(0), Some("sib_before"))
  assert_eq(proj.visible_key_at(1), Some("c0"))
  assert_eq(proj.visible_key_at(5005), Some("c5004"))
  assert_eq(proj.visible_key_at(5006), Some("sib_after"))
  assert_eq(proj.target().peek_at(5005).unwrap().depth, 5004)
  assert_eq(patches_log.length(), 1)
  assert_eq(patches_log[0].length(), 1)
  match patches_log[0][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 2)
      assert_eq(delete_count, 0)
      assert_eq(deleted.length(), 0)
      assert_eq(inserted.length(), 5004)
      assert_eq(inserted[0].key, "c1")
      assert_eq(inserted[5003].key, "c5004")
    }
    _ => fail("expected single local Splice on 5,005-deep root expand")
  }
  assert_eq(proj.visible_scope_id("sib_before"), Some(sid_before))
  assert_eq(proj.visible_scope_id("c0"), Some(sid_c0))
  assert_eq(proj.visible_scope_id("sib_after"), Some(sid_after))
  assert_eq(before_fires.val, 1)
  assert_eq(after_fires.val, 1)
  let expanded_diag = rt.diagnostics()
  assert_eq(expanded_diag.active_scopes, base_diag.active_scopes + 5004)
  assert_eq(expanded_diag.active_atoms, base_diag.active_atoms + 5004 * 3)

  // 2. Mid-chain collapse c2500 -> strictly 1 local Splice deleting 2,504 descendants.
  let sid_c2500 = proj.visible_scope_id("c2500").unwrap()
  assert_eq(proj.collapse("c2500"), Ok(true))
  assert_eq(proj.visible_count(), 2503)
  assert_eq(patches_log.length(), 2)
  assert_eq(patches_log[1].length(), 1)
  match patches_log[1][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 2502)
      assert_eq(delete_count, 2504)
      assert_eq(deleted.length(), 2504)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected single local Splice on mid-chain collapse")
  }
  let mid_diag = rt.diagnostics()
  assert_eq(mid_diag.active_scopes, base_diag.active_scopes + 2500)
  assert_eq(mid_diag.active_atoms, base_diag.active_atoms + 2500 * 3)
  assert_eq(proj.visible_scope_id("c2500"), Some(sid_c2500))
  assert_eq(proj.visible_scope_id("sib_before"), Some(sid_before))
  assert_eq(proj.visible_scope_id("sib_after"), Some(sid_after))

  // 3. Mid-chain re-expand c2500 -> strictly 1 local Splice inserting 2,504 descendants.
  assert_eq(proj.expand("c2500"), Ok(true))
  assert_eq(proj.visible_count(), depth_n + 2)
  assert_eq(patches_log.length(), 3)
  assert_eq(patches_log[2].length(), 1)
  match patches_log[2][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 2502)
      assert_eq(delete_count, 0)
      assert_eq(deleted.length(), 0)
      assert_eq(inserted.length(), 2504)
    }
    _ => fail("expected single local Splice on mid-chain re-expand")
  }
  assert_eq(rt.diagnostics().active_scopes, base_diag.active_scopes + 5004)

  // 4. Root collapse c0 -> exact return to pre-expand scope & Atom baseline!
  assert_eq(proj.collapse("c0"), Ok(true))
  assert_eq(proj.visible_count(), 3)
  assert_eq(patches_log.length(), 4)
  assert_eq(patches_log[3].length(), 1)
  match patches_log[3][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 2)
      assert_eq(delete_count, 5004)
      assert_eq(deleted.length(), 5004)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected single local Splice on 5,005-deep root collapse")
  }
  let collapsed_diag = rt.diagnostics()
  assert_eq(collapsed_diag.active_scopes, base_diag.active_scopes)
  assert_eq(collapsed_diag.active_atoms, base_diag.active_atoms)
  assert_eq(proj.visible_scope_id("sib_before"), Some(sid_before))
  assert_eq(proj.visible_scope_id("c0"), Some(sid_c0))
  assert_eq(proj.visible_scope_id("sib_after"), Some(sid_after))
  assert_eq(before_fires.val, 1)
  assert_eq(after_fires.val, 1)

  // 5. Deep subtree removal (both visible 2,505-node tail and collapsed 2,500-node head).
  assert_eq(proj.expand("c0"), Ok(true))
  assert_eq(proj.remove_subtree("c2500"), Ok(2505))
  assert_eq(proj.node_count(), 2502)
  assert_eq(proj.visible_count(), 2502)
  assert_eq(patches_log.length(), 6)
  assert_eq(patches_log[5].length(), 1)
  match patches_log[5][0] {
    Splice(start~, delete_count~, deleted=_, inserted~) => {
      assert_eq(start, 2501)
      assert_eq(delete_count, 2505)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected single Splice on visible deep subtree removal")
  }
  assert_eq(proj.collapse("c0"), Ok(true))
  assert_eq(proj.remove_subtree("c0"), Ok(2500))
  assert_eq(proj.node_count(), 2)
  assert_eq(proj.visible_keys(), ["sib_before", "sib_after"])
  assert_eq(proj.visible_scope_id("sib_before"), Some(sid_before))
  assert_eq(proj.visible_scope_id("sib_after"), Some(sid_after))
  assert_eq(before_fires.val, 1)
  assert_eq(after_fires.val, 1)

  obs_scope.dispose()
  proj.dispose()
  assert_true(proj.diagnostics().is_clean())

  // =========================================================================
  // Part B: 5,005-node deep chain via try_new_with_accessor (flat backing)
  //         including step-by-step + bulk expand & collapse
  // =========================================================================
  let flat_nodes : Array[FlatChainNode] = Array(capacity=depth_n)
  for i = 0; i < depth_n; i = i + 1 {
    flat_nodes.push({
      key: "a" + i.to_string(),
      label: "A" + i.to_string(),
      // a0..a4 start collapsed for step-by-step expansion; a5..a5004 start expanded
      // so expanding a4 unfolds all 5,000 remaining nodes in one local Splice.
      expanded: i >= 5,
      child_idx: if i + 1 < depth_n {
        i + 1
      } else {
        -1
      },
    })
  }
  let acc_proj = match
    @reconcile.TreeProjection::try_new_with_accessor(
      rt,
      owner~,
      roots=[flat_nodes[0]],
      key_of=fn(n) { n.key },
      children_of=fn(n) {
        if n.child_idx >= 0 {
          [flat_nodes[n.child_idx]]
        } else {
          []
        }
      },
      is_expanded=fn(n) { n.expanded },
    ) {
    Ok(p) => p
    Err(_) => fail("5,005-deep try_new_with_accessor failed")
  }
  let acc_base = rt.diagnostics()
  assert_eq(acc_proj.node_count(), depth_n)
  assert_eq(acc_proj.visible_count(), 1)
  // Step-by-step expand a0 -> a1 -> a2 -> a3, then bulk expand a4 (+5,000 nodes).
  assert_eq(acc_proj.expand("a0"), Ok(true))
  assert_eq(acc_proj.visible_count(), 2)
  assert_eq(acc_proj.expand("a1"), Ok(true))
  assert_eq(acc_proj.visible_count(), 3)
  assert_eq(acc_proj.expand("a2"), Ok(true))
  assert_eq(acc_proj.visible_count(), 4)
  assert_eq(acc_proj.expand("a3"), Ok(true))
  assert_eq(acc_proj.visible_count(), 5)
  assert_eq(acc_proj.expand("a4"), Ok(true))
  assert_eq(acc_proj.visible_count(), depth_n)
  assert_eq(acc_proj.target().peek_at(depth_n - 1).unwrap().depth, depth_n - 1)
  assert_eq(
    acc_proj.target().peek_at(depth_n - 1).unwrap().data.peek().label,
    "A5004",
  )
  // Step-by-step collapse a4 -> a3 -> a2 -> a1 -> a0 and verify exact scope/Atom drop.
  assert_eq(acc_proj.collapse("a4"), Ok(true))
  assert_eq(acc_proj.visible_count(), 5)
  assert_eq(acc_proj.collapse("a3"), Ok(true))
  assert_eq(acc_proj.collapse("a2"), Ok(true))
  assert_eq(acc_proj.collapse("a1"), Ok(true))
  assert_eq(acc_proj.collapse("a0"), Ok(true))
  assert_eq(acc_proj.visible_count(), 1)
  assert_eq(rt.diagnostics().active_scopes, acc_base.active_scopes)
  assert_eq(rt.diagnostics().active_atoms, acc_base.active_atoms)
  acc_proj.dispose()
  assert_true(acc_proj.diagnostics().is_clean())

  // =========================================================================
  // Part C: 5,050-node wide tree (50 branches x 100 leaves) with siblings
  // =========================================================================
  let branches : Array[@reconcile.TreeNodeInput[String, String]] = Array(
    capacity=50,
  )
  for b = 0; b < 50; b = b + 1 {
    let leaves : Array[@reconcile.TreeNodeInput[String, String]] = Array(
      capacity=100,
    )
    for l = 0; l < 100; l = l + 1 {
      let lk = "b" + b.to_string() + "_l" + l.to_string()
      leaves.push(tnode(lk, lk))
    }
    let bk = "b" + b.to_string()
    branches.push(tnode(bk, bk, expanded=true, children=leaves))
  }
  let wide_roots = [
    tnode("w_before", "WBefore"),
    tnode("w_root", "WRoot", expanded=false, children=branches),
    tnode("w_after", "WAfter"),
  ]
  let wide_proj = match
    @reconcile.TreeProjection::try_new(rt, owner~, roots=wide_roots) {
    Ok(p) => p
    Err(_) => fail("wide tree try_new failed")
  }
  assert_eq(wide_proj.node_count(), 5053)
  assert_eq(wide_proj.visible_count(), 3)
  let wid_before = wide_proj.visible_scope_id("w_before").unwrap()
  let wid_root = wide_proj.visible_scope_id("w_root").unwrap()
  let wid_after = wide_proj.visible_scope_id("w_after").unwrap()
  let wide_patches : Array[
    Array[@delta.ListPatch[@reconcile.FlattenedTreeNode[String, String]]],
  ] = []
  let wide_obs = rt.create_scope()
  wide_obs.with_scope(fn() {
    ignore(wide_proj.target().on_change(fn(batch) { wide_patches.push(batch) }))
  })
  let wide_base = rt.diagnostics()

  // Expand wide root -> single Splice of 5,050 descendants.
  assert_eq(wide_proj.expand("w_root"), Ok(true))
  assert_eq(wide_proj.visible_count(), 5053)
  assert_eq(wide_patches.length(), 1)
  assert_eq(wide_patches[0].length(), 1)
  match wide_patches[0][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 2)
      assert_eq(delete_count, 0)
      assert_eq(deleted.length(), 0)
      assert_eq(inserted.length(), 5050)
    }
    _ => fail("expected single local Splice on wide expand")
  }
  assert_eq(wide_proj.visible_scope_id("w_before"), Some(wid_before))
  assert_eq(wide_proj.visible_scope_id("w_root"), Some(wid_root))
  assert_eq(wide_proj.visible_scope_id("w_after"), Some(wid_after))
  assert_eq(rt.diagnostics().active_scopes, wide_base.active_scopes + 5050)
  assert_eq(rt.diagnostics().active_atoms, wide_base.active_atoms + 5050 * 3)

  // Collapse middle branch b25 -> single Splice of 100 leaves, scopes drop by 100.
  assert_eq(wide_proj.collapse("b25"), Ok(true))
  assert_eq(wide_proj.visible_count(), 4953)
  assert_eq(wide_patches.length(), 2)
  assert_eq(wide_patches[1].length(), 1)
  match wide_patches[1][0] {
    Splice(start=_, delete_count~, deleted~, inserted~) => {
      assert_eq(delete_count, 100)
      assert_eq(deleted.length(), 100)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected single local Splice on wide branch collapse")
  }
  assert_eq(rt.diagnostics().active_scopes, wide_base.active_scopes + 4950)
  assert_eq(rt.diagnostics().active_atoms, wide_base.active_atoms + 4950 * 3)

  // Collapse wide root -> exact return to baseline.
  assert_eq(wide_proj.collapse("w_root"), Ok(true))
  assert_eq(wide_proj.visible_count(), 3)
  assert_eq(wide_patches.length(), 3)
  assert_eq(wide_patches[2].length(), 1)
  match wide_patches[2][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 2)
      assert_eq(delete_count, 4950)
      assert_eq(deleted.length(), 4950)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected single local Splice on wide root collapse")
  }
  assert_eq(rt.diagnostics().active_scopes, wide_base.active_scopes)
  assert_eq(rt.diagnostics().active_atoms, wide_base.active_atoms)
  assert_eq(wide_proj.visible_scope_id("w_before"), Some(wid_before))
  assert_eq(wide_proj.visible_scope_id("w_root"), Some(wid_root))
  assert_eq(wide_proj.visible_scope_id("w_after"), Some(wid_after))

  wide_obs.dispose()
  wide_proj.dispose()
  owner.dispose()
  assert_true(wide_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.2 [G4]: External RxSet delete collapse, hidden-node updates, out-of-order mixed replace/clear, and mid-flight target disposal rollback" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  let ext_set = owner.with_scope(() => @delta.rx_set(rt, ["r1", "r1a", "r2"]))
  let roots = [
    tnode("r1", "R1", children=[
      tnode("r1a", "R1A", children=[
        tnode("r1a1", "R1A1"),
        tnode("r1a2", "R1A2"),
      ]),
      tnode("r1b", "R1B", children=[tnode("r1b1", "R1B1")]),
    ]),
    tnode("r2", "R2", children=[
      tnode("r2a", "R2A", children=[tnode("r2a1", "R2A1")]),
    ]),
    tnode("r3", "R3"),
  ]
  let proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots~,
      expanded_keys=ext_set,
    ) {
    Ok(p) => p
    Err(_) => fail("try_new failed")
  }
  assert_eq(proj.visible_keys(), [
    "r1", "r1a", "r1a1", "r1a2", "r1b", "r2", "r2a", "r3",
  ])
  let sid_r1 = proj.visible_scope_id("r1").unwrap()
  let sid_r2 = proj.visible_scope_id("r2").unwrap()
  let sid_r3 = proj.visible_scope_id("r3").unwrap()
  let node_r1 = proj.target().peek_at(0).unwrap()

  let obs_scope = rt.create_scope()
  let patches_log : Array[
    Array[@delta.ListPatch[@reconcile.FlattenedTreeNode[String, String]]],
  ] = []
  obs_scope.with_scope(fn() {
    ignore(proj.target().on_change(fn(batch) { patches_log.push(batch) }))
  })

  // 1. External RxSet::delete directly drives visible node collapse -> strictly 1 local Splice & immediate scope drop.
  let diag_before_del = rt.diagnostics()
  ext_set.delete("r1")
  assert_eq(proj.visible_keys(), ["r1", "r2", "r2a", "r3"])
  assert_eq(node_r1.expanded.peek(), false)
  assert_false(proj.is_expanded("r1"))
  assert_eq(patches_log.length(), 1)
  assert_eq(patches_log[0].length(), 1)
  match patches_log[0][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 1)
      assert_eq(delete_count, 4)
      assert_eq(deleted.length(), 4)
      assert_eq(inserted.length(), 0)
    }
    _ => fail("expected single local Splice on external RxSet::delete collapse")
  }
  assert_eq(proj.visible_scope_id("r1"), Some(sid_r1))
  assert_eq(proj.visible_scope_id("r2"), Some(sid_r2))
  assert_eq(proj.visible_scope_id("r3"), Some(sid_r3))
  let diag_after_del = rt.diagnostics()
  assert_eq(diag_after_del.active_scopes, diag_before_del.active_scopes - 4)
  assert_eq(diag_after_del.active_atoms, diag_before_del.active_atoms - 12)

  // 2. External RxSet::add & delete on hidden nodes under collapsed ancestor r1 emit 0 Splices
  //    and take effect seamlessly when r1 is expanded later.
  ext_set.delete("r1a")
  ext_set.add("r1b")
  assert_eq(patches_log.length(), 1) // strictly 0 Splices emitted!
  assert_false(proj.is_expanded("r1a"))
  assert_true(proj.is_expanded("r1b"))
  assert_false(proj.is_visible("r1a"))
  assert_false(proj.is_visible("r1b"))
  assert_eq(rt.diagnostics().active_scopes, diag_after_del.active_scopes)
  assert_eq(rt.diagnostics().active_atoms, diag_after_del.active_atoms)

  ext_set.add("r1")
  assert_eq(proj.visible_keys(), ["r1", "r1a", "r1b", "r1b1", "r2", "r2a", "r3"])
  assert_eq(patches_log.length(), 2)
  assert_eq(patches_log[1].length(), 1)
  match patches_log[1][0] {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      assert_eq(start, 1)
      assert_eq(delete_count, 0)
      assert_eq(deleted.length(), 0)
      assert_eq(inserted.length(), 3)
      assert_eq(inserted[0].key, "r1a")
      assert_eq(inserted[1].key, "r1b")
      assert_eq(inserted[2].key, "r1b1")
    }
    _ => fail("expected single local Splice on hidden-updated re-expand")
  }

  // 3. Multi-key out-of-order mixed collapse + expand via RxSet::replace (child listed before parent + unknown key).
  //    Simultaneously: collapse r1, mark hidden r1a expanded, keep r2 expanded and expand r2a (r2a listed before r2).
  ext_set.replace(["r2a", "r1a", "ghost_key", "r2"])
  assert_eq(proj.visible_keys(), ["r1", "r2", "r2a", "r2a1", "r3"])
  assert_false(proj.is_expanded("r1"))
  assert_true(proj.is_expanded("r1a"))
  assert_false(proj.is_expanded("r1b"))
  assert_true(proj.is_expanded("r2"))
  assert_true(proj.is_expanded("r2a"))
  assert_eq(proj.visible_scope_id("r1"), Some(sid_r1))
  assert_eq(proj.visible_scope_id("r2"), Some(sid_r2))
  assert_eq(proj.visible_scope_id("r3"), Some(sid_r3))
  // Verify every visible node's rendered expanded Atom matches authoritative is_expanded.
  let vis_rows = proj.target().peek_array()
  for i = 0; i < vis_rows.length(); i = i + 1 {
    assert_eq(vis_rows[i].expanded.peek(), proj.is_expanded(vis_rows[i].key))
  }
  // Exact scope count: diag_after_del had 4 visible nodes (r1, r2, r2a, r3); now 5 (+r2a1).
  assert_eq(rt.diagnostics().active_scopes, diag_after_del.active_scopes + 1)
  assert_eq(rt.diagnostics().active_atoms, diag_after_del.active_atoms + 3)

  // 4. RxSet::clear collapses all branches cleanly and immediately drops hidden scopes/Atoms.
  ext_set.clear()
  assert_eq(proj.visible_keys(), ["r1", "r2", "r3"])
  assert_eq(rt.diagnostics().active_scopes, diag_after_del.active_scopes - 1)
  assert_eq(rt.diagnostics().active_atoms, diag_after_del.active_atoms - 3)

  // 4b. Pre-seeded external RxSet key takes effect immediately when lazy subtree is inserted.
  ext_set.replace(["r3", "lazy_b"])
  assert_eq(
    proj.insert_subtree(
      parent="r3",
      tnode("lazy_b", "LazyB", expanded=false, children=[
        tnode("lazy_leaf", "LazyLeaf"),
      ]),
    ),
    Ok(()),
  )
  assert_eq(proj.visible_keys(), ["r1", "r2", "r3", "lazy_b", "lazy_leaf"])
  assert_true(proj.is_expanded("lazy_b"))

  obs_scope.dispose()
  proj.dispose()
  assert_true(proj.diagnostics().is_clean())

  // 5. apply_expanded_patches failure invariant when external target is disposed mid-flight:
  //    Both to_collapse (leaf + non-leaf) and to_expand (leaf + non-leaf) must preserve
  //    nodes[k].expanded == visible_entries[k].rendered_expanded (atomic rollback).
  let ext_scope = rt.create_scope()
  let ext_target : @delta.RxList[@reconcile.FlattenedTreeNode[String, String]] = ext_scope.with_scope(() => {
      @delta.rx_list_empty(rt)
    },
  )
  let fail_set = ext_scope.with_scope(() => {
    @delta.rx_set(rt, ["leaf_c", "branch_c"])
  })
  let fail_errors : Array[@reconcile.ReconcileError[String]] = []
  let fail_proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots=[
        tnode("leaf_c", "LeafC"),
        tnode("branch_c", "BranchC", children=[tnode("branch_c1", "BC1")]),
        tnode("leaf_e", "LeafE"),
        tnode("branch_e", "BranchE", children=[tnode("branch_e1", "BE1")]),
      ],
      expanded_keys=fail_set,
      target=ext_target,
      on_error=fn(e) { fail_errors.push(e) },
    ) {
    Ok(p) => p
    Err(_) => fail("fail_proj try_new failed")
  }
  let n_leaf_c = ext_target.peek_at(0).unwrap()
  let n_branch_c = ext_target.peek_at(1).unwrap()
  let n_leaf_e = ext_target.peek_at(3).unwrap()
  let n_branch_e = ext_target.peek_at(4).unwrap()
  assert_eq(n_leaf_c.key, "leaf_c")
  assert_eq(n_branch_c.key, "branch_c")
  assert_eq(n_leaf_e.key, "leaf_e")
  assert_eq(n_branch_e.key, "branch_e")

  // Dispose external target mid-flight.
  ext_target.dispose()

  // Case A: Mixed collapse (leaf_c + branch_c) + expand (leaf_e + branch_e) via RxSet::replace.
  fail_set.replace(["leaf_e", "branch_e"])
  assert_eq(fail_errors.length(), 1)
  match fail_errors[0] {
    InvalidPatch(_) => ()
    _ => fail("expected InvalidPatch on disposed target in replace")
  }
  assert_eq(fail_proj.is_expanded("leaf_c"), true)
  assert_eq(n_leaf_c.expanded.peek(), true)
  assert_eq(fail_proj.is_expanded("branch_c"), true)
  assert_eq(n_branch_c.expanded.peek(), true)
  assert_eq(fail_proj.is_expanded("leaf_e"), false)
  assert_eq(n_leaf_e.expanded.peek(), false)
  assert_eq(fail_proj.is_expanded("branch_e"), false)
  assert_eq(n_branch_e.expanded.peek(), false)

  // Case B: Collapse-only batch with leaf before non-leaf branch via direct apply_expanded_patches.
  match
    fail_proj.apply_expanded_patches([
      @delta.SetPatch::Delete("leaf_c"),
      @delta.SetPatch::Delete("branch_c"),
    ]) {
    Err(InvalidPatch(_)) => ()
    _ =>
      fail(
        "expected Err(InvalidPatch) on collapse-only batch with disposed target",
      )
  }
  assert_eq(fail_proj.is_expanded("leaf_c"), true)
  assert_eq(n_leaf_c.expanded.peek(), true)
  assert_eq(fail_proj.is_expanded("branch_c"), true)
  assert_eq(n_branch_c.expanded.peek(), true)

  // Case C: Expand-only batch with leaf before non-leaf branch via direct apply_expanded_patches.
  match
    fail_proj.apply_expanded_patches([
      @delta.SetPatch::Add("leaf_e"),
      @delta.SetPatch::Add("branch_e"),
    ]) {
    Err(InvalidPatch(_)) => ()
    _ =>
      fail(
        "expected Err(InvalidPatch) on expand-only batch with disposed target",
      )
  }
  assert_eq(fail_proj.is_expanded("leaf_e"), false)
  assert_eq(n_leaf_e.expanded.peek(), false)
  assert_eq(fail_proj.is_expanded("branch_e"), false)
  assert_eq(n_branch_e.expanded.peek(), false)

  fail_proj.dispose()
  ext_scope.dispose()
  owner.dispose()
  assert_true(fail_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.2 [G7a]: End-to-end TreeProjection -> KeyedReconciler pipeline preserving sibling ScopeIds and zero leak" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  let ext_set = owner.with_scope(() => @delta.rx_set_empty(rt))
  let roots = [
    tnode("r1", "R1", children=[
      tnode("r1a", "R1A", children=[tnode("r1a1", "R1A1")]),
      tnode("r1b", "R1B"),
    ]),
    tnode("r2", "R2", children=[tnode("r2a", "R2A")]),
    tnode("r3", "R3"),
  ]
  let proj = match
    @reconcile.TreeProjection::try_new(
      rt,
      owner~,
      roots~,
      expanded_keys=ext_set,
      data_eq=fn(a, b) { a == b },
    ) {
    Ok(p) => p
    Err(_) => fail("pipeline TreeProjection::try_new failed")
  }

  let cleanup_counts : Map[String, Int32] = Map([])
  let observed_data : Map[String, String] = Map([])
  let observed_index : Map[String, Int32] = Map([])
  let observed_expanded : Map[String, Bool] = Map([])

  let reconciler = match
    @reconcile.KeyedReconciler::try_new(
      rt,
      owner~,
      source=proj.target(),
      key_of=fn(row) { row.key },
      mount=fn(ctx) {
        let k = ctx.key
        ctx.scope.with_scope(fn() {
          ignore(
            @delta.autorun(rt, fn() {
              let row = ctx.item.get()
              observed_data.set(k, row.data.get())
              observed_expanded.set(k, row.expanded.get())
              ignore(row.has_children.get())
            }),
          )
          ignore(
            @delta.autorun(rt, fn() { observed_index.set(k, ctx.index.get()) }),
          )
        })
        ctx.scope.on_cleanup(fn() {
          let prev = cleanup_counts.get(k).unwrap_or(0)
          cleanup_counts.set(k, prev + 1)
        })
      },
    ) {
    Ok(r) => r
    Err(_) => fail("pipeline KeyedReconciler::try_new failed")
  }

  assert_eq(reconciler.keys(), ["r1", "r2", "r3"])
  let r1_entry = reconciler.entry("r1").unwrap()
  let r2_entry = reconciler.entry("r2").unwrap()
  let r3_entry = reconciler.entry("r3").unwrap()
  assert_eq(observed_index.get("r1"), Some(0))
  assert_eq(observed_index.get("r2"), Some(1))
  assert_eq(observed_index.get("r3"), Some(2))

  // 1. Expand r1 (and r1a): descendants mount, surviving siblings keep exact ScopeId & generation.
  assert_eq(proj.expand("r1a"), Ok(true))
  assert_eq(proj.expand("r1"), Ok(true))
  assert_eq(reconciler.keys(), ["r1", "r1a", "r1a1", "r1b", "r2", "r3"])
  assert_eq(reconciler.entry("r1").unwrap().scope_id, r1_entry.scope_id)
  assert_eq(reconciler.entry("r1").unwrap().generation, r1_entry.generation)
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_entry.scope_id)
  assert_eq(reconciler.entry("r2").unwrap().generation, r2_entry.generation)
  assert_eq(reconciler.entry("r3").unwrap().scope_id, r3_entry.scope_id)
  assert_eq(reconciler.entry("r3").unwrap().generation, r3_entry.generation)
  assert_eq(observed_index.get("r2"), Some(4))
  assert_eq(observed_index.get("r3"), Some(5))
  assert_eq(observed_expanded.get("r1"), Some(true))
  assert_eq(reconciler.stats().total_unmounts, 0)

  // 2. In-place update_data propagates via fine-grained data Atom with 0 reconciler batches / 0 unmounts!
  let batches_before_upd = reconciler.stats().applied_batches
  assert_eq(proj.update_data("r1", "R1-v2"), Ok(()))
  assert_eq(proj.update_data("r1a", "R1A-v2"), Ok(()))
  assert_eq(observed_data.get("r1"), Some("R1-v2"))
  assert_eq(observed_data.get("r1a"), Some("R1A-v2"))
  assert_eq(reconciler.stats().applied_batches, batches_before_upd)
  assert_eq(reconciler.stats().total_unmounts, 0)

  // 3. Incremental insert_subtree & remove_subtree keep surviving siblings intact.
  assert_eq(
    proj.insert_subtree(parent="r1", index=1, tnode("r1m", "R1M")),
    Ok(()),
  )
  assert_eq(reconciler.keys(), ["r1", "r1a", "r1a1", "r1m", "r1b", "r2", "r3"])
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_entry.scope_id)
  assert_eq(observed_index.get("r2"), Some(5))
  assert_eq(proj.remove_subtree("r1m"), Ok(1))
  assert_eq(cleanup_counts.get("r1m"), Some(1))
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_entry.scope_id)

  // 4. Collapse r1 -> hidden descendants unmount strictly once; surviving siblings untouched.
  assert_eq(proj.collapse("r1"), Ok(true))
  assert_eq(reconciler.keys(), ["r1", "r2", "r3"])
  assert_eq(cleanup_counts.get("r1a"), Some(1))
  assert_eq(cleanup_counts.get("r1a1"), Some(1))
  assert_eq(cleanup_counts.get("r1b"), Some(1))
  assert_eq(cleanup_counts.get("r1"), None)
  assert_eq(cleanup_counts.get("r2"), None)
  assert_eq(cleanup_counts.get("r3"), None)
  assert_eq(reconciler.entry("r1").unwrap().scope_id, r1_entry.scope_id)
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_entry.scope_id)
  assert_eq(reconciler.entry("r3").unwrap().scope_id, r3_entry.scope_id)
  assert_eq(observed_expanded.get("r1"), Some(false))
  assert_eq(observed_index.get("r2"), Some(1))
  assert_eq(observed_index.get("r3"), Some(2))

  // 5. Simultaneous collapse + expand via external RxSet::replace in one batch.
  ext_set.replace(["r2"])
  assert_eq(reconciler.keys(), ["r1", "r2", "r2a", "r3"])
  assert_eq(reconciler.entry("r1").unwrap().scope_id, r1_entry.scope_id)
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_entry.scope_id)
  assert_eq(reconciler.entry("r3").unwrap().scope_id, r3_entry.scope_id)
  assert_eq(observed_data.get("r2a"), Some("R2A"))

  // Explicit disposal path.
  reconciler.dispose()
  proj.dispose()
  owner.dispose()
  assert_true(reconciler.diagnostics().is_clean())
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())

  // Cascading parent disposal path for TreeProjection -> KeyedReconciler pipeline.
  let owner2 = rt.create_scope()
  let proj2 = match
    @reconcile.TreeProjection::try_new(rt, owner=owner2, roots=[
      tnode("p1", "P1", expanded=true, children=[tnode("p1a", "P1A")]),
    ]) {
    Ok(p) => p
    Err(_) => fail("proj2 try_new failed")
  }
  let rec2 = match
    @reconcile.KeyedReconciler::try_new(
      rt,
      owner=owner2,
      source=proj2.target(),
      key_of=fn(r) { r.key },
      mount=fn(ctx) {
        ctx.scope.with_scope(fn() {
          ignore(@delta.autorun(rt, fn() { ignore(ctx.item.get().data.get()) }))
        })
      },
    ) {
    Ok(r) => r
    Err(_) => fail("rec2 try_new failed")
  }
  assert_eq(rec2.keys(), ["p1", "p1a"])
  owner2.dispose()
  assert_true(rec2.diagnostics().is_clean())
  assert_true(proj2.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.2 [G7b]: Deterministic randomized tree operations vs independent NaiveTreeRefModel (internal & external RxSet)" {
  // Run two independent deterministic fuzz campaigns:
  // Campaign 0: internal expanded_keys
  // Campaign 1: external RxSet mixing imperative + reactive SetPatch mutations
  for mode = 0; mode < 2; mode = mode + 1 {
    let use_ext_set = mode == 1
    let rng = LcgRng::new(if use_ext_set { 2026121603U } else { 2026121602U })
    let rt = @delta.Runtime::new()
    let owner = rt.create_scope()
    let ext_set_opt : @delta.RxSet[String]? = if use_ext_set {
      Some(owner.with_scope(() => @delta.rx_set(rt, ["n0", "n2"])))
    } else {
      None
    }

    let next_id : Ref[Int32] = Ref(0)
    let init_roots : Array[@reconcile.TreeNodeInput[String, String]] = [
      build_random_subtree_input(rng, next_id, 2),
      build_random_subtree_input(rng, next_id, 2),
      build_random_subtree_input(rng, next_id, 1),
    ]

    let model = NaiveTreeRefModel::new()
    for i = 0; i < init_roots.length(); i = i + 1 {
      model.insert_input(None, i, init_roots[i], ext_set_opt)
    }

    let diag_before_proj = rt.diagnostics()
    let proj = match
      @reconcile.TreeProjection::try_new(
        rt,
        owner~,
        roots=init_roots,
        expanded_keys?=ext_set_opt,
      ) {
      Ok(p) => p
      Err(_) => fail("fuzz init TreeProjection::try_new failed")
    }

    let obs_scope = rt.create_scope()
    let patches_log : Array[
      Array[@delta.ListPatch[@reconcile.FlattenedTreeNode[String, String]]],
    ] = []
    obs_scope.with_scope(fn() {
      ignore(proj.target().on_change(fn(batch) { patches_log.push(batch) }))
    })
    // Compute base_scopes & base_atoms excluding projection_scope (1) and initial visible nodes (N scopes, 3*N atoms).
    let init_vis_len = model.flatten_visible().length()
    let base_scopes = rt.diagnostics().active_scopes - 1 - init_vis_len
    let base_atoms = rt.diagnostics().active_atoms - init_vis_len * 3
    ignore(diag_before_proj)

    assert_tree_matches_model(proj, model, rt, base_scopes, base_atoms)

    let steps : Int32 = 220
    let mut hit_expand : Int32 = 0
    let mut hit_collapse : Int32 = 0
    let mut hit_toggle : Int32 = 0
    let mut hit_insert : Int32 = 0
    let mut hit_insert_acc : Int32 = 0
    let mut hit_remove : Int32 = 0
    let mut hit_update : Int32 = 0
    let mut hit_set_add_del : Int32 = 0
    let mut hit_set_replace : Int32 = 0
    let mut hit_set_clear : Int32 = 0
    let mut hit_err : Int32 = 0
    for step = 0; step < steps; step = step + 1 {
      let keys = model.all_keys()
      let prev_patches = patches_log.length()
      let op = rng.next_int(11)

      if op == 0 && !keys.is_empty() {
        // expand(k)
        let k = keys[rng.next_int(keys.length())]
        let exp_changed = model.set_expanded(k, true)
        assert_eq(proj.expand(k), Ok(exp_changed))
        assert_only_single_splice_if_emitted(patches_log, prev_patches)
        hit_expand += 1
      } else if op == 1 && !keys.is_empty() {
        // collapse(k)
        let k = keys[rng.next_int(keys.length())]
        let exp_changed = model.set_expanded(k, false)
        assert_eq(proj.collapse(k), Ok(exp_changed))
        assert_only_single_splice_if_emitted(patches_log, prev_patches)
        hit_collapse += 1
      } else if op == 2 && !keys.is_empty() {
        // toggle(k)
        let k = keys[rng.next_int(keys.length())]
        let next_state = !model.nodes.get(k).unwrap().expanded
        ignore(model.set_expanded(k, next_state))
        assert_eq(proj.toggle(k), Ok(next_state))
        assert_only_single_splice_if_emitted(patches_log, prev_patches)
        hit_toggle += 1
      } else if op == 3 || (keys.length() < 6 && op != 10) {
        // insert_subtree (under root or existing node, random valid index)
        if keys.length() < 45 {
          let sub = build_random_subtree_input(rng, next_id, 2)
          let (parent, sib_len) : (String?, Int32) = if keys.is_empty() ||
            rng.next_int(3) == 0 {
            (None, model.root_keys.length())
          } else {
            let pk = keys[rng.next_int(keys.length())]
            (Some(pk), model.nodes.get(pk).unwrap().children.length())
          }
          let ins_idx = rng.next_int(sib_len + 1)
          model.insert_input(parent, ins_idx, sub, ext_set_opt)
          assert_eq(proj.insert_subtree(parent?, index=ins_idx, sub), Ok(()))
          assert_only_single_splice_if_emitted(patches_log, prev_patches)
          hit_insert += 1
        }
      } else if op == 4 {
        // insert_subtree_with_accessor
        if keys.length() < 45 {
          let (sub, children_map, exp_map) = build_random_accessor_subtree(
            rng, next_id,
          )
          let (parent, sib_len) : (String?, Int32) = if keys.is_empty() ||
            rng.next_int(3) == 0 {
            (None, model.root_keys.length())
          } else {
            let pk = keys[rng.next_int(keys.length())]
            (Some(pk), model.nodes.get(pk).unwrap().children.length())
          }
          let ins_idx = rng.next_int(sib_len + 1)
          model.insert_input(parent, ins_idx, sub, ext_set_opt)
          assert_eq(
            proj.insert_subtree_with_accessor(
              parent?,
              index=ins_idx,
              sub.key,
              key_of=fn(k) { k },
              children_of=fn(k) { children_map.get(k).unwrap_or([]) },
              is_expanded=fn(k) { exp_map.get(k).unwrap_or(false) },
            ),
            Ok(()),
          )
          assert_only_single_splice_if_emitted(patches_log, prev_patches)
          hit_insert_acc += 1
        }
      } else if op == 5 && keys.length() > 2 {
        // remove_subtree (visible or hidden)
        let k = keys[rng.next_int(keys.length())]
        let exp_removed = model.remove_subtree(k)
        assert_eq(proj.remove_subtree(k), Ok(exp_removed))
        assert_only_single_splice_if_emitted(patches_log, prev_patches)
        hit_remove += 1
      } else if op == 6 && !keys.is_empty() {
        // update_data (zero target splices)
        let k = keys[rng.next_int(keys.length())]
        let next_val = "U-" + step.to_string() + "-" + k
        model.nodes.get(k).unwrap().data = next_val
        assert_eq(proj.update_data(k, next_val), Ok(()))
        assert_eq(patches_log.length(), prev_patches)
        hit_update += 1
      } else if (op == 7 || op == 8 || op == 9) && use_ext_set {
        let ext_set = ext_set_opt.unwrap()
        if op == 7 && !keys.is_empty() {
          // Reactive RxSet::add or RxSet::delete
          let k = keys[rng.next_int(keys.length())]
          if rng.next_int(2) == 0 {
            ext_set.add(k)
          } else {
            ext_set.delete(k)
          }
          model.sync_from_set(ext_set)
          assert_only_single_splice_if_emitted(patches_log, prev_patches)
          hit_set_add_del += 1
        } else if op == 8 {
          // Out-of-order RxSet::replace (reverse order puts children before parents + ghost key)
          let next_keys : Array[String] = []
          let mut j = keys.length() - 1
          while j >= 0 {
            if rng.next_int(2) == 0 {
              next_keys.push(keys[j])
            }
            j -= 1
          }
          next_keys.push("ghost_" + step.to_string())
          ext_set.replace(next_keys)
          model.sync_from_set(ext_set)
          hit_set_replace += 1
        } else {
          // RxSet::clear
          ext_set.clear()
          model.sync_from_set(ext_set)
          hit_set_clear += 1
        }
      } else {
        // Adversarial invalid operations: must reject atomically with zero state drift!
        let err_kind = rng.next_int(4)
        if err_kind == 0 && !keys.is_empty() {
          // DuplicateKey against existing node (visible or collapsed)
          let dup_k = keys[rng.next_int(keys.length())]
          let bad = tnode("fresh_parent_" + step.to_string(), "Bad", children=[
            tnode(dup_k, "Dup"),
          ])
          assert_eq(proj.insert_subtree(bad), Err(DuplicateKey(dup_k)))
        } else if err_kind == 1 {
          // NodeNotFound across expand / remove / update / insert_subtree
          let miss = "missing_" + step.to_string()
          assert_eq(proj.expand(miss), Err(NodeNotFound(miss)))
          assert_eq(proj.remove_subtree(miss), Err(NodeNotFound(miss)))
          assert_eq(proj.update_data(miss, "X"), Err(NodeNotFound(miss)))
          assert_eq(
            proj.insert_subtree(parent=miss, tnode("tmp_x", "X")),
            Err(NodeNotFound(miss)),
          )
        } else if err_kind == 2 {
          // InvalidIndex (negative and > sibling_len)
          assert_eq(
            proj.insert_subtree(index=-1, tnode("tmp_neg", "X")),
            Err(InvalidIndex(-1)),
          )
          let bad_idx = model.root_keys.length() + 1
          assert_eq(
            proj.insert_subtree(index=bad_idx, tnode("tmp_hi", "X")),
            Err(InvalidIndex(bad_idx)),
          )
        } else {
          // Internal duplicate inside new subtree itself
          let dk = "self_dup_" + step.to_string()
          let bad_sub = tnode("sub_r_" + step.to_string(), "R", children=[
            tnode(dk, "A"),
            tnode(dk, "B"),
          ])
          assert_eq(proj.insert_subtree(bad_sub), Err(DuplicateKey(dk)))
        }
        assert_eq(patches_log.length(), prev_patches)
        hit_err += 1
      }

      assert_tree_matches_model(proj, model, rt, base_scopes, base_atoms)
    }

    assert_true(hit_expand > 0)
    assert_true(hit_collapse > 0)
    assert_true(hit_toggle > 0)
    assert_true(hit_insert > 0)
    assert_true(hit_insert_acc > 0)
    assert_true(hit_remove > 0)
    assert_true(hit_update > 0)
    assert_true(hit_err > 0)
    if use_ext_set {
      assert_true(hit_set_add_del > 0)
      assert_true(hit_set_replace > 0)
      assert_true(hit_set_clear > 0)
    }

    obs_scope.dispose()
    proj.dispose()
    owner.dispose()
    assert_true(proj.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-02.2 [G7c / R-03]: Explicit Perceus RC closure cycle breaking and 200-round churn stress" {
  let rt = @delta.Runtime::new()

  // Path A: Explicit dispose breaks direct RC cycles in both data_eq and on_error.
  {
    let owner = rt.create_scope()
    let cycle_ref : Ref[@reconcile.TreeProjection[String, String]?] = Ref(None)
    let eq_calls : Ref[Int32] = Ref(0)
    let err_calls : Ref[Int32] = Ref(0)
    let proj = match
      @reconcile.TreeProjection::try_new(
        rt,
        owner~,
        roots=[tnode("r1", "R1", expanded=true, children=[tnode("r1a", "R1A")])],
        data_eq=fn(a, b) {
          eq_calls.val += 1
          ignore(cycle_ref.val)
          a == b
        },
        on_error=fn(_) {
          err_calls.val += 1
          ignore(cycle_ref.val)
        },
      ) {
      Ok(p) => p
      Err(_) => fail("Perceus Path A try_new failed")
    }
    cycle_ref.val = Some(proj)
    assert_eq(proj.diagnostics().retained_closures, 2)
    assert_eq(proj.update_data("r1", "R1-next"), Ok(()))
    assert_eq(proj.expand("missing"), Err(NodeNotFound("missing")))
    assert_true(eq_calls.val >= 1)
    assert_eq(err_calls.val, 1)

    // Explicit dispose (and idempotent second dispose) zeroes all closure slots & subscriptions.
    proj.dispose()
    proj.dispose()
    assert_eq(proj.diagnostics().retained_closures, 0)
    assert_eq(proj.diagnostics().active_subscriptions, 0)
    assert_eq(proj.diagnostics().active_entries, 0)
    assert_eq(proj.diagnostics().active_scopes, 0)
    assert_true(proj.diagnostics().is_clean())

    cycle_ref.val = None
    owner.dispose()
    assert_true(rt.diagnostics().is_clean())
  }

  // Path B: Cascading parent owner.dispose() breaks direct RC cycles without calling proj.dispose().
  {
    let owner = rt.create_scope()
    let cycle_ref : Ref[@reconcile.TreeProjection[String, String]?] = Ref(None)
    let eq_calls : Ref[Int32] = Ref(0)
    let err_calls : Ref[Int32] = Ref(0)
    let proj = match
      @reconcile.TreeProjection::try_new(
        rt,
        owner~,
        roots=[tnode("p1", "P1", expanded=true, children=[tnode("p1a", "P1A")])],
        data_eq=fn(a, b) {
          eq_calls.val += 1
          ignore(cycle_ref.val)
          a == b
        },
        on_error=fn(_) {
          err_calls.val += 1
          ignore(cycle_ref.val)
        },
      ) {
      Ok(p) => p
      Err(_) => fail("Perceus Path B try_new failed")
    }
    cycle_ref.val = Some(proj)
    assert_eq(proj.diagnostics().retained_closures, 2)
    assert_eq(proj.update_data("p1", "P1-next"), Ok(()))
    assert_eq(proj.remove_subtree("missing"), Err(NodeNotFound("missing")))
    assert_true(eq_calls.val >= 1)
    assert_eq(err_calls.val, 1)

    owner.dispose()
    assert_false(proj.is_alive())
    assert_eq(proj.diagnostics().retained_closures, 0)
    assert_eq(proj.diagnostics().active_subscriptions, 0)
    assert_eq(proj.diagnostics().active_entries, 0)
    assert_eq(proj.diagnostics().active_scopes, 0)
    assert_true(proj.diagnostics().is_clean())

    cycle_ref.val = None
    assert_true(rt.diagnostics().is_clean())
  }

  // Path C: 200-round churn stress alternating explicit dispose / cascading owner dispose,
  // internal vs external RxSet & target, cyclic closures, and expand/collapse/insert/remove ops.
  for round = 0; round < 200; round = round + 1 {
    let owner = rt.create_scope()
    let ext_scope = rt.create_scope()
    let use_ext = round % 2 == 1
    let ext_set_opt : @delta.RxSet[String]? = if use_ext {
      Some(ext_scope.with_scope(() => @delta.rx_set(rt, ["r1"])))
    } else {
      None
    }
    let ext_target_opt : @delta.RxList[
      @reconcile.FlattenedTreeNode[String, String],
    ]? = if use_ext {
      Some(ext_scope.with_scope(() => @delta.rx_list_empty(rt)))
    } else {
      None
    }
    let cycle_ref : Ref[@reconcile.TreeProjection[String, String]?] = Ref(None)
    let proj = match
      @reconcile.TreeProjection::try_new(
        rt,
        owner~,
        roots=[
          tnode("r1", "R1", expanded=true, children=[tnode("r1a", "R1A")]),
          tnode("r2", "R2", children=[tnode("r2a", "R2A")]),
        ],
        expanded_keys?=ext_set_opt,
        target?=ext_target_opt,
        data_eq=fn(a, b) {
          ignore(cycle_ref.val)
          a == b
        },
        on_error=fn(_) { ignore(cycle_ref.val) },
      ) {
      Ok(p) => p
      Err(_) => fail("churn round try_new failed")
    }
    cycle_ref.val = Some(proj)
    assert_eq(proj.expand("r2"), Ok(true))
    assert_eq(proj.insert_subtree(parent="r1", tnode("r1b", "R1B")), Ok(()))
    assert_eq(proj.update_data("r1", "R1-upd"), Ok(()))
    assert_eq(proj.collapse("r1"), Ok(true))
    ignore(proj.expand("missing"))

    if round % 2 == 0 {
      proj.dispose()
      assert_true(proj.diagnostics().is_clean())
      owner.dispose()
    } else {
      owner.dispose()
      assert_true(proj.diagnostics().is_clean())
      match ext_target_opt {
        Some(t) => assert_eq(t.peek_length(), 0)
        None => ()
      }
    }
    cycle_ref.val = None
    ext_scope.dispose()
  }

  assert_true(rt.diagnostics().is_clean())
}
