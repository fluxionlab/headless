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

///|
test "M-02.1 [C-02]: pure imperative ops trigger 0 redundant apply_expanded_patches under sync, rt.batch, and QueueScheduler" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. Direct & outer rt.batch with internal expanded_set
  let proj = TreeProjection::try_new(rt, owner~, roots=[
    wb_tnode(1, 10, expanded=false, children=[
      wb_tnode(2, 20, expanded=true, children=[wb_tnode(3, 30)]),
    ]),
    wb_tnode(4, 40, expanded=true, children=[wb_tnode(5, 50)]),
  ]).unwrap()
  assert_eq(proj.expanded_patch_apply_runs, 0)

  assert_eq(proj.expand(1), Ok(true))
  assert_eq(proj.collapse(1), Ok(true))
  assert_eq(proj.toggle(4), Ok(false))
  assert_eq(proj.set_expanded(4, true), Ok(true))
  assert_eq(
    proj.insert_subtree(
      wb_tnode(6, 60, expanded=true, children=[
        wb_tnode(7, 70, expanded=true, children=[wb_tnode(8, 80)]),
      ]),
    ),
    Ok(()),
  )
  assert_eq(proj.remove_subtree(6), Ok(3))
  assert_eq(
    proj.insert_subtree_with_accessor(
      60,
      key_of=fn(x) { x },
      children_of=fn(x) { if x == 60 { [61] } else { [] } },
      is_expanded=fn(x) { x == 60 },
    ),
    Ok(()),
  )
  assert_eq(proj.remove_subtree(60), Ok(2))
  assert_eq(proj.expanded_patch_apply_runs, 0)
  assert_true(proj.expanded_filter.self_emitted.is_empty())

  // Pre-seed internal expanded_set with a future key (pure external), then insert_subtree
  // with expanded=true for that key: emit_add must not queue a phantom SelfAdd.
  proj.expanded_keys().add(77)
  let runs_after_ext = proj.expanded_patch_apply_runs
  assert_eq(
    proj.insert_subtree(wb_tnode(77, 770, expanded=true, children=[])),
    Ok(()),
  )
  assert_eq(proj.expanded_patch_apply_runs, runs_after_ext)
  assert_true(proj.expanded_filter.self_emitted.is_empty())
  assert_eq(proj.remove_subtree(77), Ok(1))
  assert_eq(proj.expanded_patch_apply_runs, runs_after_ext)
  assert_true(proj.expanded_filter.self_emitted.is_empty())

  // Outer nested rt.batch with repeated imperative mutations
  let runs_before_batch = proj.expanded_patch_apply_runs
  let batch_ok : Ref[Bool] = Ref(true)
  rt.batch(fn() {
    if proj.expand(1) != Ok(true) {
      batch_ok.val = false
    }
    if proj.collapse(1) != Ok(true) {
      batch_ok.val = false
    }
    if proj.expand(1) != Ok(true) {
      batch_ok.val = false
    }
    if proj.toggle(4) != Ok(false) {
      batch_ok.val = false
    }
    if proj.insert_subtree(
        wb_tnode(9, 90, expanded=true, children=[wb_tnode(10, 100)]),
      ) !=
      Ok(()) {
      batch_ok.val = false
    }
    if proj.remove_subtree(9) != Ok(2) {
      batch_ok.val = false
    }
  })
  assert_true(batch_ok.val)
  assert_eq(proj.expanded_patch_apply_runs, runs_before_batch)
  assert_true(proj.expanded_filter.self_emitted.is_empty())

  // 2. QueueScheduler delayed flush with both internal and external expanded_set
  let queue = @delta.QueueScheduler::new()
  let q_proj = TreeProjection::try_new(
    rt,
    owner~,
    roots=[
      wb_tnode(1, 10, expanded=false, children=[wb_tnode(2, 20)]),
      wb_tnode(3, 30, expanded=true, children=[wb_tnode(4, 40)]),
    ],
    scheduler=queue,
  ).unwrap()
  assert_eq(q_proj.expand(1), Ok(true))
  assert_eq(q_proj.collapse(3), Ok(true))
  assert_eq(q_proj.toggle(1), Ok(false))
  assert_eq(
    q_proj.insert_subtree(
      wb_tnode(5, 50, expanded=true, children=[wb_tnode(6, 60)]),
    ),
    Ok(()),
  )
  assert_eq(q_proj.remove_subtree(5), Ok(2))
  assert_eq(
    q_proj.insert_subtree_with_accessor(
      15,
      key_of=fn(x) { x },
      children_of=fn(x) { if x == 15 { [16] } else { [] } },
      is_expanded=fn(x) { x == 15 },
    ),
    Ok(()),
  )
  assert_eq(q_proj.remove_subtree(15), Ok(2))
  assert_true(!q_proj.expanded_filter.self_emitted.is_empty())
  queue.flush()
  assert_eq(q_proj.expanded_patch_apply_runs, 0)
  assert_true(q_proj.expanded_filter.self_emitted.is_empty())

  let ext_set = owner.with_scope(() => @delta.rx_set(rt, [3]))
  let q_ext_proj = TreeProjection::try_new(
    rt,
    owner~,
    roots=[
      wb_tnode(1, 10, expanded=false, children=[wb_tnode(2, 20)]),
      wb_tnode(3, 30, expanded=false, children=[wb_tnode(4, 40)]),
    ],
    expanded_keys=ext_set,
    scheduler=queue,
  ).unwrap()
  assert_eq(q_ext_proj.expand(1), Ok(true))
  assert_eq(q_ext_proj.collapse(3), Ok(true))
  assert_eq(q_ext_proj.set_expanded(1, false), Ok(true))
  assert_eq(q_ext_proj.set_expanded(3, true), Ok(true))
  queue.flush()
  assert_eq(q_ext_proj.expanded_patch_apply_runs, 0)
  assert_true(q_ext_proj.expanded_filter.self_emitted.is_empty())

  q_ext_proj.dispose()
  q_proj.dispose()
  proj.dispose()
  owner.dispose()
  assert_true(proj.diagnostics().is_clean())
  assert_true(q_proj.diagnostics().is_clean())
  assert_true(q_ext_proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [C-02 / N-02]: shared SelfExpandedPatchFilter handles SelfReplace unordered sets, no-op clear/replace, and mismatch fallback" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let queue = @delta.QueueScheduler::new()
  let set = owner.with_scope(() => @delta.rx_set(rt, [1, 2, 3]))
  let filter : SelfExpandedPatchFilter[Int32] = SelfExpandedPatchFilter::new()
  let delivered : Array[Array[@delta.SetPatch[Int32]]] = []
  let state : Map[Int32, Bool] = Map([(1, true), (2, true), (3, true), (4, false), (5, false)])

  let sub = owner.with_scope(fn() {
    set.on_change(scheduler=queue, fn(patches) {
      match filter.filter_incoming(patches, fn(k) { state.get(k) }) {
        Some(eff) => delivered.push(eff)
        None => ()
      }
    })
  })

  // Unordered set comparison helper unit checks (same order, permuted, duplicates, length mismatch).
  assert_true(key_arrays_equal_as_set([1, 2, 3], [3, 1, 2]))
  assert_false(key_arrays_equal_as_set([1, 2], [1, 1]))
  assert_false(key_arrays_equal_as_set([1, 2], [1, 2, 3]))
  assert_true(
    self_patch_matches_incoming(
      SelfReplace(added=[4, 5], deleted=[1, 2]),
      @delta.SetPatch::Replace(added=[5, 4], deleted=[2, 1]),
    ),
  )
  assert_false(
    self_patch_matches_incoming(
      SelfReplace(added=[4, 5], deleted=[1, 2]),
      @delta.SetPatch::Replace(added=[4, 6], deleted=[2, 1]),
    ),
  )

  // No-op replace (identical set with duplicates & different order) must queue 0 self_emitted.
  filter.emit_batch(set, replace_with=[3, 1, 2, 1], has_active_sub=sub.is_alive())
  assert_true(filter.self_emitted.is_empty())
  queue.flush()
  assert_eq(delivered.length(), 0)

  // Effective replace: {1, 2, 3} -> {2, 4, 5} (deleted={1,3}, added={4,5}).
  state.set(1, false)
  state.set(3, false)
  state.set(4, true)
  state.set(5, true)
  filter.emit_batch(set, replace_with=[5, 2, 4, 4], has_active_sub=sub.is_alive())
  assert_eq(filter.self_emitted.length(), 1)
  queue.flush()
  assert_eq(delivered.length(), 0)
  assert_true(filter.self_emitted.is_empty())

  // Effective clear: {2, 4, 5} -> {}.
  state.set(2, false)
  state.set(4, false)
  state.set(5, false)
  filter.emit_batch(set, replace_with=[], has_active_sub=sub.is_alive())
  assert_eq(filter.self_emitted.length(), 1)
  queue.flush()
  assert_eq(delivered.length(), 0)
  assert_true(filter.self_emitted.is_empty())

  // No-op clear on empty set must queue 0 self_emitted.
  filter.emit_batch(set, replace_with=[], has_active_sub=sub.is_alive())
  assert_true(filter.self_emitted.is_empty())

  // Simulated stale self_emitted with same length but different key falls back to net diff and heals.
  filter.self_emitted.push(SelfAdd(1))
  set.add(4)
  queue.flush()
  assert_eq(delivered.length(), 1)
  assert_eq(delivered[0], [@delta.SetPatch::Add(4)])
  assert_true(filter.self_emitted.is_empty())

  sub.dispose()
  owner.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [C-02 / R-03 / B-01]: B-01 counterexamples, manual apply_expanded_patches isolation, and disposal with pending self_emitted" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. Standard B-01 under QueueScheduler:
  //    proj.expand(1) -> ext.delete(1) -> proj.collapse(1) -> ext.add(1) -> flush
  let queue = @delta.QueueScheduler::new()
  let ext_set = owner.with_scope(() => @delta.rx_set_empty(rt))
  let proj = TreeProjection::try_new(
    rt,
    owner~,
    roots=[
      wb_tnode(1, 10, expanded=false, children=[wb_tnode(11, 110)]),
      wb_tnode(2, 20, expanded=false, children=[wb_tnode(21, 210)]),
      wb_tnode(3, 30, expanded=false, children=[wb_tnode(31, 310)]),
    ],
    expanded_keys=ext_set,
    scheduler=queue,
  ).unwrap()

  assert_eq(proj.expand(1), Ok(true))
  ext_set.delete(1)
  assert_eq(proj.collapse(1), Ok(true))
  ext_set.add(1)
  queue.flush()
  assert_true(proj.is_expanded(1))
  assert_true(ext_set.peek_has(1))
  assert_eq(proj.visible_keys(), [1, 11, 2, 3])
  assert_true(proj.expanded_filter.self_emitted.is_empty())
  wb_assert_full_tree_consistency(proj, [1, 11, 2, 21, 3, 31])

  // 2. Reversed B-01 under QueueScheduler (starting expanded):
  //    proj.collapse(1) -> ext.add(1) -> proj.expand(1) -> ext.delete(1) -> flush
  assert_eq(proj.collapse(1), Ok(true))
  ext_set.add(1)
  assert_eq(proj.expand(1), Ok(true))
  ext_set.delete(1)
  queue.flush()
  assert_false(proj.is_expanded(1))
  assert_false(ext_set.peek_has(1))
  assert_eq(proj.visible_keys(), [1, 2, 3])
  assert_true(proj.expanded_filter.self_emitted.is_empty())
  wb_assert_full_tree_consistency(proj, [1, 11, 2, 21, 3, 31])

  // 3. B-01 variant with manual apply_expanded_patches([Delete(1)]) in step 3:
  assert_eq(proj.expand(1), Ok(true))
  ext_set.delete(1)
  assert_eq(proj.apply_expanded_patches([@delta.SetPatch::Delete(1)]), Ok(()))
  ext_set.add(1)
  queue.flush()
  assert_true(proj.is_expanded(1))
  assert_true(ext_set.peek_has(1))
  assert_eq(proj.visible_keys(), [1, 11, 2, 3])
  wb_assert_full_tree_consistency(proj, [1, 11, 2, 21, 3, 31])

  // 4. B-01 under synchronous outer rt.batch (no QueueScheduler):
  let sync_ext = owner.with_scope(() => @delta.rx_set_empty(rt))
  let sync_proj = TreeProjection::try_new(
    rt,
    owner~,
    roots=[
      wb_tnode(1, 10, expanded=false, children=[wb_tnode(11, 110)]),
      wb_tnode(2, 20, expanded=false, children=[wb_tnode(21, 210)]),
    ],
    expanded_keys=sync_ext,
  ).unwrap()
  rt.batch(fn() {
    ignore(sync_proj.expand(1))
    sync_ext.delete(1)
    ignore(sync_proj.collapse(1))
    sync_ext.add(1)
  })
  assert_true(sync_proj.is_expanded(1))
  assert_true(sync_ext.peek_has(1))
  assert_eq(sync_proj.visible_keys(), [1, 11, 2])
  wb_assert_full_tree_consistency(sync_proj, [1, 11, 2, 21])

  // External delete then imperative expand (already expanded) inside rt.batch -> 0 apply runs!
  let runs_before_noop_mix = sync_proj.expanded_patch_apply_runs
  rt.batch(fn() {
    sync_ext.delete(1)
    ignore(sync_proj.expand(1))
  })
  assert_eq(sync_proj.expanded_patch_apply_runs, runs_before_noop_mix)
  assert_true(sync_proj.is_expanded(1))
  assert_true(sync_ext.peek_has(1))

  // External add then imperative collapse (already collapsed) inside rt.batch -> 0 apply runs!
  rt.batch(fn() {
    sync_ext.add(2)
    ignore(sync_proj.collapse(2))
  })
  assert_eq(sync_proj.expanded_patch_apply_runs, runs_before_noop_mix)
  assert_false(sync_proj.is_expanded(2))
  assert_false(sync_ext.peek_has(2))

  // 5. Public apply_expanded_patches while self_emitted is pending is never filtered,
  //    and subsequent flush still filters the pending self-emitted patch with 0 extra runs.
  let runs0 = proj.expanded_patch_apply_runs
  assert_eq(proj.expand(2), Ok(true))
  assert_eq(proj.expanded_filter.self_emitted.length(), 1)
  assert_eq(
    proj.apply_expanded_patches([
      @delta.SetPatch::Add(3),
      @delta.SetPatch::Delete(1),
    ]),
    Ok(()),
  )
  assert_eq(proj.expanded_patch_apply_runs, runs0 + 1)
  assert_true(proj.is_expanded(3))
  assert_false(proj.is_expanded(1))
  assert_eq(proj.expanded_filter.self_emitted.length(), 1)
  queue.flush()
  // Flushing queued SelfAdd(2) matches expected [SelfAdd(2)] -> 0 extra apply runs!
  assert_eq(proj.expanded_patch_apply_runs, runs0 + 1)
  assert_true(proj.expanded_filter.self_emitted.is_empty())
  assert_true(proj.is_expanded(2))
  assert_true(proj.is_expanded(3))
  assert_false(proj.is_expanded(1))

  // 6. Disposal while self_emitted has pending records (both explicit dispose and parent cascade).
  let ext_d = owner.with_scope(() => @delta.rx_set_empty(rt))
  let q_d = @delta.QueueScheduler::new()
  let proj_explicit = TreeProjection::try_new(
    rt,
    owner~,
    roots=[wb_tnode(1, 10, children=[wb_tnode(2, 20)])],
    expanded_keys=ext_d,
    scheduler=q_d,
  ).unwrap()
  assert_eq(proj_explicit.expand(1), Ok(true))
  assert_eq(proj_explicit.expanded_filter.self_emitted.length(), 1)
  proj_explicit.dispose()
  assert_true(proj_explicit.expanded_filter.self_emitted.is_empty())
  q_d.flush()
  assert_true(proj_explicit.diagnostics().is_clean())

  let cascade_owner = rt.create_scope()
  let proj_cascade = TreeProjection::try_new(
    rt,
    owner=cascade_owner,
    roots=[wb_tnode(1, 10, children=[wb_tnode(2, 20)])],
    expanded_keys=ext_d,
    scheduler=q_d,
  ).unwrap()
  assert_eq(proj_cascade.collapse(1), Ok(true))
  assert_eq(proj_cascade.expanded_filter.self_emitted.length(), 1)
  cascade_owner.dispose()
  assert_true(proj_cascade.expanded_filter.self_emitted.is_empty())
  q_d.flush()
  assert_true(proj_cascade.diagnostics().is_clean())

  sync_proj.dispose()
  proj.dispose()
  owner.dispose()
  assert_true(sync_proj.diagnostics().is_clean())
  assert_true(proj.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 [C-02 / R-03]: randomized mixed imperative + external RxSet interleaving under QueueScheduler and rt.batch matches DFS oracle and expanded_set" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let rng : Ref[UInt32] = { val: 0xC02B_0123U, }

  // Mode 0: QueueScheduler delayed flush; Mode 1: outer rt.batch synchronous flush.
  for mode = 0; mode < 2; mode = mode + 1 {
    let queue = @delta.QueueScheduler::new()
    let ext_set = owner.with_scope(() => @delta.rx_set(rt, [1, 4]))
    let roots = [
      wb_tnode(1, 10, children=[
        wb_tnode(2, 20, children=[wb_tnode(3, 30)]),
        wb_tnode(4, 40, children=[wb_tnode(5, 50)]),
      ]),
      wb_tnode(6, 60, children=[
        wb_tnode(7, 70, children=[wb_tnode(8, 80)]),
      ]),
      wb_tnode(9, 90),
    ]
    let proj = if mode == 0 {
      TreeProjection::try_new(
        rt,
        owner~,
        roots~,
        expanded_keys=ext_set,
        scheduler=queue,
      ).unwrap()
    } else {
      TreeProjection::try_new(rt, owner~, roots~, expanded_keys=ext_set).unwrap()
    }
    let known : Array[Int32] = [1, 2, 3, 4, 5, 6, 7, 8, 9]
    let mut next_key : Int32 = 10

    for wave = 0; wave < 120; wave = wave + 1 {
      let ops_in_wave = 1 + wb_rand_int(rng, 6)
      let run_wave = fn() {
        for _o = 0; _o < ops_in_wave; _o = _o + 1 {
          let live : Array[Int32] = []
          for i = 0; i < known.length(); i = i + 1 {
            if proj.contains_key(known[i]) {
              live.push(known[i])
            }
          }
          let kind = wb_rand_int(rng, 10)
          if kind == 0 && !live.is_empty() {
            let k = live[wb_rand_int(rng, live.length())]
            ignore(proj.expand(k))
          } else if kind == 1 && !live.is_empty() {
            let k = live[wb_rand_int(rng, live.length())]
            ignore(proj.collapse(k))
          } else if kind == 2 && !live.is_empty() {
            let k = live[wb_rand_int(rng, live.length())]
            ignore(proj.toggle(k))
          } else if kind == 3 && !live.is_empty() {
            let k = live[wb_rand_int(rng, live.length())]
            ext_set.add(k)
          } else if kind == 4 && !live.is_empty() {
            let k = live[wb_rand_int(rng, live.length())]
            ext_set.delete(k)
          } else if kind == 5 && !live.is_empty() {
            // External replace including an unknown phantom key
            let target_keys : Array[Int32] = []
            let count = wb_rand_int(rng, 5)
            for _c = 0; _c < count; _c = _c + 1 {
              target_keys.push(live[wb_rand_int(rng, live.length())])
            }
            if wb_rand_int(rng, 2) == 0 {
              target_keys.push(999999)
            }
            ext_set.replace(target_keys)
          } else if kind == 6 {
            ext_set.clear()
          } else if kind == 7 && live.length() < 35 {
            let k0 = next_key
            next_key += 1
            known.push(k0)
            let k1 = next_key
            next_key += 1
            known.push(k1)
            let node = wb_tnode(k0, k0 * 10, expanded=true, children=[
              wb_tnode(k1, k1 * 10),
            ])
            if live.is_empty() || wb_rand_int(rng, 3) == 0 {
              ignore(proj.insert_subtree(node))
            } else {
              let pk = live[wb_rand_int(rng, live.length())]
              ignore(proj.insert_subtree(parent=pk, node))
            }
          } else if kind == 8 && live.length() > 4 {
            let k = live[wb_rand_int(rng, live.length())]
            ignore(proj.remove_subtree(k))
          } else if kind == 9 {
            // Unknown key add/delete on external set
            if wb_rand_int(rng, 2) == 0 {
              ext_set.add(888888)
            } else {
              ext_set.delete(888888)
            }
          }
        }
      }
      if mode == 0 {
        run_wave()
        queue.flush()
      } else {
        rt.batch(run_wave)
      }

      // After flush, every live node's expanded state must match ext_set.peek_has
      // and full visible DFS projection must match authoritative nodes.
      assert_true(proj.expanded_filter.self_emitted.is_empty())
      for i = 0; i < known.length(); i = i + 1 {
        let k = known[i]
        if proj.contains_key(k) {
          assert_eq(proj.is_expanded(k), ext_set.peek_has(k))
        }
      }
      wb_assert_full_tree_consistency(proj, known)
    }

    proj.dispose()
    assert_true(proj.diagnostics().is_clean())
  }

  // Also run a pure-imperative randomized stress stream under QueueScheduler & rt.batch
  // asserting strictly 0 redundant apply_expanded_patches runs across 100 waves.
  for mode = 0; mode < 2; mode = mode + 1 {
    let queue = @delta.QueueScheduler::new()
    let roots = [
      wb_tnode(1, 10, expanded=true, children=[
        wb_tnode(2, 20, expanded=false, children=[wb_tnode(3, 30)]),
      ]),
      wb_tnode(4, 40, expanded=false, children=[wb_tnode(5, 50)]),
    ]
    let proj = if mode == 0 {
      TreeProjection::try_new(rt, owner~, roots~, scheduler=queue).unwrap()
    } else {
      TreeProjection::try_new(rt, owner~, roots~).unwrap()
    }
    let known : Array[Int32] = [1, 2, 3, 4, 5]
    let mut next_key : Int32 = 10
    for _wave = 0; _wave < 100; _wave = _wave + 1 {
      let run_pure = fn() {
        for _o = 0; _o < 4; _o = _o + 1 {
          let live : Array[Int32] = []
          for i = 0; i < known.length(); i = i + 1 {
            if proj.contains_key(known[i]) {
              live.push(known[i])
            }
          }
          let op = wb_rand_int(rng, 5)
          if op == 0 && !live.is_empty() {
            ignore(proj.expand(live[wb_rand_int(rng, live.length())]))
          } else if op == 1 && !live.is_empty() {
            ignore(proj.collapse(live[wb_rand_int(rng, live.length())]))
          } else if op == 2 && !live.is_empty() {
            ignore(proj.toggle(live[wb_rand_int(rng, live.length())]))
          } else if op == 3 && live.length() < 30 {
            let k0 = next_key
            next_key += 1
            known.push(k0)
            let k1 = next_key
            next_key += 1
            known.push(k1)
            let exp0 = wb_rand_int(rng, 2) == 0
            ignore(
              proj.insert_subtree(
                wb_tnode(k0, k0, expanded=exp0, children=[wb_tnode(k1, k1)]),
              ),
            )
          } else if op == 4 && live.length() > 3 {
            ignore(proj.remove_subtree(live[wb_rand_int(rng, live.length())]))
          }
        }
      }
      if mode == 0 {
        run_pure()
        queue.flush()
      } else {
        rt.batch(run_pure)
      }
      assert_eq(proj.expanded_patch_apply_runs, 0)
      assert_true(proj.expanded_filter.self_emitted.is_empty())
      wb_assert_full_tree_consistency(proj, known)
    }
    proj.dispose()
    assert_true(proj.diagnostics().is_clean())
  }

  owner.dispose()
  assert_true(rt.diagnostics().is_clean())
}
