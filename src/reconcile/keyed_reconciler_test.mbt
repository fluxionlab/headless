///|
priv struct TestRow {
  id : String
  label : String
}

///|
fn row(id : String, label : String) -> TestRow {
  { id, label, }
}

///|
fn row_eq(a : TestRow, b : TestRow) -> Bool {
  a.id == b.id && a.label == b.label
}

///|
test "M-01.1 [G1]: KeyedReconciler consumes all 5 ListPatch kinds and all 4 ReorderKinds" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
  })
  let mounted : Array[String] = []
  let updates : Array[(String, String, Int32)] = []
  let moves : Array[(String, Int32, Int32)] = []
  let unmounted : Array[String] = []
  let cleanup_fired : Array[String] = []
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])

  let rec = match
    @reconcile.KeyedReconciler::try_new(
      rt,
      owner~,
      source~,
      key_of=fn(r) { r.id },
      mount=fn(ctx) {
        mounted.push(ctx.key)
        item_atoms.set(ctx.key, ctx.item)
        index_atoms.set(ctx.key, ctx.index)
        let k = ctx.key
        ctx.scope.on_cleanup(fn() { cleanup_fired.push(k) })
      },
      item_eq=row_eq,
      on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
      on_move=fn(k, old_idx, new_idx) { moves.push((k, old_idx, new_idx)) },
      on_unmount=fn(k, _) { unmounted.push(k) },
    ) {
    Ok(r) => r
    Err(_) => fail("expected KeyedReconciler::try_new to succeed")
  }

  assert_eq(rec.keys(), ["a", "b", "c"])
  assert_eq(rec.length(), 3)
  assert_eq(mounted, ["a", "b", "c"])
  let sid_a = rec.entry("a").unwrap().scope_id
  let sid_b = rec.entry("b").unwrap().scope_id
  let sid_c = rec.entry("c").unwrap().scope_id

  // 1. Splice: insert "d" at index 1
  ignore(source.splice(1, 0, inserted=[row("d", "D0")]))
  assert_eq(rec.keys(), ["a", "d", "b", "c"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(index_atoms.get("d").unwrap().peek(), 1)
  assert_eq(index_atoms.get("b").unwrap().peek(), 2)
  assert_eq(index_atoms.get("c").unwrap().peek(), 3)
  let sid_d = rec.entry("d").unwrap().scope_id

  // 2. SetAt (same key with new value, and same key with equal value short-circuited by item_eq)
  let updates_before = updates.length()
  source.set(1, row("d", "D1"))
  assert_eq(rec.entry("d").unwrap().scope_id, sid_d)
  assert_eq(item_atoms.get("d").unwrap().peek().label, "D1")
  assert_eq(updates.length(), updates_before + 1)
  source.set(1, row("d", "D1"))
  assert_eq(updates.length(), updates_before + 1)

  // 3. Reorder: Swap, Reposition, Sort, and explicit Reorder
  source.swap(0, 3) // [c, d, b, a]
  assert_eq(rec.keys(), ["c", "d", "b", "a"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(index_atoms.get("c").unwrap().peek(), 0)
  assert_eq(index_atoms.get("a").unwrap().peek(), 3)

  source.reposition(3, 0, limit=1) // [a, c, d, b]
  assert_eq(rec.keys(), ["a", "c", "d", "b"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(index_atoms.get("a").unwrap().peek(), 0)
  assert_eq(index_atoms.get("b").unwrap().peek(), 3)

  source.sort_self(fn(x, y) { x.id.compare(y.id) }) // [a, b, c, d]
  assert_eq(rec.keys(), ["a", "b", "c", "d"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(rec.entry("d").unwrap().scope_id, sid_d)

  source.reorder([(0, 2), (2, 1), (1, 0)]) // [b, c, a, d]
  assert_eq(rec.keys(), ["b", "c", "a", "d"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(rec.entry("d").unwrap().scope_id, sid_d)
  assert_eq(unmounted.length(), 0)

  // 4. ReplaceAll: keeps "a" and "d" alive, unmounts "b" and "c", mounts "e"
  source.replace_data([row("d", "D2"), row("e", "E0"), row("a", "A1")])
  assert_eq(rec.keys(), ["d", "e", "a"])
  assert_eq(rec.entry("d").unwrap().scope_id, sid_d)
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(item_atoms.get("d").unwrap().peek().label, "D2")
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A1")
  assert_eq(index_atoms.get("d").unwrap().peek(), 0)
  assert_eq(index_atoms.get("e").unwrap().peek(), 1)
  assert_eq(index_atoms.get("a").unwrap().peek(), 2)
  assert_true(!rec.contains_key("b"))
  assert_true(!rec.contains_key("c"))
  assert_eq(unmounted.length(), 2)
  assert_eq(cleanup_fired.length(), 2)

  // 5. Clear: unmounts remaining "d", "e", "a"
  source.clear()
  assert_eq(rec.length(), 0)
  assert_eq(rec.keys(), [])
  assert_eq(unmounted.length(), 5)
  assert_eq(cleanup_fired.length(), 5)

  rec.dispose()
  assert_true(rec.diagnostics().is_clean())
  owner.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [G2]: batch-end deferred disposal preserves ScopeId on delete+insert and handles N-02 composite batch" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
  })
  let mount_count : Map[String, Int32] = Map([])
  let unmount_count : Map[String, Int32] = Map([])
  let cleanup_count : Map[String, Int32] = Map([])
  let updates : Array[(String, String, Int32)] = []
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])

  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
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
    on_unmount=fn(k, _) {
      unmount_count.set(k, unmount_count.get(k).unwrap_or(0) + 1)
    },
  ).unwrap()

  let sid_a = rec.entry("a").unwrap().scope_id
  let gen_a = rec.entry("a").unwrap().generation
  let sid_b = rec.entry("b").unwrap().scope_id
  let sid_c = rec.entry("c").unwrap().scope_id

  // Same batch: delete "a" and "b", re-insert "a" at end with updated value, plus transient "tmp" added & removed
  rt.batch(fn() {
    ignore(source.splice(0, 2, inserted=[])) // [c]
    source.push(row("tmp", "TMP")) // [c, tmp]
    source.push(row("a", "A1")) // [c, tmp, a]
    ignore(source.splice(1, 1, inserted=[])) // [c, a]
  })
  assert_eq(rec.keys(), ["c", "a"])
  // "a" preserved its ScopeId and generation without unmount/remount
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("a").unwrap().generation, gen_a)
  assert_eq(mount_count.get("a").unwrap_or(0), 1)
  assert_eq(unmount_count.get("a").unwrap_or(0), 0)
  assert_eq(cleanup_count.get("a").unwrap_or(0), 0)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A1")
  assert_eq(index_atoms.get("a").unwrap().peek(), 1)
  // "c" stayed alive and moved from 2 -> 0 without spurious update
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(index_atoms.get("c").unwrap().peek(), 0)
  // "b" was truly removed and disposed exactly once at batch end
  assert_true(!rec.contains_key("b"))
  assert_eq(unmount_count.get("b").unwrap_or(0), 1)
  assert_eq(cleanup_count.get("b").unwrap_or(0), 1)
  // Transient "tmp" was never mounted or unmounted
  assert_eq(mount_count.get("tmp").unwrap_or(0), 0)
  assert_eq(unmount_count.get("tmp").unwrap_or(0), 0)
  // Silence unused warning on sid_b by asserting it differs from sid_a
  assert_true(sid_b != sid_a)

  // N-02 composite batch: insert temp duplicate a("WRONG") at index 2, then SetAt index 2 to d("D0").
  // Original surviving "a" at index 1 must keep "A1" and NOT trigger on_update.
  let updates_before = updates.length()
  rt.batch(fn() {
    source.push(row("a", "WRONG")) // [c, a("A1"), a("WRONG")]
    source.set(2, row("d", "D0")) // [c, a("A1"), d("D0")]
  })
  assert_eq(rec.keys(), ["c", "a", "d"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A1")
  assert_eq(updates.length(), updates_before)
  assert_eq(mount_count.get("d").unwrap_or(0), 1)

  // Two SetAt patches swapping keys "c" and "a" in one batch preserve both ScopeIds
  rt.batch(fn() {
    source.set(0, row("a", "A2"))
    source.set(1, row("c", "C2"))
  })
  assert_eq(rec.keys(), ["a", "c", "d"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A2")
  assert_eq(item_atoms.get("c").unwrap().peek().label, "C2")
  assert_eq(index_atoms.get("a").unwrap().peek(), 0)
  assert_eq(index_atoms.get("c").unwrap().peek(), 1)

  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [G3]: duplicate key and invalid patches are atomically rejected with zero leaks and resync recovery" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. Duplicate key on try_new fails atomically with zero leaked scopes
  let dup_src = owner.with_scope(() => {
    @delta.rx_list(rt, [row("x", "X0"), row("y", "Y0"), row("x", "X1")])
  })
  let scopes_before = rt.diagnostics().active_scopes
  let mut mounted_on_fail : Int32 = 0
  let init_res = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source=dup_src,
    key_of=fn(r) { r.id },
    mount=fn(_) { mounted_on_fail += 1 },
  )
  assert_true(init_res is Err(DuplicateKey("x")))
  assert_eq(mounted_on_fail, 0)
  assert_eq(rt.diagnostics().active_scopes, scopes_before)

  // 2. Runtime duplicate key rejection keeps existing mapping & ScopeIds intact
  let src = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0")])
  })
  let errors : Array[@reconcile.ReconcileError[String]] = []
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source=src,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
    on_error=fn(e) { errors.push(e) },
  ).unwrap()
  let sid_a = rec.entry("a").unwrap().scope_id
  let sid_b = rec.entry("b").unwrap().scope_id
  let active_before = rt.diagnostics().active_scopes

  // Compound batch that reorders and also inserts a duplicate "a" must roll back completely
  rt.batch(fn() {
    src.swap(0, 1)
    src.push(row("a", "DUP"))
  })
  assert_eq(rec.last_error(), Some(DuplicateKey("a")))
  assert_eq(errors, [DuplicateKey("a")])
  assert_eq(rec.keys(), ["a", "b"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rt.diagnostics().active_scopes, active_before)

  // Repair source and resync without losing surviving ScopeIds
  src.set(2, row("c", "C0")) // src is now [b, a, c]
  assert_true(rec.resync() is Ok(_))
  assert_eq(rec.keys(), ["b", "a", "c"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_true(rec.contains_key("c"))

  // 3. Invalid Splice / SetAt / non-bijection ReorderInfo injected via patch_channel().emit_batch(...)
  let sid_c = rec.entry("c").unwrap().scope_id
  let err_count_before = errors.length()
  src
  .patch_channel()
  .emit_batch([
    @delta.ListPatch::Splice(start=99, delete_count=0, deleted=[], inserted=[
      row("z", "Z"),
    ]),
  ])
  assert_eq(errors.length(), err_count_before + 1)
  assert_true(rec.last_error() is Some(InvalidPatch(_)))
  assert_eq(rec.keys(), ["b", "a", "c"])

  src
  .patch_channel()
  .emit_batch([
    @delta.ListPatch::SetAt(
      index=-1,
      old_value=row("b", "B0"),
      new_value=row("z", "Z"),
    ),
  ])
  assert_true(rec.last_error() is Some(InvalidPatch(_)))
  assert_eq(rec.keys(), ["b", "a", "c"])

  // Non-bijection explicit ReorderInfo (0 -> 1 without moving 1)
  let bad_non_bij = @delta.ReorderInfo::from_moves(Reorder, [(0, 1)])
  src.patch_channel().emit_batch([@delta.ListPatch::Reorder(bad_non_bij)])
  assert_true(rec.last_error() is Some(InvalidPatch(_)))

  // Duplicate destination ReorderInfo
  let bad_dup_dst = @delta.ReorderInfo::from_moves(Reorder, [
    (0, 1),
    (2, 1),
    (1, 0),
  ])
  assert_true(
    rec.apply_patches([@delta.ListPatch::Reorder(bad_dup_dst)])
    is Err(InvalidPatch(_)),
  )

  // Out-of-bounds canonical Reposition, Swap, and Sort permutation
  let bad_repos = @delta.ReorderInfo::from_reposition(0, 5, 1)
  assert_true(
    rec.apply_patches([@delta.ListPatch::Reorder(bad_repos)])
    is Err(InvalidPatch(_)),
  )

  let bad_swap = @delta.ReorderInfo::from_swap(0, 5, 1)
  assert_true(
    rec.apply_patches([@delta.ListPatch::Reorder(bad_swap)])
    is Err(InvalidPatch(_)),
  )

  let bad_perm = @delta.ReorderInfo::from_permutation(Sort, [3, 2, 1, 0])
  assert_true(
    rec.apply_patches([@delta.ListPatch::Reorder(bad_perm)])
    is Err(InvalidPatch(_)),
  )

  // Surviving keys and ScopeIds remain completely untouched
  assert_eq(rec.keys(), ["b", "a", "c"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)

  // Standalone validate_reorder_info checks across valid & invalid cases
  assert_true(@reconcile.validate_reorder_info(bad_non_bij, 3) is Err(_))
  assert_true(@reconcile.validate_reorder_info(bad_dup_dst, 3) is Err(_))
  assert_true(@reconcile.validate_reorder_info(bad_repos, 3) is Err(_))
  assert_true(@reconcile.validate_reorder_info(bad_swap, 3) is Err(_))
  assert_true(@reconcile.validate_reorder_info(bad_perm, 3) is Err(_))
  assert_true(
    @reconcile.validate_reorder_info(@delta.ReorderInfo::from_swap(99, 99, 1), 3)
    is Err(_),
  )
  assert_true(
    @reconcile.validate_reorder_info(
      @delta.ReorderInfo::from_reposition(99, 99, 1),
      3,
    )
    is Err(_),
  )
  assert_true(
    @reconcile.validate_reorder_info(@delta.ReorderInfo::from_swap(2, 2, 2), 3)
    is Err(_),
  )
  assert_true(
    @reconcile.validate_reorder_info(@delta.ReorderInfo::from_swap(0, 2, -1), 3)
    is Err(_),
  )
  assert_true(
    @reconcile.validate_reorder_info(
      @delta.ReorderInfo::from_reposition(0, 2, 0),
      0,
    )
    is Err(_),
  )
  assert_eq(
    @reconcile.validate_reorder_info(@delta.ReorderInfo::from_swap(0, 0, 0), 0),
    Ok(()),
  )
  assert_eq(
    @reconcile.validate_reorder_info(@delta.ReorderInfo::from_swap(2, 2, 1), 3),
    Ok(()),
  )
  assert_true(
    @reconcile.validate_reorder_info(
      @delta.ReorderInfo::from_moves(Reorder, [
        (0, 9999),
        (5000, 0),
        (9999, 5000),
      ]),
      10000,
    )
    is Ok(_),
  )
  assert_true(
    @reconcile.validate_reorder_info(
      @delta.ReorderInfo::from_moves(Reorder, [(0, 9999), (5000, 0), (9999, 1)]),
      10000,
    )
    is Err(_),
  )

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [G4 & G7]: rejects disposed/DISPOSING parent scope with zero Arena allocation and cleans up both disposal paths" {
  let rt = @delta.Runtime::new()

  // 1. Already-disposed parent scope rejected with zero Arena allocation
  let dead_owner = rt.create_scope()
  let src_scope = rt.create_scope()
  let src = src_scope.with_scope(() => @delta.rx_list(rt, [row("a", "A0")]))
  dead_owner.dispose()
  let created_before = rt.diagnostics().created_scopes
  let dead_res = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=dead_owner,
    source=src,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
  )
  assert_true(dead_res is Err(ParentScopeDisposed))
  assert_eq(rt.diagnostics().created_scopes, created_before)

  // 2. DISPOSING parent scope (live during sibling cleanup) rejected with zero Arena allocation
  let root = rt.create_scope()
  let sibling = root.with_scope(() => rt.create_scope())
  let last = root.with_scope(() => rt.create_scope())
  let mut sibling_was_alive = false
  let mut disposing_init_rejected = false
  let mut created_delta : Int32 = -1
  last.on_cleanup(fn() {
    sibling_was_alive = sibling.is_alive()
    let before = rt.diagnostics().created_scopes
    let res = @reconcile.KeyedReconciler::try_new(
      rt,
      owner=sibling,
      source=src,
      key_of=fn(r) { r.id },
      mount=fn(_) { () },
    )
    disposing_init_rejected = res is Err(ParentScopeDisposed)
    created_delta = rt.diagnostics().created_scopes - before
  })
  root.dispose()
  assert_true(sibling_was_alive)
  assert_true(disposing_init_rejected)
  assert_eq(created_delta, 0)

  // 3. Explicit dispose() path clears closures, subscriptions, scopes & entries
  let owner1 = rt.create_scope()
  let rec1 = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=owner1,
    source=src,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
    on_update=fn(_, _, _) { () },
    on_unmount=fn(_, _) { () },
  ).unwrap()
  let d1_alive = rec1.diagnostics()
  assert_eq(d1_alive.active_scopes, 2)
  assert_eq(d1_alive.active_entries, 1)
  assert_eq(d1_alive.active_subscriptions, 1)
  assert_eq(d1_alive.retained_closures, 4)
  assert_true(!d1_alive.is_clean())
  rec1.dispose()
  rec1.dispose() // idempotent
  assert_true(!rec1.is_alive())
  assert_true(rec1.diagnostics().is_clean())
  assert_true(
    rec1.apply_patches([@delta.ListPatch::Clear(deleted=[])])
    is Err(ParentScopeDisposed),
  )
  owner1.dispose()

  // 4. Parent cascade owner.dispose() path clears closures, subscriptions, scopes & entries
  let owner2 = rt.create_scope()
  let cascade_unmounted : Array[String] = []
  let rec2 = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=owner2,
    source=src,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
    on_unmount=fn(k, _) { cascade_unmounted.push(k) },
  ).unwrap()
  owner2.dispose()
  assert_true(!rec2.is_alive())
  assert_eq(cascade_unmounted, ["a"])
  assert_true(rec2.diagnostics().is_clean())

  src_scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [G2 & G7]: autorun inside mount scope is glitch-free and auto-disposed on unmount" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0")])
  })
  let observed : Array[String] = []
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(ctx) {
      ignore(
        @delta.autorun(ctx.runtime, fn() {
          let v = ctx.item.get()
          let idx = ctx.index.get()
          observed.push("\{ctx.key}:\{v.label}@\{idx}")
        }),
      )
    },
  ).unwrap()
  assert_eq(observed, ["a:A0@0", "b:B0@1"])
  observed.clear()

  // Same batch updates value AND moves index of "a" -> single glitch-free autorun flush
  rt.batch(fn() {
    source.set(0, row("a", "A1"))
    source.swap(0, 1)
  })
  assert_eq(observed, ["a:A1@1", "b:B0@0"])
  observed.clear()

  // Unmounting "b" disposes its autorun effect immediately at batch end
  ignore(source.splice(0, 1, inserted=[]))
  assert_eq(observed, ["a:A1@0"])
  assert_eq(rt.diagnostics().active_effects, 2) // 1 source subscription + 1 remaining item autorun

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [G3 & G4]: multi-patch rollback restores exact state and DISPOSING late apply_patches allocates zero scopes" {
  let rt = @delta.Runtime::new()
  let grandparent = rt.create_scope()
  let parent = grandparent.with_scope(() => rt.create_scope())
  let src_scope = rt.create_scope()
  let src = src_scope.with_scope(() => {
    @delta.rx_list(rt, [
      row("a", "A0"),
      row("b", "B0"),
      row("c", "C0"),
      row("d", "D0"),
    ])
  })
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=parent,
    source=src,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
  ).unwrap()
  let sid_a = rec.entry("a").unwrap().scope_id
  let sid_b = rec.entry("b").unwrap().scope_id
  let sid_c = rec.entry("c").unwrap().scope_id
  let sid_d = rec.entry("d").unwrap().scope_id

  // Multi-patch batch (Splice + Reposition + duplicate SetAt) rolls back completely
  let res = rec.apply_patches([
    @delta.ListPatch::Splice(
      start=1,
      delete_count=2,
      deleted=[row("b", "B0"), row("c", "C0")],
      inserted=[row("x", "X0"), row("y", "Y0"), row("z", "Z0")],
    ),
    @delta.ListPatch::Reorder(@delta.ReorderInfo::from_reposition(1, 3, 2)),
    @delta.ListPatch::SetAt(
      index=0,
      old_value=row("a", "A0"),
      new_value=row("x", "DUP"),
    ),
  ])
  assert_eq(res, Err(DuplicateKey("x")))
  assert_eq(rec.keys(), ["a", "b", "c", "d"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(rec.entry("d").unwrap().scope_id, sid_d)

  // During grandparent teardown, sibling cleanup sees live DISPOSING parent & reconciler:
  // late apply_patches attempting to add a new key must fail with ParentScopeDisposed & 0 allocations.
  let late_sibling = grandparent.with_scope(() => rt.create_scope())
  let mut late_res : Result[Unit, @reconcile.ReconcileError[String]]? = None
  let mut scope_alloc_delta : Int32 = -1
  let mut parent_alive_during_cleanup = false
  late_sibling.on_cleanup(fn() {
    parent_alive_during_cleanup = parent.is_alive()
    let before = rt.diagnostics().created_scopes
    late_res = Some(
      rec.apply_patches([
        @delta.ListPatch::Splice(start=4, delete_count=0, deleted=[], inserted=[
          row("late", "LATE"),
        ]),
      ]),
    )
    scope_alloc_delta = rt.diagnostics().created_scopes - before
  })
  grandparent.dispose()
  assert_true(parent_alive_during_cleanup)
  assert_eq(late_res, Some(Err(ParentScopeDisposed)))
  assert_eq(scope_alloc_delta, 0)
  assert_true(rec.diagnostics().is_clean())

  src_scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P1-1: KeyedReconciler rejects non-allocating and allocating mutations in cross-sibling DISPOSING window" {
  let rt = @delta.Runtime::new()

  // Test both direct parent teardown (depth = 0) and grandparent teardown (depth = 1).
  for depth = 0; depth < 2; depth = depth + 1 {
    let root = rt.create_scope()
    let parent = if depth == 0 {
      root
    } else {
      rt.try_create_child_scope(owner=root).unwrap()
    }
    let src_scope = rt.create_scope()
    let src = src_scope.with_scope(fn() {
      @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
    })

    let mut mounts : Int32 = 0
    let mut updates : Int32 = 0
    let mut moves : Int32 = 0
    let mut unmounts : Int32 = 0
    let errors : Array[@reconcile.ReconcileError[String]] = []

    let rec = @reconcile.KeyedReconciler::try_new(
      rt,
      owner=parent,
      source=src,
      key_of=fn(r) { r.id },
      mount=fn(_) { mounts += 1 },
      on_update=fn(_, _, _) { updates += 1 },
      on_move=fn(_, _, _) { moves += 1 },
      on_unmount=fn(_, _) { unmounts += 1 },
      on_error=fn(err) { errors.push(err) },
    ).unwrap()
    assert_eq(mounts, 3)

    let sibling = rt.try_create_child_scope(owner=root).unwrap()
    let mut ran_cleanup = false
    let mut parent_alive_raw = false
    let mut scope_alive_raw = false
    let mut rec_alive_in_window = true
    let mut diag_scopes_in_window : Int32 = -1
    let results : Array[Result[Unit, @reconcile.ReconcileError[String]]] = []
    let mut keys_after_window : Array[String] = []
    let mut mounts_delta : Int32 = -1
    let mut updates_delta : Int32 = -1
    let mut moves_delta : Int32 = -1
    let mut unmounts_delta : Int32 = -1
    let mut applied_batches_after : Int32 = -1
    let mut scope_alloc_delta : Int32 = -1
    let mut errors_in_window : Int32 = -1

    sibling.on_cleanup(fn() {
      ran_cleanup = true
      parent_alive_raw = parent.is_alive()
      scope_alive_raw = rec.scope().is_alive()
      rec_alive_in_window = rec.is_alive()
      diag_scopes_in_window = rec.diagnostics().active_scopes

      let scopes_before = rt.diagnostics().created_scopes
      let m0 = mounts
      let u0 = updates
      let mv0 = moves
      let um0 = unmounts
      let e0 = errors.length()

      // Non-allocating mutations (previously bypassed Phase 2 allocation guard):
      results.push(
        rec.apply_patches([
          @delta.ListPatch::SetAt(
            index=0,
            old_value=row("a", "A0"),
            new_value=row("a", "A_GHOST"),
          ),
        ]),
      )
      results.push(
        rec.apply_patches([
          @delta.ListPatch::Reorder(@delta.ReorderInfo::from_swap(0, 2, 1)),
        ]),
      )
      results.push(
        rec.apply_patches([
          @delta.ListPatch::Splice(
            start=1,
            delete_count=1,
            deleted=[row("b", "B0")],
            inserted=[],
          ),
        ]),
      )
      results.push(rec.apply_patches([@delta.ListPatch::Clear(deleted=[])]))
      results.push(rec.resync())
      results.push(rec.apply_patches([]))
      // Allocating mutation:
      results.push(
        rec.apply_patches([
          @delta.ListPatch::Splice(start=3, delete_count=0, deleted=[], inserted=[
            row("d", "D_GHOST"),
          ]),
        ]),
      )
      // Reactive external source update during DISPOSING:
      src.set(0, row("a", "A_REACTIVE_GHOST"))

      keys_after_window = rec.keys()
      mounts_delta = mounts - m0
      updates_delta = updates - u0
      moves_delta = moves - mv0
      unmounts_delta = unmounts - um0
      applied_batches_after = rec.stats().applied_batches
      scope_alloc_delta = rt.diagnostics().created_scopes - scopes_before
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
    assert_false(rec_alive_in_window)
    assert_eq(diag_scopes_in_window, 0)
    assert_eq(results.length(), 7)
    for i = 0; i < results.length(); i = i + 1 {
      assert_eq(results[i], Err(ParentScopeDisposed))
    }
    assert_eq(keys_after_window, ["a", "b", "c"])
    assert_eq(mounts_delta, 0)
    assert_eq(updates_delta, 0)
    assert_eq(moves_delta, 0)
    assert_eq(unmounts_delta, 0)
    assert_eq(applied_batches_after, 0)
    assert_eq(scope_alloc_delta, 0)
    // 7 direct imperative calls rejected with ParentScopeDisposed; reactive src.set
    // is already pre-disarmed by @delta mark_subtree_disposing_raw.
    assert_eq(errors_in_window, 7)
    for i = 0; i < errors.length(); i = i + 1 {
      assert_eq(errors[i], ParentScopeDisposed)
    }
    assert_false(rec.is_alive())
    assert_true(rec.diagnostics().is_clean())
    src_scope.dispose()
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-01.1 [P0-1]: head-insert duplicate then splice(1, 1) self-heals without killing surviving ScopeIds or spurious updates" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
  })
  let updates : Array[(String, String, Int32)] = []
  let moves : Array[(String, Int32, Int32)] = []
  let unmounted : Array[String] = []
  let cleanups : Array[String] = []
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])

  // Deliberately omit item_eq (None) to also verify zero spurious on_update on untouched keys.
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(ctx) {
      item_atoms.set(ctx.key, ctx.item)
      index_atoms.set(ctx.key, ctx.index)
      let k = ctx.key
      ctx.scope.on_cleanup(fn() { cleanups.push(k) })
    },
    on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
    on_move=fn(k, old_idx, new_idx) { moves.push((k, old_idx, new_idx)) },
    on_unmount=fn(k, _) { unmounted.push(k) },
  ).unwrap()

  let sid_a = rec.entry("a").unwrap().scope_id
  let gen_a = rec.entry("a").unwrap().generation
  let sid_b = rec.entry("b").unwrap().scope_id
  let gen_b = rec.entry("b").unwrap().generation
  let sid_c = rec.entry("c").unwrap().scope_id
  let gen_c = rec.entry("c").unwrap().generation

  // Head-insert duplicate "a": rejected, accepted untouched, cursor tracks [a(A_NEW), a(A0), b(B0), c(C0)]
  assert_true(rec.is_cursor_in_sync())
  ignore(source.splice(0, 0, inserted=[row("a", "A_NEW")]))
  assert_eq(rec.last_error(), Some(DuplicateKey("a")))
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])
  assert_eq(unmounted.length(), 0)
  assert_eq(cleanups.length(), 0)

  // Delete old "a" at index 1 -> must NOT kill innocent "b" at accepted[1], must self-heal!
  let rejected_before = rec.stats().rejected_batches
  ignore(source.splice(1, 1, inserted=[]))
  assert_eq(rec.stats().rejected_batches, rejected_before)
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])
  assert_eq(unmounted.length(), 0)
  assert_eq(cleanups.length(), 0)
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("a").unwrap().generation, gen_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("b").unwrap().generation, gen_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(rec.entry("c").unwrap().generation, gen_c)
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A_NEW")
  assert_eq(updates, [("a", "A_NEW", 0)])
  assert_eq(rec.stats().total_updates, 1)
  assert_eq(moves.length(), 0)

  // Head-insert duplicate "b" then delete the newly inserted slot 0 -> heals with ZERO updates even when item_eq == None
  updates.clear()
  ignore(source.splice(0, 0, inserted=[row("b", "B_DUP")]))
  assert_eq(rec.last_error(), Some(DuplicateKey("b")))
  assert_false(rec.is_cursor_in_sync())
  let rejected_before_2 = rec.stats().rejected_batches
  ignore(source.splice(0, 1, inserted=[]))
  assert_eq(rec.stats().rejected_batches, rejected_before_2)
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])
  assert_eq(updates.length(), 0)
  assert_eq(rec.stats().total_updates, 1)
  assert_eq(moves.length(), 0)
  assert_eq(unmounted.length(), 0)

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [P0-1]: tail-insert duplicate then pop() or set(last, fresh) self-heals without InvalidPatch" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0")])
  })
  let updates : Array[(String, String, Int32)] = []
  let moves : Array[(String, Int32, Int32)] = []
  let unmounted : Array[String] = []
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
    on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
    on_move=fn(k, old_idx, new_idx) { moves.push((k, old_idx, new_idx)) },
    on_unmount=fn(k, _) { unmounted.push(k) },
  ).unwrap()

  let sid_a = rec.entry("a").unwrap().scope_id
  let sid_b = rec.entry("b").unwrap().scope_id

  // 1. Tail push duplicate -> pop() repairs without InvalidPatch and with zero spurious updates
  assert_true(rec.is_cursor_in_sync())
  source.push(row("a", "DUP"))
  assert_eq(rec.last_error(), Some(DuplicateKey("a")))
  assert_false(rec.is_cursor_in_sync())
  let rejected_before_pop = rec.stats().rejected_batches
  ignore(source.pop())
  assert_eq(rec.stats().rejected_batches, rejected_before_pop)
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(updates.length(), 0)
  assert_eq(rec.stats().total_updates, 0)
  assert_eq(moves.length(), 0)
  assert_eq(unmounted.length(), 0)

  // 2. Compound swap + tail push duplicate -> set(2, fresh) repairs without InvalidPatch, preserving ScopeIds & zero spurious updates
  rt.batch(fn() {
    source.swap(0, 1)
    source.push(row("a", "DUP2"))
  })
  assert_eq(rec.last_error(), Some(DuplicateKey("a")))
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b"])
  let rejected_before_set = rec.stats().rejected_batches
  source.set(2, row("c", "C0"))
  assert_eq(rec.stats().rejected_batches, rejected_before_set)
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["b", "a", "c"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_true(rec.contains_key("c"))
  assert_eq(updates.length(), 0)
  assert_eq(rec.stats().total_updates, 0)
  assert_eq(moves, [("b", 1, 0), ("a", 0, 1)])
  assert_eq(unmounted.length(), 0)

  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [P0-1]: multi-batch invalid -> still invalid -> valid repair preserves scopes and avoids spurious updates with item_eq == None" {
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
  let mounted : Array[String] = []
  let updates : Array[(String, String, Int32)] = []
  let moves : Array[(String, Int32, Int32)] = []
  let unmounted : Array[String] = []
  let cleanups : Array[String] = []
  let item_atoms : Map[String, @delta.Atom[TestRow]] = Map([])
  let index_atoms : Map[String, @delta.Atom[Int32]] = Map([])
  let error_observations : Array[(Array[String], Bool)] = []
  let rec_ref : Ref[@reconcile.KeyedReconciler[TestRow, String]?] = Ref(None)

  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(ctx) {
      mounted.push(ctx.key)
      item_atoms.set(ctx.key, ctx.item)
      index_atoms.set(ctx.key, ctx.index)
      let k = ctx.key
      ctx.scope.on_cleanup(fn() { cleanups.push(k) })
    },
    on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
    on_move=fn(k, old_idx, new_idx) { moves.push((k, old_idx, new_idx)) },
    on_unmount=fn(k, _) { unmounted.push(k) },
    on_error=fn(_) {
      match rec_ref.val {
        Some(r) => error_observations.push((r.keys(), r.is_cursor_in_sync()))
        None => ()
      }
    },
  ).unwrap()
  rec_ref.val = Some(rec)

  let sid_a = rec.entry("a").unwrap().scope_id
  let gen_a = rec.entry("a").unwrap().generation
  let sid_b = rec.entry("b").unwrap().scope_id
  let gen_b = rec.entry("b").unwrap().generation
  let sid_c = rec.entry("c").unwrap().scope_id
  let gen_c = rec.entry("c").unwrap().generation
  let scopes_before = rt.diagnostics().active_scopes
  mounted.clear()

  // Batch 1 (diverges): [a(A0), b(B0), c(C0), d(D0), a(A_DUP1)]
  source.push(row("a", "A_DUP1"))
  assert_eq(rec.last_error(), Some(DuplicateKey("a")))
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c", "d"])
  assert_eq(rt.diagnostics().active_scopes, scopes_before)
  assert_eq(error_observations, [(["a", "b", "c", "d"], false)])

  // Batch 2 (still invalid): swap(1, 2), update c -> C1, push transient "tmp" and second dup "b"
  // source becomes: [a(A0), c(C1), b(B0), d(D0), a(A_DUP1), tmp(TMP), b(B_DUP)]
  rt.batch(fn() {
    source.swap(1, 2)
    source.set(1, row("c", "C1"))
    source.push(row("tmp", "TMP"))
    source.push(row("b", "B_DUP"))
  })
  assert_true(rec.last_error() is Some(DuplicateKey(_)))
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c", "d"])
  assert_eq(rt.diagnostics().active_scopes, scopes_before)
  assert_eq(mounted.length(), 0)
  assert_eq(unmounted.length(), 0)

  // Batch 3 (still invalid): remove "tmp" and "b(B_DUP)", still leaving duplicate "a"
  // source becomes: [a(A0), c(C1), b(B0), d(D0), a(A_DUP1)]
  ignore(source.splice(5, 2, inserted=[]))
  assert_eq(rec.last_error(), Some(DuplicateKey("a")))
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c", "d"])
  assert_eq(rt.diagnostics().active_scopes, scopes_before)

  // Batch 4 (heals): delete old a(A0) at 0, replace d(D0) at new index 2 with e(E0)
  // source becomes: [c(C1), b(B0), e(E0), a(A_DUP1)]
  let rejected_before_heal = rec.stats().rejected_batches
  rt.batch(fn() {
    ignore(source.splice(0, 1, inserted=[]))
    source.set(2, row("e", "E0"))
  })
  assert_eq(rec.stats().rejected_batches, rejected_before_heal)
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["c", "b", "e", "a"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("a").unwrap().generation, gen_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("b").unwrap().generation, gen_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(rec.entry("c").unwrap().generation, gen_c)
  assert_true(rec.contains_key("e"))
  assert_false(rec.contains_key("d"))
  assert_false(rec.contains_key("tmp"))
  // Transient "tmp" was never mounted or unmounted; "e" mounted once; "d" unmounted once.
  assert_eq(mounted, ["e"])
  assert_eq(unmounted, ["d"])
  assert_eq(cleanups, ["d"])
  // Untouched surviving key "b" received ZERO spurious on_update despite item_eq == None!
  assert_eq(updates, [("c", "C1", 0), ("a", "A_DUP1", 3)])
  assert_eq(rec.stats().total_updates, 2)
  assert_eq(item_atoms.get("c").unwrap().peek().label, "C1")
  assert_eq(item_atoms.get("b").unwrap().peek().label, "B0")
  assert_eq(item_atoms.get("a").unwrap().peek().label, "A_DUP1")
  assert_eq(index_atoms.get("c").unwrap().peek(), 0)
  assert_eq(index_atoms.get("b").unwrap().peek(), 1)
  assert_eq(index_atoms.get("e").unwrap().peek(), 2)
  assert_eq(index_atoms.get("a").unwrap().peek(), 3)
  // "b" ended up back at index 1 so only "c" (2->0) and "a" (0->3) moved.
  assert_eq(moves, [("c", 2, 0), ("a", 0, 3)])

  rec_ref.val = None
  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-01.1 [P0-1]: manual apply_patches cursor healing, InvalidPatch rollback without polluting cursor, Clear/ReplaceAll healing, QueueScheduler & DISPOSING" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0"), row("c", "C0")])
  })
  let updates : Array[(String, String, Int32)] = []
  let unmounted : Array[String] = []
  let rec = @reconcile.KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
    on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
    on_unmount=fn(k, _) { unmounted.push(k) },
  ).unwrap()

  let sid_a = rec.entry("a").unwrap().scope_id
  let sid_b = rec.entry("b").unwrap().scope_id
  let sid_c = rec.entry("c").unwrap().scope_id

  // 1. Normal-state InvalidPatch must NOT diverge cursor
  assert_true(
    rec.apply_patches([
      @delta.ListPatch::Splice(start=0, delete_count=0, deleted=[], inserted=[
        row("z", "Z0"),
      ]),
      @delta.ListPatch::SetAt(
        index=99,
        old_value=row("x", "x"),
        new_value=row("oob", "OOB"),
      ),
    ])
    is Err(InvalidPatch(_)),
  )
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])

  // 2. Manual apply_patches diverges cursor: [a(A0), b(B0), c(C0), a(A_DUP)]
  assert_eq(
    rec.apply_patches([
      @delta.ListPatch::Splice(start=3, delete_count=0, deleted=[], inserted=[
        row("a", "A_DUP"),
      ]),
    ]),
    Err(DuplicateKey("a")),
  )
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])

  // 3. Diverged-state multi-patch InvalidPatch (Splice + Reorder + ReplaceAll + OOB SetAt)
  //    must roll back cursor cleanly without polluting it!
  assert_true(
    rec.apply_patches([
      @delta.ListPatch::Splice(start=1, delete_count=1, deleted=[], inserted=[
        row("x", "X0"),
      ]),
      @delta.ListPatch::Reorder(@delta.ReorderInfo::from_swap(0, 2, 1)),
      @delta.ListPatch::ReplaceAll(old_items=[], new_items=[row("p", "P0")]),
      @delta.ListPatch::SetAt(
        index=5,
        old_value=row("p", "P0"),
        new_value=row("q", "Q0"),
      ),
    ])
    is Err(InvalidPatch(_)),
  )
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])

  // Also test non-bijective Reorder while diverged
  assert_true(
    rec.apply_patches([
      @delta.ListPatch::Reorder(
        @delta.ReorderInfo::from_moves(Reorder, [(0, 1)]),
      ),
    ])
    is Err(InvalidPatch(_)),
  )
  assert_false(rec.is_cursor_in_sync())

  // 4. Prove cursor was NOT polluted: swap(0, 3) on exact 4-element cursor [a(A0), b(B0), c(C0), a(A_DUP)]
  //    then delete index 3 (old a(A0)) -> heals to [a(A_DUP), b(B0), c(C0)]!
  assert_eq(
    rec.apply_patches([
      @delta.ListPatch::Reorder(@delta.ReorderInfo::from_swap(0, 3, 1)),
      @delta.ListPatch::Splice(start=3, delete_count=1, deleted=[], inserted=[]),
    ]),
    Ok(()),
  )
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])
  assert_eq(rec.entry("a").unwrap().scope_id, sid_a)
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)
  assert_eq(rec.entry("c").unwrap().scope_id, sid_c)
  assert_eq(updates, [("a", "A_DUP", 0)])
  assert_eq(unmounted.length(), 0)

  // 5. Diverge via ReplaceAll with duplicate -> stays diverged -> heal via Splice
  assert_eq(
    rec.apply_patches([
      @delta.ListPatch::ReplaceAll(old_items=[], new_items=[
        row("m", "M0"),
        row("m", "M1"),
        row("b", "B1"),
      ]),
    ]),
    Err(DuplicateKey("m")),
  )
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])
  assert_eq(
    rec.apply_patches([
      @delta.ListPatch::Splice(start=0, delete_count=1, deleted=[], inserted=[]),
    ]),
    Ok(()),
  )
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["m", "b"])
  assert_eq(rec.entry("b").unwrap().scope_id, sid_b)

  // 6. Diverge then heal via Clear
  assert_eq(
    rec.apply_patches([
      @delta.ListPatch::Splice(start=0, delete_count=0, deleted=[], inserted=[
        row("m", "M_DUP"),
      ]),
    ]),
    Err(DuplicateKey("m")),
  )
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.apply_patches([@delta.ListPatch::Clear(deleted=[])]), Ok(()))
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), [])
  assert_eq(rec.length(), 0)

  // 7. Dispose directly while diverged -> clean zero-leak diagnostics
  assert_eq(
    rec.apply_patches([
      @delta.ListPatch::ReplaceAll(old_items=[], new_items=[
        row("x", "X0"),
        row("x", "X1"),
      ]),
    ]),
    Err(DuplicateKey("x")),
  )
  assert_false(rec.is_cursor_in_sync())
  rec.dispose()
  owner.dispose()
  assert_true(rec.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())

  // 8. QueueScheduler wave-1 divergence + wave-2 self-heal
  let owner_q = rt.create_scope()
  let src_q = owner_q.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0")])
  })
  let sched = @delta.QueueScheduler::new()
  let q_updates : Array[String] = []
  let rec_q = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=owner_q,
    source=src_q,
    key_of=fn(r) { r.id },
    scheduler=sched,
    mount=fn(_) { () },
    on_update=fn(k, _, _) { q_updates.push(k) },
  ).unwrap()
  let q_sid_a = rec_q.entry("a").unwrap().scope_id
  let q_sid_b = rec_q.entry("b").unwrap().scope_id

  // Wave 1: head-insert duplicate "a"
  ignore(src_q.splice(0, 0, inserted=[row("a", "A_Q1")]))
  sched.flush()
  assert_eq(rec_q.last_error(), Some(DuplicateKey("a")))
  assert_false(rec_q.is_cursor_in_sync())
  assert_eq(rec_q.keys(), ["a", "b"])

  // Wave 2: delete old "a" at index 1 -> heals cleanly on flush!
  let q_rej_before = rec_q.stats().rejected_batches
  ignore(src_q.splice(1, 1, inserted=[]))
  sched.flush()
  assert_eq(rec_q.stats().rejected_batches, q_rej_before)
  assert_true(rec_q.is_cursor_in_sync())
  assert_eq(rec_q.keys(), ["a", "b"])
  assert_eq(rec_q.entry("a").unwrap().scope_id, q_sid_a)
  assert_eq(rec_q.entry("b").unwrap().scope_id, q_sid_b)
  assert_eq(q_updates, ["a"])
  owner_q.dispose()
  assert_true(rec_q.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())

  // 9. DISPOSING parent window while diverged: healing patch rejected with 0 allocations
  let gp = rt.create_scope()
  let parent = rt.try_create_child_scope(owner=gp).unwrap()
  let src_d_scope = rt.create_scope()
  let src_d = src_d_scope.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A0"), row("b", "B0")])
  })
  let rec_d = @reconcile.KeyedReconciler::try_new(
    rt,
    owner=parent,
    source=src_d,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
  ).unwrap()
  src_d.push(row("a", "DUP"))
  assert_false(rec_d.is_cursor_in_sync())

  let sib = rt.try_create_child_scope(owner=gp).unwrap()
  let mut heal_in_disposing : Result[Unit, @reconcile.ReconcileError[String]]? = None
  let mut alloc_delta : Int32 = -1
  sib.on_cleanup(fn() {
    let before = rt.diagnostics().created_scopes
    heal_in_disposing = Some(
      rec_d.apply_patches([
        @delta.ListPatch::SetAt(
          index=2,
          old_value=row("a", "DUP"),
          new_value=row("c", "C0"),
        ),
      ]),
    )
    alloc_delta = rt.diagnostics().created_scopes - before
  })
  gp.dispose()
  assert_eq(heal_in_disposing, Some(Err(ParentScopeDisposed)))
  assert_eq(alloc_delta, 0)
  assert_true(rec_d.diagnostics().is_clean())
  src_d_scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
