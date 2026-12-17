///|
priv struct LcgRng {
  mut state : UInt32
}

///|
fn LcgRng::new(seed : UInt32) -> LcgRng {
  { state: seed, }
}

///|
fn LcgRng::next_u32(self : LcgRng) -> UInt32 {
  self.state = self.state * 1664525U + 1013904223U
  self.state
}

///|
fn LcgRng::next_int(self : LcgRng, bound : Int32) -> Int32 {
  if bound <= 1 {
    return 0
  }
  let v = (self.next_u32() >> 8).reinterpret_as_int()
  let m = v % bound
  if m < 0 {
    m + bound
  } else {
    m
  }
}

///|
priv struct NaiveRefModel {
  mut keys : Array[String]
  mut items : Array[TestRow]
  scope_ids : Map[String, @delta.ScopeId]
  generations : Map[String, Int32]
  expected_cleanups : Map[String, Int32]
}

///|
fn NaiveRefModel::new(initial : Array[TestRow]) -> NaiveRefModel {
  let keys : Array[String] = Array(capacity=initial.length())
  let items : Array[TestRow] = Array(capacity=initial.length())
  for i = 0; i < initial.length(); i = i + 1 {
    keys.push(initial[i].id)
    items.push(initial[i])
  }
  {
    keys,
    items,
    scope_ids: Map([]),
    generations: Map([]),
    expected_cleanups: Map([]),
  }
}

///|
/// Completely independent naive array simulator for `Array[@delta.ListPatch[TestRow]]`.
/// Does not reuse `KeyedReconciler` logic: clones arrays, checks every bound
/// and bijection from scratch, and validates full-array key uniqueness at batch end.
fn naive_simulate_batch(
  cur_keys : Array[String],
  cur_items : Array[TestRow],
  patches : Array[@delta.ListPatch[TestRow]],
) -> Result[(Array[String], Array[TestRow]), Unit] {
  let mut keys = cur_keys.copy()
  let mut items = cur_items.copy()
  for p_idx = 0; p_idx < patches.length(); p_idx = p_idx + 1 {
    let cur_len = keys.length()
    match patches[p_idx] {
      Splice(start~, delete_count~, deleted=_, inserted~) => {
        if start < 0 ||
          start > cur_len ||
          delete_count < 0 ||
          delete_count > cur_len - start {
          return Err(())
        }
        let next_keys : Array[String] = []
        let next_items : Array[TestRow] = []
        for i = 0; i < start; i = i + 1 {
          next_keys.push(keys[i])
          next_items.push(items[i])
        }
        for i = 0; i < inserted.length(); i = i + 1 {
          next_keys.push(inserted[i].id)
          next_items.push(inserted[i])
        }
        for i = start + delete_count; i < cur_len; i = i + 1 {
          next_keys.push(keys[i])
          next_items.push(items[i])
        }
        keys = next_keys
        items = next_items
      }
      SetAt(index~, old_value=_, new_value~) => {
        if index < 0 || index >= cur_len {
          return Err(())
        }
        keys[index] = new_value.id
        items[index] = new_value
      }
      Reorder(info) => {
        // Independent validation using explicit move table + canonical range checks
        if info.moved_count < 0 {
          return Err(())
        }
        match (info.kind, info.start, info.new_start, info.limit) {
          (Reposition | Swap, Some(s), Some(ns), Some(lim)) => {
            if lim < 0 || s < 0 || ns < 0 || s > cur_len || ns > cur_len {
              return Err(())
            }
            if lim > 0 {
              if s >= cur_len ||
                lim > cur_len - s ||
                ns >= cur_len ||
                lim > cur_len - ns {
                return Err(())
              }
              if info.kind == Swap && s != ns && lim > 1 {
                let d = if s > ns { s - ns } else { ns - s }
                if d < lim {
                  return Err(())
                }
              }
            }
          }
          _ => ()
        }
        if info.is_permutation() && info.permutation_length() > cur_len {
          return Err(())
        }
        let moves = info.moves()
        let src_seen : Map[Int32, Unit] = Map([])
        let dst_seen : Map[Int32, Unit] = Map([])
        for i = 0; i < moves.length(); i = i + 1 {
          let (o, n) = moves[i]
          if o < 0 || o >= cur_len || n < 0 || n >= cur_len {
            return Err(())
          }
          if src_seen.contains(o) || dst_seen.contains(n) {
            return Err(())
          }
          src_seen.set(o, ())
          dst_seen.set(n, ())
        }
        for i = 0; i < moves.length(); i = i + 1 {
          let (_, n) = moves[i]
          if !src_seen.contains(n) {
            return Err(())
          }
        }
        let next_keys = keys.copy()
        let next_items = items.copy()
        for i = 0; i < moves.length(); i = i + 1 {
          let (o, n) = moves[i]
          next_keys[n] = keys[o]
          next_items[n] = items[o]
        }
        keys = next_keys
        items = next_items
      }
      ReplaceAll(old_items=_, new_items~) => {
        let next_keys : Array[String] = Array(capacity=new_items.length())
        let next_items : Array[TestRow] = Array(capacity=new_items.length())
        for i = 0; i < new_items.length(); i = i + 1 {
          next_keys.push(new_items[i].id)
          next_items.push(new_items[i])
        }
        keys = next_keys
        items = next_items
      }
      Clear(deleted=_) => {
        keys = []
        items = []
      }
    }
  }
  let uniq : Map[String, Unit] = Map([])
  for i = 0; i < keys.length(); i = i + 1 {
    if uniq.contains(keys[i]) {
      return Err(())
    }
    uniq.set(keys[i], ())
  }
  Ok((keys, items))
}

///|
test "M-01.2 [G2]: Clear/ReplaceAll resurrection and insert-before-delete preserve ScopeId & generation" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [
      row("a", "A0"),
      row("b", "B0"),
      row("c", "C0"),
      row("d", "D0"),
    ])
  })
  let mount_count : Map[String, Int32] = Map([])
  let unmount_count : Map[String, Int32] = Map([])
  let cleanup_count : Map[String, Int32] = Map([])
  let updates : Array[(String, String, Int32)] = []
  let moves : Array[(String, Int32, Int32)] = []
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])

  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    item_eq=row_eq,
    mount=fn(ctx) {
      let k = ctx.key
      mount_count.set(k, mount_count.get(k).unwrap_or(0) + 1)
      item_atoms.set(k, ctx.item)
      index_atoms.set(k, ctx.index)
      ctx.scope.on_cleanup(fn() {
        cleanup_count.set(k, cleanup_count.get(k).unwrap_or(0) + 1)
      })
    },
    on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
    on_move=fn(k, old_idx, new_idx) { moves.push((k, old_idx, new_idx)) },
    on_unmount=fn(k, _) {
      unmount_count.set(k, unmount_count.get(k).unwrap_or(0) + 1)
    },
  ).unwrap()

  let sid_a = rec.entry("a").unwrap().scope_id
  let gen_a = rec.entry("a").unwrap().generation
  let sid_c = rec.entry("c").unwrap().scope_id
  let gen_c = rec.entry("c").unwrap().generation

  // 1. Clear followed by re-inserting "c" and "a" + new "e" in the same batch
  let updates_before_clear = updates.length()
  let moves_before_clear = moves.length()
  rt.batch(fn() {
    source.clear()
    source.push(row("c", "C1"))
    source.push(row("a", "A1"))
    source.push(row("e", "E0"))
  })
  assert_eq(rec.keys(), ["c", "a", "e"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("a").unwrap().generation, gen_a)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(rec.entry("c").unwrap().generation, gen_c)
  assert_eq(mount_count.get("a").unwrap_or(0), 1)
  assert_eq(mount_count.get("c").unwrap_or(0), 1)
  assert_eq(unmount_count.get("a").unwrap_or(0), 0)
  assert_eq(unmount_count.get("c").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("a").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("c").unwrap_or(0), 0)
  assert_eq(item_atoms.get("c").unwrap().peek().label, "C1")
  assert_eq(index_atoms.get("c").unwrap().peek(), 0)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A1")
  assert_eq(index_atoms.get("a").unwrap().peek(), 1)
  assert_eq(index_atoms.get("e").unwrap().peek(), 2)
  assert_eq(updates.length(), updates_before_clear + 2)
  assert_eq(moves.length(), moves_before_clear + 2)
  assert_true(!rec.contains_key("b"))
  assert_true(!rec.contains_key("d"))
  assert_eq(unmount_count.get("b").unwrap_or(0), 1)
  assert_eq(cleanup_count.get("b").unwrap_or(0), 1)
  assert_eq(unmount_count.get("d").unwrap_or(0), 1)
  assert_eq(cleanup_count.get("d").unwrap_or(0), 1)

  let sid_e = rec.entry("e").unwrap().scope_id
  let gen_e = rec.entry("e").unwrap().generation

  // 2. ReplaceAll drops "a" and "c", then same-batch Splice resurrects "a" and Swap moves it
  rt.batch(fn() {
    source.replace_data([row("e", "E1"), row("f", "F0")])
    ignore(source.splice(1, 0, inserted=[row("a", "A2")])) // [e, a, f]
    source.swap(0, 2) // [f, a, e]
  })
  assert_eq(rec.keys(), ["f", "a", "e"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("a").unwrap().generation, gen_a)
  assert_eq(rec.entry("e").unwrap().scope_id, sid_e)
  assert_eq(rec.entry("e").unwrap().generation, gen_e)
  assert_eq(mount_count.get("a").unwrap_or(0), 1)
  assert_eq(mount_count.get("e").unwrap_or(0), 1)
  assert_eq(unmount_count.get("a").unwrap_or(0), 0)
  assert_eq(unmount_count.get("e").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("a").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("e").unwrap_or(0), 0)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A2")
  assert_eq(index_atoms.get("a").unwrap().peek(), 1)
  assert_eq(item_atoms.get("e").unwrap().peek().label, "E1")
  assert_eq(index_atoms.get("e").unwrap().peek(), 2)
  assert_true(!rec.contains_key("c"))
  assert_eq(unmount_count.get("c").unwrap_or(0), 1)
  assert_eq(cleanup_count.get("c").unwrap_or(0), 1)

  let sid_f = rec.entry("f").unwrap().scope_id
  let gen_f = rec.entry("f").unwrap().generation

  // 3. Insert-before-delete: push new "f" at tail, then delete old "f" at index 0
  rt.batch(fn() {
    source.push(row("f", "F1")) // [f(F0), a(A2), e(E1), f(F1)]
    ignore(source.splice(0, 1, inserted=[])) // [a(A2), e(E1), f(F1)]
  })
  assert_eq(rec.keys(), ["a", "e", "f"])
  assert_eq(rec.entry("f").unwrap().scope_id, sid_f)
  assert_eq(rec.entry("f").unwrap().generation, gen_f)
  assert_eq(mount_count.get("f").unwrap_or(0), 1)
  assert_eq(unmount_count.get("f").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("f").unwrap_or(0), 0)
  assert_eq(item_atoms.get("f").unwrap().peek().label, "F1")
  assert_eq(index_atoms.get("f").unwrap().peek(), 2)

  // 4. Insert-before-replace: insert new "e" at head, then SetAt old "e" slot to fresh "g"
  rt.batch(fn() {
    ignore(source.splice(0, 0, inserted=[row("e", "E2")])) // [e(E2), a(A2), e(E1), f(F1)]
    source.set(2, row("g", "G0")) // [e(E2), a(A2), g(G0), f(F1)]
  })
  assert_eq(rec.keys(), ["e", "a", "g", "f"])
  assert_eq(rec.entry("e").unwrap().scope_id, sid_e)
  assert_eq(rec.entry("e").unwrap().generation, gen_e)
  assert_eq(mount_count.get("e").unwrap_or(0), 1)
  assert_eq(unmount_count.get("e").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("e").unwrap_or(0), 0)
  assert_eq(item_atoms.get("e").unwrap().peek().label, "E2")
  assert_eq(index_atoms.get("e").unwrap().peek(), 0)
  assert_eq(mount_count.get("g").unwrap_or(0), 1)
  assert_eq(index_atoms.get("g").unwrap().peek(), 2)

  // 5. Insert temporary duplicate of "a" at head and delete that temporary slot -> zero spurious update/move
  let updates_before = updates.length()
  let moves_before = moves.length()
  rt.batch(fn() {
    ignore(source.splice(0, 0, inserted=[row("a", "TEMP_DUP")]))
    ignore(source.splice(0, 1, inserted=[]))
  })
  assert_eq(rec.keys(), ["e", "a", "g", "f"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A2")
  assert_eq(updates.length(), updates_before)
  assert_eq(moves.length(), moves_before)

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.2 [G4]: QueueScheduler batching and DISPOSING silent interception on real subscription channels" {
  let rt = @delta.Runtime::new()

  // 1. QueueScheduler defers & coalesces multiple mutations until flush(), preserving ScopeIds across waves
  let owner1 = rt.create_scope()
  let src1 = owner1.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
  })
  let q1 = @delta.QueueScheduler::new()
  let mut q1_mounts : Int32 = 0
  let mut q1_unmounts : Int32 = 0
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])
  let rec1 = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=owner1,
    source=src1,
    key_of=fn(r) { r.id },
    item_eq=row_eq,
    scheduler=q1,
    mount=fn(ctx) {
      q1_mounts += 1
      item_atoms.set(ctx.key, ctx.item)
      index_atoms.set(ctx.key, ctx.index)
    },
    on_unmount=fn(_, _) { q1_unmounts += 1 },
  ).unwrap()
  let sid_a = rec1.entry("a").unwrap().scope_id
  let gen_a = rec1.entry("a").unwrap().generation
  let sid_b = rec1.entry("b").unwrap().scope_id
  let sid_c = rec1.entry("c").unwrap().scope_id
  q1_mounts = 0

  // Separate mutations queued without flushing
  ignore(src1.splice(0, 1, inserted=[])) // [b, c]
  src1.set(0, row("b", "B1"))
  rt.batch(fn() {
    src1.push(row("a", "A1")) // [b, c, a]
    src1.push(row("d", "D0")) // [b, c, a, d]
  })
  assert_true(q1.pending_count() > 0)
  assert_eq(rec1.keys(), ["a", "b", "c"])
  assert_eq(q1_mounts, 0)
  assert_eq(q1_unmounts, 0)

  q1.flush()
  assert_eq(q1.pending_count(), 0)
  assert_eq(rec1.keys(), ["b", "c", "a", "d"])
  assert_eq(rec1.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec1.entry("a").unwrap().generation, gen_a)
  assert_eq(rec1.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec1.entry("c").unwrap().scope_id, sid_c)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A1")
  assert_eq(index_atoms.get("a").unwrap().peek(), 2)
  assert_eq(item_atoms.get("b").unwrap().peek().label, "B1")
  assert_eq(index_atoms.get("b").unwrap().peek(), 0)
  assert_eq(index_atoms.get("c").unwrap().peek(), 1)
  assert_eq(index_atoms.get("d").unwrap().peek(), 3)
  assert_eq(q1_mounts, 1)
  assert_eq(q1_unmounts, 0)
  owner1.dispose()
  assert_true(rec1.diagnostics().is_clean())

  // 2. Grandparent DISPOSING with QueueScheduler: pre-queued + sibling-cleanup mutations & flush() cause 0 side effects & 0 Arena allocs
  let src_scope = rt.create_scope()
  let src2 = src_scope.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
  })
  let gp_q = rt.create_scope()
  let parent_q = gp_q.with_scope(() => rt.create_scope())
  let q2 = @delta.QueueScheduler::new()
  let mut q_mounts : Int32 = 0
  let mut q_updates : Int32 = 0
  let mut q_moves : Int32 = 0
  let mut q_unmounts : Int32 = 0
  let mut q_errors : Int32 = 0
  let rec_q = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=parent_q,
    source=src2,
    key_of=fn(r) { r.id },
    scheduler=q2,
    mount=fn(_) { q_mounts += 1 },
    on_update=fn(_, _, _) { q_updates += 1 },
    on_move=fn(_, _, _) { q_moves += 1 },
    on_unmount=fn(_, _) { q_unmounts += 1 },
    on_error=fn(_) { q_errors += 1 },
  ).unwrap()
  let late_sib_q = gp_q.with_scope(() => rt.create_scope())
  // Enqueue a pending mutation before teardown begins
  src2.set(0, row("a", "PENDING_BEFORE_DISPOSE"))
  assert_true(q2.pending_count() > 0)
  q_mounts = 0
  q_updates = 0
  q_moves = 0
  q_unmounts = 0
  q_errors = 0

  let mut parent_q_alive_in_disposing = false
  let mut q_alloc_delta : Int32 = -1
  let mut q_side_effects_in_disposing : Int32 = -1
  late_sib_q.on_cleanup(fn() {
    parent_q_alive_in_disposing = parent_q.is_alive()
    let scopes_before = rt.diagnostics().created_scopes
    src2.push(row("late_q", "LATE"))
    src2.set(1, row("b", "B_LATE"))
    src2.swap(0, 2)
    src2.clear()
    q2.flush()
    q_alloc_delta = rt.diagnostics().created_scopes - scopes_before
    q_side_effects_in_disposing = q_mounts +
      q_updates +
      q_moves +
      q_unmounts +
      q_errors
  })
  gp_q.dispose()
  assert_true(parent_q_alive_in_disposing)
  assert_eq(q_alloc_delta, 0)
  assert_eq(q_side_effects_in_disposing, 0)
  assert_eq(q_mounts, 0)
  assert_eq(q_updates, 0)
  assert_eq(q_moves, 0)
  assert_eq(q_unmounts, 3)
  assert_eq(q_errors, 0)
  assert_true(rec_q.diagnostics().is_clean())

  // 3. Grandparent DISPOSING on synchronous source.on_change channel: sibling-cleanup Splice/SetAt/Reorder/Clear cause 0 side effects & 0 Arena allocs
  let src3 = src_scope.with_scope(() => {
    @delta.rx_list(rt, [row("x", "X0"), row("y", "Y0"), row("z", "Z0")])
  })
  let gp_s = rt.create_scope()
  let parent_s = gp_s.with_scope(() => rt.create_scope())
  let mut s_mounts : Int32 = 0
  let mut s_updates : Int32 = 0
  let mut s_moves : Int32 = 0
  let mut s_unmounts : Int32 = 0
  let mut s_errors : Int32 = 0
  let rec_s = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=parent_s,
    source=src3,
    key_of=fn(r) { r.id },
    mount=fn(_) { s_mounts += 1 },
    on_update=fn(_, _, _) { s_updates += 1 },
    on_move=fn(_, _, _) { s_moves += 1 },
    on_unmount=fn(_, _) { s_unmounts += 1 },
    on_error=fn(_) { s_errors += 1 },
  ).unwrap()
  let late_sib_s = gp_s.with_scope(() => rt.create_scope())
  s_mounts = 0
  s_updates = 0
  s_moves = 0
  s_unmounts = 0
  s_errors = 0

  let mut parent_s_alive_in_disposing = false
  let mut s_alloc_delta : Int32 = -1
  let mut s_side_effects_in_disposing : Int32 = -1
  late_sib_s.on_cleanup(fn() {
    parent_s_alive_in_disposing = parent_s.is_alive()
    let scopes_before = rt.diagnostics().created_scopes
    src3.push(row("late_s", "LATE"))
    src3.set(0, row("x", "X_LATE"))
    src3.swap(0, 1)
    src3.clear()
    s_alloc_delta = rt.diagnostics().created_scopes - scopes_before
    s_side_effects_in_disposing = s_mounts +
      s_updates +
      s_moves +
      s_unmounts +
      s_errors
  })
  gp_s.dispose()
  assert_true(parent_s_alive_in_disposing)
  assert_eq(s_alloc_delta, 0)
  assert_eq(s_side_effects_in_disposing, 0)
  assert_eq(s_mounts, 0)
  assert_eq(s_updates, 0)
  assert_eq(s_moves, 0)
  assert_eq(s_unmounts, 3)
  assert_eq(s_errors, 0)
  assert_true(rec_s.diagnostics().is_clean())

  src_scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.2 [G5]: 10,000-item list local operations have strict O(|delta|) callback counts" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let n : Int32 = 10000
  let init : Array[TestRow] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    init.push(row("k\{i}", "v0"))
  }
  let source = owner.with_scope(() => @delta.rx_list(rt, init))
  let mut mounts : Int32 = 0
  let mut updates : Int32 = 0
  let mut moves : Int32 = 0
  let mut unmounts : Int32 = 0
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    item_eq=row_eq,
    mount=fn(_) { mounts += 1 },
    on_update=fn(_, _, _) { updates += 1 },
    on_move=fn(_, _, _) { moves += 1 },
    on_unmount=fn(_, _) { unmounts += 1 },
  ).unwrap()
  assert_eq(mounts, n)
  assert_eq(rec.length(), n)

  // 1. Single tail append -> strictly 1 callback total
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  source.push(row("k10000", "v0"))
  assert_eq(mounts, 1)
  assert_eq(updates, 0)
  assert_eq(moves, 0)
  assert_eq(unmounts, 0)
  assert_eq(rec.entry("k10000").unwrap().index, 10000)

  // 2. Single-point SetAt -> strictly 1 callback total
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  source.set(5000, row("k5000", "v1"))
  assert_eq(mounts, 0)
  assert_eq(updates, 1)
  assert_eq(moves, 0)
  assert_eq(unmounts, 0)

  // 3. Equal SetAt short-circuited by item_eq -> 0 callbacks
  updates = 0
  source.set(5000, row("k5000", "v1"))
  assert_eq(updates, 0)

  // 4. Two-item Swap across distant indices -> strictly 2 move callbacks
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  source.swap(100, 9900)
  assert_eq(mounts, 0)
  assert_eq(updates, 0)
  assert_eq(moves, 2)
  assert_eq(unmounts, 0)
  assert_eq(rec.entry("k100").unwrap().index, 9900)
  assert_eq(rec.entry("k9900").unwrap().index, 100)

  // 5. Local same-length Splice replacing 3 items -> 3 mounts + 3 unmounts, 0 moves
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  ignore(
    source.splice(4000, 3, inserted=[
      row("new0", "n"),
      row("new1", "n"),
      row("new2", "n"),
    ]),
  )
  assert_eq(mounts, 3)
  assert_eq(updates, 0)
  assert_eq(moves, 0)
  assert_eq(unmounts, 3)

  // 6. Local Reposition moving 2 items by distance 3 -> strictly 5 move callbacks
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  source.reposition(2000, 2003, limit=2)
  assert_eq(mounts, 0)
  assert_eq(updates, 0)
  assert_eq(moves, 5)
  assert_eq(unmounts, 0)

  // 7. Tail deletion of 3 items -> strictly 3 unmounts, 0 moves
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  ignore(source.splice(source.length().peek() - 3, 3, inserted=[]))
  assert_eq(mounts, 0)
  assert_eq(updates, 0)
  assert_eq(moves, 0)
  assert_eq(unmounts, 3)

  // 8. Same-batch delete+reinsert of tail item -> 1 update only, 0 mount/unmount/move, ScopeId preserved
  let tail_idx = source.length().peek() - 1
  let tail_key = rec.key_at(tail_idx).unwrap()
  let tail_sid = rec.entry(tail_key).unwrap().scope_id
  mounts = 0
  updates = 0
  moves = 0
  unmounts = 0
  rt.batch(fn() {
    ignore(source.splice(tail_idx, 1, inserted=[]))
    source.push(row(tail_key, "tail_updated"))
  })
  assert_eq(mounts, 0)
  assert_eq(updates, 1)
  assert_eq(moves, 0)
  assert_eq(unmounts, 0)
  assert_eq(rec.entry(tail_key).unwrap().scope_id, tail_sid)

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.2 [G6 / R-02]: 550 deterministic randomized composite batches match independent naive reference model 100%" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let rng = LcgRng::new(20261216U)
  let init_items = [
    row("k0", "v0"),
    row("k1", "v0"),
    row("k2", "v0"),
    row("k3", "v0"),
    row("k4", "v0"),
    row("k5", "v0"),
  ]
  let source = owner.with_scope(() => @delta.rx_list(rt, init_items))
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])
  let cleanup_counts : Map[String, Int32] = Map([])

  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    item_eq=row_eq,
    mount=fn(ctx) {
      let k = ctx.key
      item_atoms.set(k, ctx.item)
      index_atoms.set(k, ctx.index)
      ctx.scope.on_cleanup(fn() {
        cleanup_counts.set(k, cleanup_counts.get(k).unwrap_or(0) + 1)
      })
    },
  ).unwrap()

  let model = NaiveRefModel::new(init_items)
  for i = 0; i < model.keys.length(); i = i + 1 {
    let k = model.keys[i]
    let ent = rec.entry(k).unwrap()
    model.scope_ids.set(k, ent.scope_id)
    model.generations.set(k, ent.generation)
  }

  let key_pool : Array[String] = []
  for i = 0; i < 24; i = i + 1 {
    key_pool.push("k\{i}")
  }
  let mut seq : Int32 = 1
  let next_label = fn() -> String {
    let s = "v\{seq}"
    seq += 1
    s
  }
  let pick_unused_key = fn(cur_keys : Array[String]) -> String {
    let start = rng.next_int(key_pool.length())
    for off = 0; off < key_pool.length(); off = off + 1 {
      let cand = key_pool[(start + off) % key_pool.length()]
      let mut used = false
      for j = 0; j < cur_keys.length(); j = j + 1 {
        if cur_keys[j] == cand {
          used = true
          break
        }
      }
      if !used {
        return cand
      }
    }
    let extra = "x\{seq}"
    seq += 1
    extra
  }

  fn verify_against_model() raise {
    assert_eq(rec.keys(), model.keys)
    assert_eq(rec.length(), model.keys.length())
    assert_eq(rec.stats().mounted_count, model.keys.length())
    let live_set : Map[String, Unit] = Map([])
    for i = 0; i < model.keys.length(); i = i + 1 {
      let k = model.keys[i]
      live_set.set(k, ())
      let ent = rec.entry(k).unwrap()
      assert_true(ent.is_alive)
      assert_eq(ent.index, i)
      match model.scope_ids.get(k) {
        Some(expected_sid) => {
          assert_eq(ent.scope_id, expected_sid)
          assert_eq(ent.generation, model.generations.get(k).unwrap())
        }
        None => {
          model.scope_ids.set(k, ent.scope_id)
          model.generations.set(k, ent.generation)
        }
      }
      let atom_val = item_atoms.get(k).unwrap().peek()
      assert_eq(atom_val.id, model.items[i].id)
      assert_eq(atom_val.label, model.items[i].label)
      assert_eq(index_atoms.get(k).unwrap().peek(), i)
    }
    for k, expected_cnt in model.expected_cleanups {
      assert_eq(cleanup_counts.get(k).unwrap_or(0), expected_cnt)
      if !live_set.contains(k) {
        assert_true(!rec.contains_key(k))
      }
    }
  }

  let commit_model = fn(new_keys : Array[String], new_items : Array[TestRow]) {
    let next_set : Map[String, Unit] = Map([])
    for i = 0; i < new_keys.length(); i = i + 1 {
      next_set.set(new_keys[i], ())
    }
    for i = 0; i < model.keys.length(); i = i + 1 {
      let old_k = model.keys[i]
      if !next_set.contains(old_k) {
        model.scope_ids.remove(old_k)
        model.generations.remove(old_k)
        model.expected_cleanups.set(
          old_k,
          model.expected_cleanups.get(old_k).unwrap_or(0) + 1,
        )
      }
    }
    model.keys = new_keys
    model.items = new_items
  }

  let mut valid_batches : Int32 = 0
  let mut rejected_batches : Int32 = 0
  let mut resync_recoveries : Int32 = 0
  let mut used_swap = false
  let mut used_reposition = false
  let mut used_sort = false
  let mut used_explicit_reorder = false
  let mut used_clear = false
  let mut used_replace_all = false

  for batch_i = 0; batch_i < 550; batch_i = batch_i + 1 {
    let mode = batch_i % 11
    if mode == 10 && model.keys.length() >= 2 {
      // Periodically inject real duplicate into source, verify atomic rejection,
      // then verify automatic cursor self-healing on tail repair (and idempotent resync()).
      let dup_key = model.keys[rng.next_int(model.keys.length())]
      let scopes_before = rt.diagnostics().active_scopes
      rt.batch(fn() {
        source.swap(0, model.keys.length() - 1)
        source.push(row(dup_key, "DUP_SRC"))
      })
      assert_eq(rec.last_error(), Some(DuplicateKey(dup_key)))
      assert_false(rec.is_cursor_in_sync())
      assert_eq(rt.diagnostics().active_scopes, scopes_before)
      verify_against_model()
      rejected_batches += 1

      // Repair source tail with a fresh unique key: cursor self-heals automatically
      // without InvalidPatch, preserving all surviving ScopeIds.
      let rejected_before_repair = rec.stats().rejected_batches
      let fresh = pick_unused_key(model.keys)
      source.set(source.length().peek() - 1, row(fresh, next_label()))
      assert_eq(rec.stats().rejected_batches, rejected_before_repair)
      assert_true(rec.is_cursor_in_sync())
      let snap = source.peek_array()
      let (rk, ri) = naive_simulate_batch(model.keys, model.items, [
        @delta.ListPatch::ReplaceAll(old_items=[], new_items=snap),
      ]).unwrap()
      commit_model(rk, ri)
      verify_against_model()
      // Explicit resync() remains idempotent Ok(()) after automatic self-healing.
      assert_true(rec.resync() is Ok(_))
      assert_true(rec.is_cursor_in_sync())
      verify_against_model()
      resync_recoveries += 1
      continue
    }

    if mode == 8 || mode == 9 {
      // Deliberate invalid batch via apply_patches (exercises rollback of all UndoOp variants)
      let patches : Array[@delta.ListPatch[TestRow]] = []
      let cur_len = model.keys.length()
      let prefix_kind = rng.next_int(5)
      if prefix_kind == 0 && cur_len >= 2 {
        patches.push(
          @delta.ListPatch::Reorder(
            @delta.ReorderInfo::from_swap(0, cur_len - 1, 1),
          ),
        )
      } else if prefix_kind == 1 && cur_len >= 3 {
        patches.push(
          @delta.ListPatch::Reorder(
            @delta.ReorderInfo::from_reposition(0, cur_len - 1, 1),
          ),
        )
      } else if prefix_kind == 2 && cur_len >= 3 {
        let perm : FixedArray[Int32] = FixedArray::makei(cur_len, fn(i) {
          (i + 1) % cur_len
        })
        patches.push(
          @delta.ListPatch::Reorder(
            @delta.ReorderInfo::from_permutation(Sort, perm),
          ),
        )
      } else if prefix_kind == 3 && cur_len >= 1 {
        let fresh = pick_unused_key(model.keys)
        patches.push(
          @delta.ListPatch::SetAt(
            index=0,
            old_value=model.items[0],
            new_value=row(fresh, "TMP_SET"),
          ),
        )
      } else if prefix_kind == 4 && cur_len >= 1 {
        patches.push(
          @delta.ListPatch::ReplaceAll(old_items=[], new_items=[
            row("r_tmp0", "R0"),
            row("r_tmp1", "R1"),
          ]),
        )
      }
      let sim_len = if prefix_kind == 4 && cur_len >= 1 { 2 } else { cur_len }
      let inv_kind = rng.next_int(5)
      if inv_kind == 0 && sim_len >= 1 {
        let dup_k = if prefix_kind == 4 && cur_len >= 1 {
          "r_tmp0"
        } else if prefix_kind == 3 && cur_len >= 1 {
          if cur_len >= 2 {
            model.keys[1]
          } else {
            "r_dup_fallback"
          }
        } else {
          model.keys[rng.next_int(cur_len)]
        }
        if dup_k == "r_dup_fallback" {
          patches.push(
            @delta.ListPatch::Splice(
              start=sim_len + 2,
              delete_count=0,
              deleted=[],
              inserted=[row("oob", "OOB")],
            ),
          )
        } else {
          patches.push(
            @delta.ListPatch::Splice(
              start=sim_len,
              delete_count=0,
              deleted=[],
              inserted=[row(dup_k, "INV_DUP")],
            ),
          )
        }
      } else if inv_kind == 1 {
        patches.push(
          @delta.ListPatch::Splice(
            start=sim_len + 2,
            delete_count=0,
            deleted=[],
            inserted=[row("oob", "OOB")],
          ),
        )
      } else if inv_kind == 2 {
        patches.push(
          @delta.ListPatch::SetAt(
            index=sim_len,
            old_value=row("x", "x"),
            new_value=row("oob", "OOB"),
          ),
        )
      } else if inv_kind == 3 && sim_len >= 2 {
        patches.push(
          @delta.ListPatch::Reorder(
            @delta.ReorderInfo::from_moves(Reorder, [(0, 1)]),
          ),
        )
      } else {
        patches.push(
          @delta.ListPatch::Reorder(
            @delta.ReorderInfo::from_reposition(0, sim_len + 3, 1),
          ),
        )
      }
      let scopes_before = rt.diagnostics().active_scopes
      let sim_res = naive_simulate_batch(model.keys, model.items, patches)
      assert_true(sim_res is Err(_))
      let act_res = rec.apply_patches(patches)
      assert_true(act_res is Err(_))
      assert_true(rec.last_error() is Some(_))
      assert_eq(rt.diagnostics().active_scopes, scopes_before)
      verify_against_model()
      if act_res is Err(DuplicateKey(_)) {
        // Synthetic DuplicateKey without modifying `source` intentionally diverges
        // cursor; re-align cursor back to unchanged `source` via resync().
        assert_false(rec.is_cursor_in_sync())
        assert_true(rec.resync() is Ok(_))
        assert_true(rec.is_cursor_in_sync())
        verify_against_model()
      } else {
        // Structurally invalid patches must roll back without diverging cursor.
        assert_true(rec.is_cursor_in_sync())
      }
      rejected_batches += 1
      continue
    }

    // Valid composite batch executed directly on `source` inside `rt.batch(...)`
    // Capture emitted patches from source and run independent naive_simulate_batch!
    let batch_patches : Array[@delta.ListPatch[TestRow]] = []
    let tap = source.on_change(fn(ps) {
      for i = 0; i < ps.length(); i = i + 1 {
        batch_patches.push(ps[i])
      }
    })
    rt.batch(fn() {
      let cur_len = source.length().peek()
      if mode == 0 || mode == 1 {
        // Composite Splice: delete-then-reinsert surviving key + transient key
        if cur_len >= 2 {
          let del_idx = rng.next_int(cur_len)
          let saved_key = source.peek_array()[del_idx].id
          ignore(source.splice(del_idx, 1, inserted=[]))
          let tmp_key = "tmp_\{batch_i}"
          source.push(row(tmp_key, "TMP"))
          let ins_pos = rng.next_int(source.length().peek() + 1)
          ignore(
            source.splice(ins_pos, 0, inserted=[row(saved_key, next_label())]),
          )
          // Remove transient key
          let snap = source.peek_array()
          for j = 0; j < snap.length(); j = j + 1 {
            if snap[j].id == tmp_key {
              ignore(source.splice(j, 1, inserted=[]))
              break
            }
          }
        }
        if source.length().peek() < 12 {
          let fresh = pick_unused_key(source.peek_array().map(fn(r) { r.id }))
          let pos = rng.next_int(source.length().peek() + 1)
          ignore(source.splice(pos, 0, inserted=[row(fresh, next_label())]))
        }
      } else if mode == 2 {
        // Insert-before-delete same key
        if cur_len >= 1 {
          let old_idx = rng.next_int(cur_len)
          let k = source.peek_array()[old_idx].id
          source.push(row(k, next_label()))
          if rng.next_int(2) == 0 {
            ignore(source.splice(old_idx, 1, inserted=[]))
          } else {
            let fresh = pick_unused_key(source.peek_array().map(fn(r) { r.id }))
            source.set(old_idx, row(fresh, next_label()))
          }
        } else {
          source.push(row("k0", next_label()))
        }
      } else if mode == 3 {
        // SetAt same-key update + SetAt key swap between two indices
        if cur_len >= 2 {
          let i0 = rng.next_int(cur_len)
          let mut i1 = rng.next_int(cur_len)
          if i1 == i0 {
            i1 = (i0 + 1) % cur_len
          }
          let snap = source.peek_array()
          let k0 = snap[i0].id
          let k1 = snap[i1].id
          source.set(i0, row(k1, next_label()))
          source.set(i1, row(k0, next_label()))
        } else if cur_len == 1 {
          let k0 = source.peek_array()[0].id
          source.set(0, row(k0, next_label()))
        }
      } else if mode == 4 {
        // Reorder: Swap & Reposition
        if cur_len >= 3 {
          let a = rng.next_int(cur_len)
          let mut b = rng.next_int(cur_len)
          if b == a {
            b = (a + 1) % cur_len
          }
          source.swap(a, b)
          used_swap = true
          let s = rng.next_int(cur_len)
          let ns = rng.next_int(cur_len)
          source.reposition(s, ns, limit=1)
          used_reposition = true
        }
      } else if mode == 5 {
        // Reorder: Sort permutation & explicit cyclic Reorder
        if cur_len >= 3 {
          let dir = rng.next_int(2)
          source.sort_self(fn(x, y) {
            if dir == 0 {
              x.id.compare(y.id)
            } else {
              y.id.compare(x.id)
            }
          })
          used_sort = true
          // Explicit 3-cycle on indices 0, 1, 2
          source.reorder([(0, 1), (1, 2), (2, 0)])
          used_explicit_reorder = true
        }
      } else if mode == 6 {
        // Clear + resurrect subset of previous keys + fresh key
        let snap = source.peek_array()
        source.clear()
        used_clear = true
        for j = 0; j < snap.length(); j = j + 1 {
          if j % 2 == 0 {
            source.push(row(snap[j].id, next_label()))
          }
        }
        let fresh = pick_unused_key(source.peek_array().map(fn(r) { r.id }))
        source.push(row(fresh, next_label()))
      } else {
        // ReplaceAll + composite Splice resurrecting a dropped key + SetAt
        let snap = source.peek_array()
        let next_arr : Array[TestRow] = []
        let mut dropped : String? = None
        for j = 0; j < snap.length(); j = j + 1 {
          if j % 3 == 0 {
            if dropped is None {
              dropped = Some(snap[j].id)
            }
          } else {
            next_arr.push(row(snap[j].id, next_label()))
          }
        }
        if next_arr.length() < 4 {
          let fresh = pick_unused_key(snap.map(fn(r) { r.id }))
          next_arr.push(row(fresh, next_label()))
        }
        source.replace_data(next_arr)
        used_replace_all = true
        match dropped {
          Some(dk) => {
            let pos = rng.next_int(source.length().peek() + 1)
            ignore(source.splice(pos, 0, inserted=[row(dk, next_label())]))
          }
          None => ()
        }
        if source.length().peek() > 0 {
          let idx = rng.next_int(source.length().peek())
          let k = source.peek_array()[idx].id
          source.set(idx, row(k, next_label()))
        }
      }
    })
    tap.dispose()

    let (expected_keys, expected_items) = naive_simulate_batch(
      model.keys,
      model.items,
      batch_patches,
    ).unwrap()
    commit_model(expected_keys, expected_items)
    verify_against_model()
    valid_batches += 1
  }

  assert_true(valid_batches >= 390)
  assert_true(rejected_batches >= 100)
  assert_true(resync_recoveries >= 40)
  assert_true(used_swap)
  assert_true(used_reposition)
  assert_true(used_sort)
  assert_true(used_explicit_reorder)
  assert_true(used_clear)
  assert_true(used_replace_all)

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.2 [G7 / R-03]: Perceus RC closure cycle teardown and 200-round create/mutate/dispose stress test" {
  let rt = @delta.Runtime::new()

  // 1. Explicit closure-cycle breaking on Path A (explicit dispose) and Path B (parent cascade)
  for path = 0; path < 2; path = path + 1 {
    let owner = rt.create_scope()
    let source = owner.with_scope(() => {
      @delta.rx_list(rt, [row("a", "A0"), row("b", "B0")])
    })
    let self_holder : Ref[@reconcile.KeyedReconciler[TestRow, String]?] = Ref(
      None,
    )
    let log_count : Ref[Int32] = Ref(0)
    let rec = @reconcile.KeyedReconciler::try_new(
      rt,
      owner~,
      source~,
      key_of=fn(r) {
        ignore(self_holder.val)
        r.id
      },
      item_eq=fn(x, y) {
        ignore(self_holder.val)
        row_eq(x, y)
      },
      mount=fn(ctx) {
        ignore(self_holder.val)
        ignore(
          @delta.autorun(ctx.runtime, fn() {
            ignore(ctx.item.get())
            ignore(ctx.index.get())
            ignore(self_holder.val)
            log_count.val += 1
          }),
        )
        ctx.scope.on_cleanup(fn() {
          ignore(self_holder.val)
          log_count.val += 1
        })
      },
      on_update=fn(_, _, _) {
        ignore(self_holder.val)
        log_count.val += 1
      },
      on_move=fn(_, _, _) {
        ignore(self_holder.val)
        log_count.val += 1
      },
      on_unmount=fn(_, _) {
        ignore(self_holder.val)
        log_count.val += 1
      },
      on_error=fn(_) {
        ignore(self_holder.val)
        log_count.val += 1
      },
    ).unwrap()
    // Form direct RC cycle: rec -> callbacks -> self_holder -> rec
    self_holder.val = Some(rec)
    let diag_live = rec.diagnostics()
    assert_eq(diag_live.retained_closures, 7)
    assert_eq(diag_live.active_subscriptions, 1)
    assert_eq(diag_live.active_entries, 2)
    assert_eq(diag_live.active_scopes, 3)

    source.set(0, row("a", "A1"))
    source.swap(0, 1)
    assert_true(log_count.val > 0)

    if path == 0 {
      rec.dispose()
      assert_true(rec.diagnostics().is_clean())
      self_holder.val = None
      owner.dispose()
    } else {
      owner.dispose()
      assert_true(rec.diagnostics().is_clean())
      self_holder.val = None
    }
    assert_true(rt.diagnostics().is_clean())
  }

  // 2. 200-round create -> mixed mutate -> explicit/cascade dispose stress test
  for round = 0; round < 200; round = round + 1 {
    let owner = rt.create_scope()
    let source = owner.with_scope(() => {
      @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
    })
    let observed : Ref[Int32] = Ref(0)
    let rec = @reconcile.KeyedReconciler::try_new(
      rt,
      owner~,
      source~,
      key_of=fn(r) { r.id },
      item_eq=row_eq,
      mount=fn(ctx) {
        ignore(
          @delta.autorun(ctx.runtime, fn() {
            ignore(ctx.item.get())
            ignore(ctx.index.get())
            observed.val += 1
          }),
        )
      },
      on_update=fn(_, _, _) { observed.val += 1 },
      on_move=fn(_, _, _) { observed.val += 1 },
      on_unmount=fn(_, _) { observed.val += 1 },
      on_error=fn(_) { observed.val += 1 },
    ).unwrap()

    rt.batch(fn() {
      ignore(source.splice(0, 1, inserted=[]))
      source.push(row("a", "A1"))
      source.set(0, row("b", "B1"))
      source.swap(0, 2)
    })
    assert_true(
      rec.apply_patches([
        @delta.ListPatch::Splice(start=0, delete_count=0, deleted=[], inserted=[
          row("a", "DUP"),
        ]),
      ])
      is Err(DuplicateKey("a")),
    )
    source.replace_data([row("a", "A2"), row("d", "D0")])
    assert_eq(rec.keys(), ["a", "d"])
    assert_true(observed.val > 0)

    if round % 2 == 0 {
      rec.dispose()
      assert_true(rec.diagnostics().is_clean())
      owner.dispose()
    } else {
      owner.dispose()
      assert_true(rec.diagnostics().is_clean())
    }
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-01.1 [P0-1 / R-02]: randomized two-track cursor divergence, diverged InvalidPatch, and auto-heal state machine matches independent model 100%" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let rng = LcgRng::new(20261217U)
  let init_items = [
    row("k0", "v0"),
    row("k1", "v0"),
    row("k2", "v0"),
    row("k3", "v0"),
    row("k4", "v0"),
  ]
  let source = owner.with_scope(() => @delta.rx_list(rt, init_items))
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])
  let cleanup_counts : Map[String, Int32] = Map([])
  let batch_updates : Array[String] = []

  // Deliberately omit item_eq (None) to verify exact zero-spurious on_update semantics on self-heal!
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(ctx) {
      let k = ctx.key
      item_atoms.set(k, ctx.item)
      index_atoms.set(k, ctx.index)
      ctx.scope.on_cleanup(fn() {
        cleanup_counts.set(k, cleanup_counts.get(k).unwrap_or(0) + 1)
      })
    },
    on_update=fn(k, _, _) { batch_updates.push(k) },
  ).unwrap()

  let model = NaiveRefModel::new(init_items)
  for i = 0; i < model.keys.length(); i = i + 1 {
    let k = model.keys[i]
    let ent = rec.entry(k).unwrap()
    model.scope_ids.set(k, ent.scope_id)
    model.generations.set(k, ent.generation)
  }

  // Independent per-slot dirty tracking mirroring source slots since last accepted commit.
  let mut slot_dirty : Array[Bool] = Array::make(init_items.length(), false)
  let mut seq : Int32 = 1
  let next_label = fn() -> String {
    let s = "u\{seq}"
    seq += 1
    s
  }
  let key_pool : Array[String] = []
  for i = 0; i < 16; i = i + 1 {
    key_pool.push("k\{i}")
  }

  let has_dups = fn(arr : Array[TestRow]) -> Bool {
    let seen : Map[String, Unit] = Map([])
    for i = 0; i < arr.length(); i = i + 1 {
      if seen.contains(arr[i].id) {
        return true
      }
      seen.set(arr[i].id, ())
    }
    false
  }

  let verify_accepted = fn() raise {
    assert_eq(rec.keys(), model.keys)
    assert_eq(rec.length(), model.keys.length())
    for i = 0; i < model.keys.length(); i = i + 1 {
      let k = model.keys[i]
      let ent = rec.entry(k).unwrap()
      assert_true(ent.is_alive)
      assert_eq(ent.index, i)
      assert_eq(ent.scope_id, model.scope_ids.get(k).unwrap())
      assert_eq(ent.generation, model.generations.get(k).unwrap())
      let atom_val = item_atoms.get(k).unwrap().peek()
      assert_eq(atom_val.id, model.items[i].id)
      assert_eq(atom_val.label, model.items[i].label)
      assert_eq(index_atoms.get(k).unwrap().peek(), i)
    }
    for k, expected_cnt in model.expected_cleanups {
      assert_eq(cleanup_counts.get(k).unwrap_or(0), expected_cnt)
    }
  }

  let commit_from_source = fn() raise {
    let snap = source.peek_array()
    assert_eq(snap.length(), slot_dirty.length())
    let prev_keys_set : Map[String, Unit] = Map([])
    for i = 0; i < model.keys.length(); i = i + 1 {
      prev_keys_set.set(model.keys[i], ())
    }
    // Check exact expected on_update set (surviving keys whose winning slot was dirty)
    let expected_updates : Array[String] = []
    for i = 0; i < snap.length(); i = i + 1 {
      if prev_keys_set.contains(snap[i].id) && slot_dirty[i] {
        expected_updates.push(snap[i].id)
      }
    }
    assert_eq(batch_updates, expected_updates)

    let next_keys : Array[String] = []
    let next_set : Map[String, Unit] = Map([])
    for i = 0; i < snap.length(); i = i + 1 {
      next_keys.push(snap[i].id)
      next_set.set(snap[i].id, ())
    }
    for i = 0; i < model.keys.length(); i = i + 1 {
      let old_k = model.keys[i]
      if !next_set.contains(old_k) {
        model.scope_ids.remove(old_k)
        model.generations.remove(old_k)
        model.expected_cleanups.set(
          old_k,
          model.expected_cleanups.get(old_k).unwrap_or(0) + 1,
        )
      }
    }
    model.keys = next_keys
    model.items = snap
    for i = 0; i < model.keys.length(); i = i + 1 {
      let k = model.keys[i]
      if !model.scope_ids.contains(k) {
        let ent = rec.entry(k).unwrap()
        model.scope_ids.set(k, ent.scope_id)
        model.generations.set(k, ent.generation)
      }
    }
    slot_dirty = Array::make(snap.length(), false)
  }

  let mut diverge_episodes : Int32 = 0
  let mut heal_episodes : Int32 = 0
  let mut diverged_invalid_patches : Int32 = 0

  for step = 0; step < 240; step = step + 1 {
    batch_updates.clear()
    let snap_before = source.peek_array()
    let was_diverged = has_dups(snap_before)
    assert_eq(rec.is_cursor_in_sync(), !was_diverged)

    if was_diverged && step % 5 == 0 {
      // Inject a structurally invalid patch directly while diverged; cursor must NOT be polluted.
      let cur_len = snap_before.length()
      assert_true(
        rec.apply_patches([
          @delta.ListPatch::Splice(start=0, delete_count=0, deleted=[], inserted=[
            row("tmp_bad", "BAD"),
          ]),
          @delta.ListPatch::SetAt(
            index=cur_len + 5,
            old_value=row("x", "x"),
            new_value=row("y", "y"),
          ),
        ])
        is Err(InvalidPatch(_)),
      )
      assert_false(rec.is_cursor_in_sync())
      verify_accepted()
      diverged_invalid_patches += 1
      continue
    }

    if was_diverged && step % 3 == 0 {
      // Deterministically deduplicate source (either deleting an older or newer duplicate slot,
      // or replacing a duplicate slot with a fresh unique key) to force self-healing!
      let seen : Map[String, Int32] = Map([])
      let mut del_idx : Int32 = -1
      for i = 0; i < snap_before.length(); i = i + 1 {
        match seen.get(snap_before[i].id) {
          Some(first_idx) => {
            del_idx = if rng.next_int(2) == 0 { first_idx } else { i }
            break
          }
          None => seen.set(snap_before[i].id, i)
        }
      }
      if del_idx >= 0 {
        if rng.next_int(2) == 0 {
          ignore(source.splice(del_idx, 1, inserted=[]))
          let next_dirty : Array[Bool] = []
          for i = 0; i < slot_dirty.length(); i = i + 1 {
            if i != del_idx {
              next_dirty.push(slot_dirty[i])
            }
          }
          slot_dirty = next_dirty
        } else {
          // Pick an unused key
          let used : Map[String, Unit] = Map([])
          for i = 0; i < snap_before.length(); i = i + 1 {
            used.set(snap_before[i].id, ())
          }
          let mut fresh = "fresh_\{step}"
          for j = 0; j < key_pool.length(); j = j + 1 {
            if !used.contains(key_pool[j]) {
              fresh = key_pool[j]
              break
            }
          }
          source.set(del_idx, row(fresh, next_label()))
          slot_dirty[del_idx] = true
        }
      }
    } else {
      // Perform 1..2 random valid operations on `source` (may introduce, keep, or resolve duplicates)
      let ops_count = 1 + rng.next_int(2)
      rt.batch(fn() {
        for _op = 0; _op < ops_count; _op = _op + 1 {
          let cur_len = source.length().peek()
          let kind = rng.next_int(5)
          if kind == 0 || cur_len == 0 {
            // Splice insert (50% chance duplicate existing key, 50% chance pool key)
            let pos = rng.next_int(cur_len + 1)
            let k = if cur_len > 0 && rng.next_int(2) == 0 {
              source.peek_array()[rng.next_int(cur_len)].id
            } else {
              key_pool[rng.next_int(key_pool.length())]
            }
            ignore(source.splice(pos, 0, inserted=[row(k, next_label())]))
            let next_dirty : Array[Bool] = []
            for i = 0; i < pos; i = i + 1 {
              next_dirty.push(slot_dirty[i])
            }
            next_dirty.push(true)
            for i = pos; i < slot_dirty.length(); i = i + 1 {
              next_dirty.push(slot_dirty[i])
            }
            slot_dirty = next_dirty
          } else if kind == 1 && cur_len > 0 {
            // Splice delete 1 slot
            let pos = rng.next_int(cur_len)
            ignore(source.splice(pos, 1, inserted=[]))
            let next_dirty : Array[Bool] = []
            for i = 0; i < slot_dirty.length(); i = i + 1 {
              if i != pos {
                next_dirty.push(slot_dirty[i])
              }
            }
            slot_dirty = next_dirty
          } else if kind == 2 && cur_len > 0 {
            // SetAt
            let pos = rng.next_int(cur_len)
            let k = key_pool[rng.next_int(key_pool.length())]
            source.set(pos, row(k, next_label()))
            slot_dirty[pos] = true
          } else if kind == 3 && cur_len >= 2 {
            // Swap (preserves per-slot dirty flags!)
            let a = rng.next_int(cur_len)
            let mut b = rng.next_int(cur_len)
            if b == a {
              b = (a + 1) % cur_len
            }
            source.swap(a, b)
            let tmp = slot_dirty[a]
            slot_dirty[a] = slot_dirty[b]
            slot_dirty[b] = tmp
          } else if cur_len >= 2 {
            // Reposition 1 item
            let s = rng.next_int(cur_len)
            let ns = rng.next_int(cur_len)
            source.reposition(s, ns, limit=1)
            let saved = slot_dirty[s]
            let removed : Array[Bool] = []
            for i = 0; i < slot_dirty.length(); i = i + 1 {
              if i != s {
                removed.push(slot_dirty[i])
              }
            }
            let rebuilt : Array[Bool] = []
            for i = 0; i < ns; i = i + 1 {
              rebuilt.push(removed[i])
            }
            rebuilt.push(saved)
            for i = ns; i < removed.length(); i = i + 1 {
              rebuilt.push(removed[i])
            }
            slot_dirty = rebuilt
          }
        }
      })
    }

    let snap_after = source.peek_array()
    let now_diverged = has_dups(snap_after)
    if now_diverged {
      if !was_diverged {
        diverge_episodes += 1
      }
      assert_false(rec.is_cursor_in_sync())
      assert_eq(batch_updates.length(), 0)
      verify_accepted()
    } else {
      if was_diverged {
        heal_episodes += 1
      }
      assert_true(rec.is_cursor_in_sync())
      commit_from_source()
      verify_accepted()
    }
  }

  assert_true(diverge_episodes >= 15)
  assert_true(heal_episodes >= 15)
  assert_true(diverged_invalid_patches >= 5)

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
