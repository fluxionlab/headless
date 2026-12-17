///|
fn wb_tnode(
  key : Int32,
  data : Int32,
  expanded~ : Bool = false,
  children~ : Array[TreeNodeInput[Int32, Int32]] = [],
) -> TreeNodeInput[Int32, Int32] {
  TreeNodeInput::new(key~, data~, expanded~, children~)
}

///|
fn wb_next_u32(state : Ref[UInt32]) -> UInt32 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state.val = x
  x
}

///|
fn wb_rand_int(state : Ref[UInt32], bound : Int32) -> Int32 {
  (wb_next_u32(state) % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Recomputes expected visible DFS order directly from `proj.root_keys` and
/// `proj.nodes` without consulting `visible_keys` or cached indices.
fn wb_reference_dfs_visible(proj : TreeProjection[Int32, Int32]) -> Array[Int32] {
  let out : Array[Int32] = []
  let stack : Array[Int32] = []
  let mut r = proj.root_keys.length() - 1
  while r >= 0 {
    stack.push(proj.root_keys[r])
    r -= 1
  }
  while !stack.is_empty() {
    let k = stack.pop().unwrap()
    out.push(k)
    match proj.nodes.get(k) {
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
/// Asserts full consistency between `visible_keys`, `target`, `visible_entries`,
/// `visible_index_of`, and the authoritative from-root DFS reference.
fn wb_assert_full_tree_consistency(
  proj : TreeProjection[Int32, Int32],
  all_known_keys : Array[Int32],
) -> Unit raise {
  let expected_vis = wb_reference_dfs_visible(proj)
  assert_eq(proj.visible_keys(), expected_vis)
  assert_eq(proj.visible_count(), expected_vis.length())

  let target_arr = proj.target().peek_array()
  assert_eq(target_arr.length(), expected_vis.length())
  let vis_set : Map[Int32, Int32] = Map([], capacity=expected_vis.length())
  for i = 0; i < expected_vis.length(); i = i + 1 {
    let k = expected_vis[i]
    vis_set.set(k, i)
    assert_eq(target_arr[i].key, k)
    assert_eq(proj.visible_index_of(k), Some(i))
    assert_true(proj.is_visible(k))
    match proj.visible_entries.get(k) {
      Some(vis_rec) => {
        assert_eq(vis_rec.rendered_expanded, proj.is_expanded(k))
        assert_eq(target_arr[i].expanded.peek(), proj.is_expanded(k))
      }
      None => fail("visible key missing from visible_entries")
    }
  }
  assert_eq(proj.visible_entries.length(), expected_vis.length())

  for i = 0; i < all_known_keys.length(); i = i + 1 {
    let k = all_known_keys[i]
    if !vis_set.contains(k) {
      assert_eq(proj.visible_index_of(k), None)
      assert_false(proj.is_visible(k))
    }
  }
  assert_eq(proj.visible_index_of(-999999), None)
}

///|
test "P1-3 [C-02]: 5000+ visible nodes continuous visible_index_of is O(1) with 0 relabel steps and tail append is 0 relabel" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // Build 100 expanded roots x 50 children = 5,100 visible nodes.
  let roots : Array[TreeNodeInput[Int32, Int32]] = Array(capacity=100)
  let mut next_key : Int32 = 1
  for _r = 0; _r < 100; _r = _r + 1 {
    let rk = next_key
    next_key += 1
    let kids : Array[TreeNodeInput[Int32, Int32]] = Array(capacity=50)
    for _c = 0; _c < 50; _c = _c + 1 {
      let ck = next_key
      next_key += 1
      kids.push(wb_tnode(ck, ck))
    }
    roots.push(wb_tnode(rk, rk, expanded=true, children=kids))
  }

  let proj = TreeProjection::try_new(rt, owner~, roots~).unwrap()
  assert_eq(proj.visible_count(), 5100)

  // Prime any initial sync if needed, then verify 5,100 consecutive queries do 0 relabel steps.
  let vis_snapshot = proj.visible_keys()
  assert_eq(proj.visible_index_of(vis_snapshot[0]), Some(0))
  let steps_before_queries = proj.index_relabel_steps
  for i = 0; i < vis_snapshot.length(); i = i + 1 {
    assert_eq(proj.visible_index_of(vis_snapshot[i]), Some(i))
  }
  // Hidden / absent lookups also incur 0 relabel steps.
  for miss = 100000; miss < 100500; miss = miss + 1 {
    assert_eq(proj.visible_index_of(miss), None)
  }
  assert_eq(proj.index_relabel_steps - steps_before_queries, 0)

  // Tail append (root inserted at the end) must keep cache synced with 0 relabel steps.
  let steps_before_tail = proj.index_relabel_steps
  let tail_key = next_key
  next_key += 1
  let tail_child = next_key
  next_key += 1
  assert_eq(
    proj.insert_subtree(
      wb_tnode(tail_key, tail_key, expanded=true, children=[
        wb_tnode(tail_child, tail_child),
      ]),
    ),
    Ok(()),
  )
  assert_eq(proj.visible_count(), 5102)
  assert_eq(proj.visible_index_of(tail_key), Some(5100))
  assert_eq(proj.visible_index_of(tail_child), Some(5101))
  assert_eq(proj.visible_index_of(vis_snapshot[2500]), Some(2500))
  assert_eq(proj.index_relabel_steps - steps_before_tail, 0)

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P1-3 [C-02]: batch apply_expanded_patches of M >= 200 disjoint + nested nodes avoids O(M*V) relabeling" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // Build 250 top-level subtrees; each subtree has:
  //   root (expanded if i % 2 == 0) -> 2 mid branches -> 10 leaves each (23 nodes/subtree, 5,750 total).
  // Even subtrees start expanded (125 * 23 = 2,875 visible), odd subtrees start collapsed (125 visible) -> V0 = 3,000,
  // plus 2,100 always-visible sibling leaves at the end -> V0 = 5,100 visible nodes.
  let roots : Array[TreeNodeInput[Int32, Int32]] = Array(capacity=2350)
  let even_roots : Array[Int32] = []
  let even_mids : Array[Int32] = []
  let odd_roots : Array[Int32] = []
  let odd_mids : Array[Int32] = []
  let all_keys : Array[Int32] = []
  let mut next_key : Int32 = 1

  for s = 0; s < 250; s = s + 1 {
    let rk = next_key
    next_key += 1
    all_keys.push(rk)
    let is_even = s % 2 == 0
    if is_even {
      even_roots.push(rk)
    } else {
      odd_roots.push(rk)
    }
    let mids : Array[TreeNodeInput[Int32, Int32]] = Array(capacity=2)
    for _m = 0; _m < 2; _m = _m + 1 {
      let mk = next_key
      next_key += 1
      all_keys.push(mk)
      if is_even {
        even_mids.push(mk)
      } else {
        odd_mids.push(mk)
      }
      let leaves : Array[TreeNodeInput[Int32, Int32]] = Array(capacity=10)
      for _l = 0; _l < 10; _l = _l + 1 {
        let lk = next_key
        next_key += 1
        all_keys.push(lk)
        leaves.push(wb_tnode(lk, lk))
      }
      mids.push(wb_tnode(mk, mk, expanded=is_even, children=leaves))
    }
    roots.push(wb_tnode(rk, rk, expanded=is_even, children=mids))
  }
  for _t = 0; _t < 2100; _t = _t + 1 {
    let lk = next_key
    next_key += 1
    all_keys.push(lk)
    roots.push(wb_tnode(lk, lk))
  }

  let proj = TreeProjection::try_new(rt, owner~, roots~).unwrap()
  let v_before = proj.visible_count()
  assert_eq(v_before, 5100)

  // Construct a single batch with M = 125 even_roots + 250 even_mids (nested collapses)
  // + 125 odd_roots + 250 odd_mids (nested expands) = 750 patches in reverse/interleaved order!
  let patches : Array[@delta.SetPatch[Int32]] = []
  for i = even_mids.length() - 1; i >= 0; i = i - 1 {
    patches.push(@delta.SetPatch::Delete(even_mids[i]))
  }
  for i = even_roots.length() - 1; i >= 0; i = i - 1 {
    patches.push(@delta.SetPatch::Delete(even_roots[i]))
  }
  for i = odd_mids.length() - 1; i >= 0; i = i - 1 {
    patches.push(@delta.SetPatch::Add(odd_mids[i]))
  }
  for i = odd_roots.length() - 1; i >= 0; i = i - 1 {
    patches.push(@delta.SetPatch::Add(odd_roots[i]))
  }

  let steps_before = proj.index_relabel_steps
  assert_eq(proj.apply_expanded_patches(patches), Ok(()))
  let steps_in_batch = proj.index_relabel_steps - steps_before
  assert_true(steps_in_batch <= 2 * v_before)

  // Verify exact post-batch visibility & indices against from-root DFS oracle.
  assert_eq(proj.visible_count(), 5100)
  wb_assert_full_tree_consistency(proj, all_keys)

  // Second batch: query after full sync must incur 0 relabel steps.
  let vis_after = proj.visible_keys()
  let steps_after_sync = proj.index_relabel_steps
  for i = 0; i < vis_after.length(); i = i + 1 {
    assert_eq(proj.visible_index_of(vis_after[i]), Some(i))
  }
  assert_eq(proj.index_relabel_steps - steps_after_sync, 0)

  // Third batch starting from a DIRTY index cache (after collapsing the first expanded root):
  // total relabel steps in batch must still stay <= 2 * V_before_dirty_batch!
  assert_eq(proj.collapse(odd_roots[0]), Ok(true))
  let v_dirty = proj.visible_count()
  let steps_before_dirty_batch = proj.index_relabel_steps
  let reverse_patches : Array[@delta.SetPatch[Int32]] = []
  for i = 0; i < odd_roots.length(); i = i + 1 {
    reverse_patches.push(@delta.SetPatch::Delete(odd_roots[i]))
  }
  for i = 0; i < even_roots.length(); i = i + 1 {
    reverse_patches.push(@delta.SetPatch::Add(even_roots[i]))
  }
  assert_eq(proj.apply_expanded_patches(reverse_patches), Ok(()))
  let dirty_batch_steps = proj.index_relabel_steps - steps_before_dirty_batch
  assert_true(dirty_batch_steps <= 2 * v_dirty)
  wb_assert_full_tree_consistency(proj, all_keys)

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P1-3 [C-02 / N-03]: re-entrant mutation inside collapse on_cleanup stays safe and consistent" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  let roots = [
    wb_tnode(1, 1, expanded=true, children=[wb_tnode(11, 11)]),
    wb_tnode(2, 2, expanded=true, children=[wb_tnode(21, 21), wb_tnode(22, 22)]),
    wb_tnode(3, 3, expanded=true, children=[wb_tnode(31, 31)]),
    wb_tnode(4, 4),
  ]
  let proj = TreeProjection::try_new(rt, owner~, roots~).unwrap()

  // Attach an on_cleanup to node 11's scope that re-entrantly inserts a new root at index 0
  // while apply_expanded_patches is in the middle of its Collapse pass!
  let mut reentrant_ran = false
  let vis11 = proj.visible_entries.get(11).unwrap()
  vis11.scope.on_cleanup(fn() {
    reentrant_ran = true
    ignore(proj.insert_subtree(index=0, wb_tnode(99, 99)))
  })

  assert_eq(
    proj.apply_expanded_patches([
      @delta.SetPatch::Delete(1),
      @delta.SetPatch::Delete(2),
      @delta.SetPatch::Delete(3),
    ]),
    Ok(()),
  )
  assert_true(reentrant_ran)
  assert_eq(proj.visible_keys(), [99, 1, 2, 3, 4])
  wb_assert_full_tree_consistency(proj, [99, 1, 11, 2, 21, 22, 3, 31, 4])

  // Also test re-entrant parent disposal during collapse cleanup inside apply_expanded_patches.
  let owner2 = rt.create_scope()
  let proj2 = TreeProjection::try_new(rt, owner=owner2, roots=[
    wb_tnode(1, 1, expanded=true, children=[wb_tnode(11, 11)]),
    wb_tnode(2, 2, expanded=true, children=[wb_tnode(21, 21)]),
  ]).unwrap()
  proj2.visible_entries.get(11).unwrap().scope.on_cleanup(fn() {
    owner2.dispose()
  })
  assert_eq(
    proj2.apply_expanded_patches([
      @delta.SetPatch::Delete(1),
      @delta.SetPatch::Delete(2),
    ]),
    Err(ParentScopeDisposed),
  )
  assert_false(proj2.is_alive())
  assert_true(proj2.diagnostics().is_clean())

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P1-3 [C-02 / R-02]: deterministic randomized interleaving of all topology ops matches DFS oracle" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let rng : Ref[UInt32] = { val: 0x51A7_BEEFU, }

  let roots = [
    wb_tnode(1, 10, expanded=true, children=[
      wb_tnode(2, 20, expanded=false, children=[wb_tnode(3, 30)]),
      wb_tnode(4, 40, expanded=true, children=[wb_tnode(5, 50)]),
    ]),
    wb_tnode(6, 60, expanded=false, children=[
      wb_tnode(7, 70, expanded=true, children=[wb_tnode(8, 80)]),
    ]),
    wb_tnode(9, 90),
  ]
  let proj = TreeProjection::try_new(rt, owner~, roots~).unwrap()
  let known : Array[Int32] = [1, 2, 3, 4, 5, 6, 7, 8, 9]
  let mut next_key : Int32 = 10

  wb_assert_full_tree_consistency(proj, known)

  for step = 0; step < 180; step = step + 1 {
    let op = wb_rand_int(rng, 8)
    let live_keys : Array[Int32] = []
    for i = 0; i < known.length(); i = i + 1 {
      if proj.contains_key(known[i]) {
        live_keys.push(known[i])
      }
    }
    if op == 0 && !live_keys.is_empty() {
      // expand
      let k = live_keys[wb_rand_int(rng, live_keys.length())]
      assert_true(proj.expand(k) is Ok(_))
    } else if op == 1 && !live_keys.is_empty() {
      // collapse
      let k = live_keys[wb_rand_int(rng, live_keys.length())]
      assert_true(proj.collapse(k) is Ok(_))
    } else if op == 2 && !live_keys.is_empty() {
      // toggle
      let k = live_keys[wb_rand_int(rng, live_keys.length())]
      assert_true(proj.toggle(k) is Ok(_))
    } else if op == 3 && live_keys.length() >= 3 {
      // apply_expanded_patches multi-node mixed batch
      let batch_len = 2 + wb_rand_int(rng, 5)
      let patches : Array[@delta.SetPatch[Int32]] = []
      for _b = 0; _b < batch_len; _b = _b + 1 {
        let k = live_keys[wb_rand_int(rng, live_keys.length())]
        if wb_rand_int(rng, 2) == 0 {
          patches.push(@delta.SetPatch::Add(k))
        } else {
          patches.push(@delta.SetPatch::Delete(k))
        }
      }
      assert_eq(proj.apply_expanded_patches(patches), Ok(()))
    } else if op == 4 && live_keys.length() < 60 {
      // insert_subtree (at root or under existing node, with 0..2 children)
      let k0 = next_key
      next_key += 1
      known.push(k0)
      let child_cnt = wb_rand_int(rng, 3)
      let kids : Array[TreeNodeInput[Int32, Int32]] = []
      for _c = 0; _c < child_cnt; _c = _c + 1 {
        let ck = next_key
        next_key += 1
        known.push(ck)
        kids.push(wb_tnode(ck, ck * 10))
      }
      let exp0 = wb_rand_int(rng, 2) == 0
      let node = wb_tnode(k0, k0 * 10, expanded=exp0, children=kids)
      if live_keys.is_empty() || wb_rand_int(rng, 3) == 0 {
        let idx = wb_rand_int(rng, proj.root_keys.length() + 1)
        assert_eq(proj.insert_subtree(index=idx, node), Ok(()))
      } else {
        let pk = live_keys[wb_rand_int(rng, live_keys.length())]
        let sib_len = proj.node_snapshot(pk).unwrap().child_count
        let idx = wb_rand_int(rng, sib_len + 1)
        assert_eq(proj.insert_subtree(parent=pk, index=idx, node), Ok(()))
      }
    } else if op == 5 && live_keys.length() > 4 {
      // remove_subtree
      let k = live_keys[wb_rand_int(rng, live_keys.length())]
      assert_true(proj.remove_subtree(k) is Ok(_))
    } else if op == 6 && !live_keys.is_empty() {
      // update_data
      let k = live_keys[wb_rand_int(rng, live_keys.length())]
      assert_eq(proj.update_data(k, step), Ok(()))
    } else if op == 7 && live_keys.length() < 60 {
      // insert_subtree_with_accessor
      let k0 = next_key
      next_key += 1
      known.push(k0)
      let k1 = next_key
      next_key += 1
      known.push(k1)
      let exp0 = wb_rand_int(rng, 2) == 0
      if live_keys.is_empty() || wb_rand_int(rng, 3) == 0 {
        let idx = wb_rand_int(rng, proj.root_keys.length() + 1)
        assert_eq(
          proj.insert_subtree_with_accessor(
            index=idx,
            k0,
            key_of=fn(x) { x },
            children_of=fn(x) { if x == k0 { [k1] } else { [] } },
            is_expanded=fn(x) { x == k0 && exp0 },
          ),
          Ok(()),
        )
      } else {
        let pk = live_keys[wb_rand_int(rng, live_keys.length())]
        let sib_len = proj.node_snapshot(pk).unwrap().child_count
        let idx = wb_rand_int(rng, sib_len + 1)
        assert_eq(
          proj.insert_subtree_with_accessor(
            parent=pk,
            index=idx,
            k0,
            key_of=fn(x) { x },
            children_of=fn(x) { if x == k0 { [k1] } else { [] } },
            is_expanded=fn(x) { x == k0 && exp0 },
          ),
          Ok(()),
        )
      }
    }

    wb_assert_full_tree_consistency(proj, known)
  }

  // Also verify try_new_with_accessor initializes visible_index cache synced (0 relabels on query).
  let acc_proj = TreeProjection::try_new_with_accessor(
    rt,
    owner~,
    roots=[1, 2],
    key_of=fn(x) { x },
    children_of=fn(x) {
      if x == 1 {
        [10, 11]
      } else if x == 2 {
        [20]
      } else {
        []
      }
    },
    is_expanded=fn(x) { x == 1 },
  ).unwrap()
  let acc_steps = acc_proj.index_relabel_steps
  wb_assert_full_tree_consistency(acc_proj, [1, 10, 11, 2, 20])
  assert_eq(acc_proj.index_relabel_steps - acc_steps, 0)
  acc_proj.dispose()

  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
