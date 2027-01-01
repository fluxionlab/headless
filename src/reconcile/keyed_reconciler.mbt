///|
priv struct EntryRecord[T] {
  scope : @delta.OwnerScope
  item_atom : @delta.Atom[T]
  index_atom : @delta.Atom[Int32]
  mut index : Int32
  generation : Int32
}

///|
priv enum UndoOp[T, K] {
  UndoSplice(
    start~ : Int32,
    inserted_len~ : Int32,
    deleted_keys~ : Array[K],
    deleted_items~ : Array[T],
    deleted_epochs~ : Array[Int32],
  )
  UndoSetAt(index~ : Int32, old_key~ : K, old_item~ : T, old_epoch~ : Int32)
  UndoReorder(info~ : @delta.ReorderInfo)
  UndoReplaceAll(
    old_keys~ : Array[K],
    old_items~ : Array[T],
    old_epochs~ : Array[Int32],
  )
}

///|
/// Keyed batch-reconciling scope manager for `@delta.RxList[T]`.
///
/// Consumes all five `@delta.ListPatch` variants atomically with batch-end
/// deferred disposal: keys deleted and re-inserted within the same batch,
/// reordered, or updated in place preserve their existing `@delta.OwnerScope`
/// (`ScopeId`) and mounted instance without unmount/remount churn.
pub struct KeyedReconciler[T, K] {
  priv rt : @delta.Runtime
  priv scope : @delta.OwnerScope
  priv mut liveness : @delta.ScopedAction?
  priv mut source : @delta.RxList[T]?
  priv mut sub : @delta.PatchSubscription?
  priv mut key_of : ((T) -> K)?
  priv mut item_eq : ((T, T) -> Bool)?
  priv mut mount : ((KeyedMountCtx[T, K]) -> Unit)?
  priv mut on_update : ((K, T, Int32) -> Unit)?
  priv mut on_move : ((K, Int32, Int32) -> Unit)?
  priv mut on_unmount : ((K, @delta.ScopeId) -> Unit)?
  priv mut on_error : ((ReconcileError[K]) -> Unit)?
  priv mut keys : Array[K]
  priv mut items : Array[T]
  priv mut slot_epoch : Array[Int32]
  priv mut cursor_in_sync : Bool
  priv mut cursor_keys : Array[K]
  priv mut cursor_items : Array[T]
  priv mut cursor_epochs : Array[Int32]
  priv mut diverge_base_epoch : Int32
  priv entries : Map[K, EntryRecord[T]]
  priv mut batch_seq : Int32
  priv mut next_gen : Int32
  priv mut alive : Bool
  priv mut cleaned_up : Bool
  priv mut last_error : ReconcileError[K]?
  priv mut total_mounts : Int32
  priv mut total_updates : Int32
  priv mut total_moves : Int32
  priv mut total_unmounts : Int32
  priv mut applied_batches : Int32
  priv mut applied_patches : Int32
  priv mut rejected_batches : Int32
}

///|
/// Creates a `KeyedReconciler[T, K]` attached to `owner` via
/// `rt.try_create_child_scope(owner=owner)`.
///
/// Rejects disposed/disposing `owner` (with zero Arena allocations) and
/// duplicate initial keys atomically without leaving partial scopes behind.
pub fn[T, K : Hash + Eq] KeyedReconciler::try_new(
  rt : @delta.Runtime,
  owner~ : @delta.OwnerScope,
  source~ : @delta.RxList[T],
  key_of~ : (T) -> K,
  mount~ : (KeyedMountCtx[T, K]) -> Unit,
  item_eq? : (T, T) -> Bool,
  on_update? : (K, T, Int32) -> Unit,
  on_move? : (K, Int32, Int32) -> Unit,
  on_unmount? : (K, @delta.ScopeId) -> Unit,
  on_error? : (ReconcileError[K]) -> Unit,
  scheduler? : &@delta.Scheduler,
) -> Result[KeyedReconciler[T, K], ReconcileError[K]] {
  let reconciler_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let init_items = source.peek_array()
  let n = init_items.length()
  let init_keys : Array[K] = Array(capacity=n)
  let seen : Map[K, Unit] = Map([], capacity=n)
  for i = 0; i < n; i = i + 1 {
    let k = key_of(init_items[i])
    if seen.contains(k) {
      reconciler_scope.dispose()
      return Err(DuplicateKey(k))
    }
    seen.set(k, ())
    init_keys.push(k)
  }
  let child_scopes : Array[@delta.OwnerScope] = Array(capacity=n)
  for _i = 0; _i < n; _i = _i + 1 {
    match rt.try_create_child_scope(owner=reconciler_scope) {
      Some(cs) => child_scopes.push(cs)
      None => {
        reconciler_scope.dispose()
        return Err(ParentScopeDisposed)
      }
    }
  }
  let init_epochs : Array[Int32] = Array::make(n, 0)
  let liveness = @delta.ScopedAction::empty(rt, owner=reconciler_scope)
  let self : KeyedReconciler[T, K] = {
    rt,
    scope: reconciler_scope,
    liveness: Some(liveness),
    source: Some(source),
    sub: None,
    key_of: Some(key_of),
    item_eq,
    mount: Some(mount),
    on_update,
    on_move,
    on_unmount,
    on_error,
    keys: init_keys,
    items: init_items,
    slot_epoch: init_epochs,
    cursor_in_sync: true,
    cursor_keys: [],
    cursor_items: [],
    cursor_epochs: [],
    diverge_base_epoch: 0,
    entries: Map([], capacity=n),
    batch_seq: 0,
    next_gen: 1,
    alive: true,
    cleaned_up: false,
    last_error: None,
    total_mounts: 0,
    total_updates: 0,
    total_moves: 0,
    total_unmounts: 0,
    applied_batches: 0,
    applied_patches: 0,
    rejected_batches: 0,
  }
  reconciler_scope.on_cleanup(fn() { self.cleanup_resources() })
  rt.batch(fn() {
    for i = 0; i < n; i = i + 1 {
      if !self.is_parent_active() {
        break
      }
      let k = self.keys[i]
      let val = self.items[i]
      let cs = child_scopes[i]
      let gen = self.next_gen
      self.next_gen += 1
      let (item_atom, index_atom) = cs.with_scope(fn() {
        let ia = match self.item_eq {
          Some(eq) => @delta.Atom::new_with_eq(rt, val, eq)
          None => @delta.Atom::new_with_eq(rt, val, fn(_, _) { false })
        }
        let idxa = @delta.Atom::new(rt, i)
        (ia, idxa)
      })
      let rec : EntryRecord[T] = {
        scope: cs,
        item_atom,
        index_atom,
        index: i,
        generation: gen,
      }
      self.entries.set(k, rec)
      self.total_mounts += 1
      match self.mount {
        Some(mount_fn) =>
          cs.with_scope(fn() {
            mount_fn({
              key: k,
              scope: cs,
              item: item_atom,
              index: index_atom,
              runtime: rt,
            })
          })
        None => ()
      }
    }
  })
  if !self.is_parent_active() {
    self.dispose()
    return Err(ParentScopeDisposed)
  }
  let sub = reconciler_scope.with_scope(fn() {
    source.on_change(scheduler?, fn(patches) {
      ignore(self.apply_patches(patches))
    })
  })
  self.sub = Some(sub)
  Ok(self)
}

///|
fn[T, K] KeyedReconciler::cleanup_resources(
  self : KeyedReconciler[T, K],
) -> Unit {
  if self.cleaned_up {
    return
  }
  self.cleaned_up = true
  self.alive = false
  let unmount_cb = self.on_unmount
  let sub_opt = self.sub
  // Sever all references and closure slots first to break any Perceus RC cycles.
  self.sub = None
  self.liveness = None
  self.source = None
  self.key_of = None
  self.item_eq = None
  self.mount = None
  self.on_update = None
  self.on_move = None
  self.on_unmount = None
  self.on_error = None
  match sub_opt {
    Some(s) => s.dispose()
    None => ()
  }
  let drained : Array[(K, EntryRecord[T])] = Array(
    capacity=self.entries.length(),
  )
  self.entries.each(fn(k, rec) { drained.push((k, rec)) })
  self.entries.clear()
  self.keys.clear()
  self.keys.shrink_to_fit()
  self.items.clear()
  self.items.shrink_to_fit()
  self.slot_epoch.clear()
  self.slot_epoch.shrink_to_fit()
  self.cursor_keys.clear()
  self.cursor_keys.shrink_to_fit()
  self.cursor_items.clear()
  self.cursor_items.shrink_to_fit()
  self.cursor_epochs.clear()
  self.cursor_epochs.shrink_to_fit()
  self.cursor_in_sync = true
  self.diverge_base_epoch = 0
  for i = 0; i < drained.length(); i = i + 1 {
    let (k, rec) = drained[i]
    self.total_unmounts += 1
    match unmount_cb {
      Some(cb) => cb(k, rec.scope.id())
      None => ()
    }
    rec.scope.dispose()
  }
}

///|
/// Idempotently disposes this reconciler, its subscription, all child item
/// scopes, and clears every retained closure slot.
pub fn[T, K] KeyedReconciler::dispose(self : KeyedReconciler[T, K]) -> Unit {
  self.cleanup_resources()
  self.scope.dispose()
}

///|
/// Returns `true` iff this reconciler and its backing scope are active
/// (neither disposed nor currently disposing).
pub fn[T, K] KeyedReconciler::is_alive(self : KeyedReconciler[T, K]) -> Bool {
  self.is_parent_active()
}

///|
/// Returns `true` iff the upstream producer cursor mirror is currently
/// synchronized with the accepted mounted key sequence (not diverged by a
/// rejected `DuplicateKey` batch).
pub fn[T, K] KeyedReconciler::is_cursor_in_sync(
  self : KeyedReconciler[T, K],
) -> Bool {
  self.cursor_in_sync
}

///|
/// Returns the `OwnerScope` owned by this reconciler.
pub fn[T, K] KeyedReconciler::scope(
  self : KeyedReconciler[T, K],
) -> @delta.OwnerScope {
  self.scope
}

///|
/// Returns the current number of reconciled items.
pub fn[T, K] KeyedReconciler::length(self : KeyedReconciler[T, K]) -> Int32 {
  self.keys.length()
}

///|
/// Returns a snapshot copy of the current ordered key list.
pub fn[T, K] KeyedReconciler::keys(self : KeyedReconciler[T, K]) -> Array[K] {
  self.keys.copy()
}

///|
/// Returns the key currently residing at `index`, or `None` if out of bounds.
pub fn[T, K] KeyedReconciler::key_at(
  self : KeyedReconciler[T, K],
  index : Int32,
) -> K? {
  if index < 0 || index >= self.keys.length() {
    None
  } else {
    Some(self.keys[index])
  }
}

///|
/// Returns the read-only `MountedEntry` snapshot for `key`, if mounted.
pub fn[T, K : Hash + Eq] KeyedReconciler::entry(
  self : KeyedReconciler[T, K],
  key : K,
) -> MountedEntry? {
  match self.entries.get(key) {
    Some(rec) =>
      Some({
        scope_id: rec.scope.id(),
        index: rec.index,
        generation: rec.generation,
        is_alive: rec.scope.is_alive(),
      })
    None => None
  }
}

///|
/// Returns `true` iff `key` is currently mounted in this reconciler.
pub fn[T, K : Hash + Eq] KeyedReconciler::contains_key(
  self : KeyedReconciler[T, K],
  key : K,
) -> Bool {
  self.entries.contains(key)
}

///|
/// Returns the most recent `ReconcileError[K]` recorded by a rejected batch.
pub fn[T, K] KeyedReconciler::last_error(
  self : KeyedReconciler[T, K],
) -> ReconcileError[K]? {
  self.last_error
}

///|
/// Clears `last_error`.
pub fn[T, K] KeyedReconciler::clear_error(self : KeyedReconciler[T, K]) -> Unit {
  self.last_error = None
}

///|
/// Returns cumulative reconciler activity counters.
pub fn[T, K] KeyedReconciler::stats(
  self : KeyedReconciler[T, K],
) -> ReconcilerStats {
  {
    item_count: self.keys.length(),
    mounted_count: self.entries.length(),
    total_mounts: self.total_mounts,
    total_updates: self.total_updates,
    total_moves: self.total_moves,
    total_unmounts: self.total_unmounts,
    applied_batches: self.applied_batches,
    applied_patches: self.applied_patches,
    rejected_batches: self.rejected_batches,
  }
}

///|
/// Returns retained resource diagnostics for zero-leak verification.
pub fn[T, K] KeyedReconciler::diagnostics(
  self : KeyedReconciler[T, K],
) -> RetainedDiagnostics {
  let own_scope_alive = if self.is_alive() { 1 } else { 0 }
  let active_entries = self.entries.length()
  let active_scopes = if own_scope_alive == 1 { 1 + active_entries } else { 0 }
  let active_subscriptions = match self.sub {
    Some(s) => if s.is_alive() { 1 } else { 0 }
    None => 0
  }
  let mut retained_closures : Int32 = 0
  if self.key_of is Some(_) {
    retained_closures += 1
  }
  if self.item_eq is Some(_) {
    retained_closures += 1
  }
  if self.mount is Some(_) {
    retained_closures += 1
  }
  if self.on_update is Some(_) {
    retained_closures += 1
  }
  if self.on_move is Some(_) {
    retained_closures += 1
  }
  if self.on_unmount is Some(_) {
    retained_closures += 1
  }
  if self.on_error is Some(_) {
    retained_closures += 1
  }
  { active_scopes, active_entries, active_subscriptions, retained_closures, }
}

///|
fn[T, K] KeyedReconciler::record_error(
  self : KeyedReconciler[T, K],
  err : ReconcileError[K],
) -> Result[Unit, ReconcileError[K]] {
  self.rejected_batches += 1
  self.last_error = Some(err)
  match self.on_error {
    Some(cb) => cb(err)
    None => ()
  }
  Err(err)
}

///|
fn[T, K] rollback_arrays(
  keys : Array[K],
  items : Array[T],
  epochs : Array[Int32],
  undo_ops : Array[UndoOp[T, K]],
) -> (Array[K], Array[T], Array[Int32]) {
  let mut ks = keys
  let mut its = items
  let mut eps = epochs
  for i = undo_ops.length() - 1; i >= 0; i = i - 1 {
    match undo_ops[i] {
      UndoSplice(
        start~,
        inserted_len~,
        deleted_keys~,
        deleted_items~,
        deleted_epochs~,
      ) => {
        splice_array_in_place(ks, start, inserted_len, deleted_keys)
        splice_array_in_place(its, start, inserted_len, deleted_items)
        splice_array_in_place(eps, start, inserted_len, deleted_epochs)
      }
      UndoSetAt(index~, old_key~, old_item~, old_epoch~) => {
        ks[index] = old_key
        its[index] = old_item
        eps[index] = old_epoch
      }
      UndoReorder(info~) => {
        let inv = invert_reorder_info(info)
        inv.apply_to_array(ks)
        inv.apply_to_array(its)
        inv.apply_to_array(eps)
      }
      UndoReplaceAll(old_keys~, old_items~, old_epochs~) => {
        ks = old_keys
        its = old_items
        eps = old_epochs
      }
    }
  }
  (ks, its, eps)
}

///|
/// Re-aligns this reconciler with the current snapshot of its source `RxList`
/// using `ReplaceAll` semantics, preserving existing scopes for surviving keys.
pub fn[T, K : Hash + Eq] KeyedReconciler::resync(
  self : KeyedReconciler[T, K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  match self.source {
    Some(src) =>
      self.apply_patches([
        @delta.ListPatch::ReplaceAll(old_items=[], new_items=src.peek_array()),
      ])
    None => self.record_error(ParentScopeDisposed)
  }
}

///|
fn[T, K] KeyedReconciler::is_parent_active(
  self : KeyedReconciler[T, K],
) -> Bool {
  if !self.alive || self.cleaned_up {
    return false
  }
  match self.liveness {
    Some(s) => s.is_alive()
    None => false
  }
}

///|
/// Atomically applies a batch of `@delta.ListPatch[T]` operations using the
/// three-phase protocol:
/// 1. Reversible dry-run validation (bounds, bijection, net key uniqueness).
/// 2. Atomic child `OwnerScope` allocation via `rt.try_create_child_scope`.
/// 3. Single `rt.batch` commit (mount -> update -> move -> batch-end dispose).
pub fn[T, K : Hash + Eq] KeyedReconciler::apply_patches(
  self : KeyedReconciler[T, K],
  patches : Array[@delta.ListPatch[T]],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let patch_count = patches.length()
  if patch_count == 0 {
    return Ok(())
  }
  let key_of = match self.key_of {
    Some(f) => f
    None => return self.record_error(ParentScopeDisposed)
  }
  if self.batch_seq == 2147483647 {
    for i = 0; i < self.slot_epoch.length(); i = i + 1 {
      self.slot_epoch[i] = 0
    }
    if !self.cursor_in_sync {
      let base = self.diverge_base_epoch
      for i = 0; i < self.cursor_epochs.length(); i = i + 1 {
        self.cursor_epochs[i] = if self.cursor_epochs[i] > base { 1 } else { 0 }
      }
      self.diverge_base_epoch = 0
      self.batch_seq = 1
    } else {
      self.diverge_base_epoch = 0
      self.batch_seq = 0
    }
  }
  self.batch_seq += 1
  let epoch = self.batch_seq

  // Phase 1: Reversible dry-run on working sequence (accepted when in-sync,
  // cursor mirror when diverged) + O(|Δ|) tracking on the in-sync fast path.
  let was_in_sync = self.cursor_in_sync
  let mut work_keys = if was_in_sync { self.keys } else { self.cursor_keys }
  let mut work_items = if was_in_sync { self.items } else { self.cursor_items }
  let mut work_epochs = if was_in_sync {
    self.slot_epoch
  } else {
    self.cursor_epochs
  }
  let undo_ops : Array[UndoOp[T, K]] = Array(capacity=patch_count)
  let key_delta : Map[K, Int32] = Map([])
  let touched_keys : Array[K] = []
  let dirty_indices : Array[Int32] = []
  let mut dirty_from : Int32 = work_keys.length()
  let mut had_full_reset = false

  let rollback_work = fn() {
    let (rk, ri, re) = rollback_arrays(
      work_keys, work_items, work_epochs, undo_ops,
    )
    if was_in_sync {
      self.keys = rk
      self.items = ri
      self.slot_epoch = re
    } else {
      self.cursor_keys = rk
      self.cursor_items = ri
      self.cursor_epochs = re
    }
  }

  let add_delta = fn(k : K, d : Int32) {
    match key_delta.get(k) {
      Some(prev) => key_delta.set(k, prev + d)
      None => {
        key_delta.set(k, d)
        touched_keys.push(k)
      }
    }
  }

  for p_idx = 0; p_idx < patch_count; p_idx = p_idx + 1 {
    let cur_len = work_keys.length()
    match patches[p_idx] {
      Splice(start~, delete_count~, deleted=_, inserted~) => {
        if start < 0 || start > cur_len {
          rollback_work()
          return self.record_error(InvalidPatch("splice start out of range"))
        }
        if delete_count < 0 || delete_count > cur_len - start {
          rollback_work()
          return self.record_error(
            InvalidPatch("splice delete_count out of range"),
          )
        }
        let ins_len = inserted.length()
        if delete_count == 0 && ins_len == 0 {
          continue
        }
        let del_keys : Array[K] = Array(capacity=delete_count)
        let del_items : Array[T] = Array(capacity=delete_count)
        let del_epochs : Array[Int32] = Array(capacity=delete_count)
        for i = 0; i < delete_count; i = i + 1 {
          let idx = start + i
          let dk = work_keys[idx]
          del_keys.push(dk)
          del_items.push(work_items[idx])
          del_epochs.push(work_epochs[idx])
          if was_in_sync && !had_full_reset {
            add_delta(dk, -1)
          }
        }
        let ins_keys : Array[K] = Array(capacity=ins_len)
        let ins_epochs : Array[Int32] = Array::make(ins_len, epoch)
        for i = 0; i < ins_len; i = i + 1 {
          let ik = key_of(inserted[i])
          ins_keys.push(ik)
          if was_in_sync && !had_full_reset {
            add_delta(ik, 1)
          }
        }
        splice_array_in_place(work_keys, start, delete_count, ins_keys)
        splice_array_in_place(work_items, start, delete_count, inserted)
        splice_array_in_place(work_epochs, start, delete_count, ins_epochs)
        undo_ops.push(
          UndoSplice(
            start~,
            inserted_len=ins_len,
            deleted_keys=del_keys,
            deleted_items=del_items,
            deleted_epochs=del_epochs,
          ),
        )
        if was_in_sync {
          if delete_count == ins_len {
            for i = 0; i < ins_len; i = i + 1 {
              let slot = start + i
              if slot < dirty_from {
                dirty_indices.push(slot)
              }
            }
          } else if start < dirty_from {
            dirty_from = start
          }
        }
      }
      SetAt(index~, old_value=_, new_value~) => {
        if index < 0 || index >= cur_len {
          rollback_work()
          return self.record_error(InvalidPatch("set_at index out of range"))
        }
        let old_k = work_keys[index]
        let old_item = work_items[index]
        let old_epoch = work_epochs[index]
        let new_k = key_of(new_value)
        if was_in_sync && !had_full_reset && old_k != new_k {
          add_delta(old_k, -1)
          add_delta(new_k, 1)
        }
        work_keys[index] = new_k
        work_items[index] = new_value
        work_epochs[index] = epoch
        undo_ops.push(UndoSetAt(index~, old_key=old_k, old_item~, old_epoch~))
        if was_in_sync && index < dirty_from {
          dirty_indices.push(index)
        }
      }
      Reorder(info) => {
        match validate_reorder_info(info, cur_len) {
          Err(msg) => {
            rollback_work()
            return self.record_error(InvalidPatch(msg))
          }
          Ok(_) => ()
        }
        if info.moved_count == 0 {
          continue
        }
        info.apply_to_array(work_keys)
        info.apply_to_array(work_items)
        info.apply_to_array(work_epochs)
        undo_ops.push(UndoReorder(info~))
        if was_in_sync {
          info.for_each_moved_dest(fn(dest) {
            if dest < dirty_from {
              dirty_indices.push(dest)
            }
          })
        }
      }
      ReplaceAll(old_items=_, new_items~) => {
        let new_len = new_items.length()
        let new_keys : Array[K] = Array(capacity=new_len)
        let copied_items : Array[T] = Array(capacity=new_len)
        for i = 0; i < new_len; i = i + 1 {
          let item = new_items[i]
          new_keys.push(key_of(item))
          copied_items.push(item)
        }
        let new_epochs : Array[Int32] = Array::make(new_len, epoch)
        undo_ops.push(
          UndoReplaceAll(
            old_keys=work_keys,
            old_items=work_items,
            old_epochs=work_epochs,
          ),
        )
        work_keys = new_keys
        work_items = copied_items
        work_epochs = new_epochs
        had_full_reset = true
        dirty_from = 0
      }
      Clear(deleted=_) => {
        undo_ops.push(
          UndoReplaceAll(
            old_keys=work_keys,
            old_items=work_items,
            old_epochs=work_epochs,
          ),
        )
        work_keys = []
        work_items = []
        work_epochs = []
        had_full_reset = true
        dirty_from = 0
      }
    }
  }

  // Validate final key uniqueness and classify added / removed keys.
  let final_len = work_keys.length()
  let added_keys : Array[K] = []
  let removed_keys : Array[K] = []
  if !was_in_sync || had_full_reset {
    let final_seen : Map[K, Unit] = Map([], capacity=final_len)
    for i = 0; i < final_len; i = i + 1 {
      let k = work_keys[i]
      if final_seen.contains(k) {
        if was_in_sync {
          self.cursor_keys = work_keys.copy()
          self.cursor_items = work_items.copy()
          self.cursor_epochs = work_epochs.copy()
          self.diverge_base_epoch = epoch - 1
          self.cursor_in_sync = false
          rollback_work()
        } else {
          self.cursor_keys = work_keys
          self.cursor_items = work_items
          self.cursor_epochs = work_epochs
        }
        return self.record_error(DuplicateKey(k))
      }
      final_seen.set(k, ())
      if !self.entries.contains(k) {
        added_keys.push(k)
      }
    }
    self.entries.each(fn(k, _) {
      if !final_seen.contains(k) {
        removed_keys.push(k)
      }
    })
  } else {
    for i = 0; i < touched_keys.length(); i = i + 1 {
      let k = touched_keys[i]
      let old_c : Int32 = if self.entries.contains(k) { 1 } else { 0 }
      let delta = key_delta.get(k).unwrap_or(0)
      let final_c = old_c + delta
      if final_c > 1 {
        self.cursor_keys = work_keys.copy()
        self.cursor_items = work_items.copy()
        self.cursor_epochs = work_epochs.copy()
        self.diverge_base_epoch = epoch - 1
        self.cursor_in_sync = false
        rollback_work()
        return self.record_error(DuplicateKey(k))
      }
      if final_c < 0 {
        rollback_work()
        return self.record_error(InvalidPatch("negative net key count"))
      }
      if final_c == 1 && old_c == 0 {
        added_keys.push(k)
      } else if final_c == 0 && old_c == 1 {
        removed_keys.push(k)
      }
    }
  }

  // Phase 2: Atomic child OwnerScope allocation for all genuinely new keys.
  if !self.is_parent_active() {
    rollback_work()
    return self.record_error(ParentScopeDisposed)
  }
  let new_scopes : Map[K, @delta.OwnerScope] = Map(
    [],
    capacity=added_keys.length(),
  )
  let allocated_scopes : Array[@delta.OwnerScope] = Array(
    capacity=added_keys.length(),
  )
  for i = 0; i < added_keys.length(); i = i + 1 {
    match self.rt.try_create_child_scope(owner=self.scope) {
      Some(cs) => {
        new_scopes.set(added_keys[i], cs)
        allocated_scopes.push(cs)
      }
      None => {
        for j = 0; j < allocated_scopes.length(); j = j + 1 {
          allocated_scopes[j].dispose()
        }
        rollback_work()
        return self.record_error(ParentScopeDisposed)
      }
    }
  }

  // Phase 3: Commit mounts, updates, moves, and batch-end deferred disposals.
  let update_threshold = if was_in_sync {
    epoch - 1
  } else {
    self.diverge_base_epoch
  }
  self.keys = work_keys
  self.items = work_items
  self.slot_epoch = work_epochs
  if !was_in_sync {
    self.cursor_keys = []
    self.cursor_items = []
    self.cursor_epochs = []
    self.cursor_in_sync = true
    self.diverge_base_epoch = 0
    dirty_from = 0
  }

  // Collect deduplicated affected slots in deterministic ascending index order.
  let low_slots : Array[Int32] = []
  if dirty_indices.length() > 0 && dirty_from > 0 {
    let seen_low : Map[Int32, Unit] = Map([], capacity=dirty_indices.length())
    for i = 0; i < dirty_indices.length(); i = i + 1 {
      let idx = dirty_indices[i]
      if idx >= 0 &&
        idx < dirty_from &&
        idx < final_len &&
        !seen_low.contains(idx) {
        seen_low.set(idx, ())
        low_slots.push(idx)
      }
    }
    if low_slots.length() > 1 {
      low_slots.sort()
    }
  }

  let mounts_to_run : Array[(K, Int32)] = []
  let updates_to_run : Array[(K, Int32)] = []
  let moves_to_run : Array[(K, Int32, Int32)] = []

  let inspect_slot = fn(idx : Int32) {
    let k = self.keys[idx]
    if new_scopes.contains(k) {
      mounts_to_run.push((k, idx))
    } else {
      match self.entries.get(k) {
        Some(rec) => {
          if self.slot_epoch[idx] > update_threshold {
            updates_to_run.push((k, idx))
          }
          if rec.index != idx {
            moves_to_run.push((k, rec.index, idx))
          }
        }
        None => ()
      }
    }
  }

  for i = 0; i < low_slots.length(); i = i + 1 {
    inspect_slot(low_slots[i])
  }
  let scan_start = if dirty_from < 0 { 0 } else { dirty_from }
  for idx = scan_start; idx < final_len; idx = idx + 1 {
    inspect_slot(idx)
  }

  self.applied_batches += 1
  self.applied_patches += patch_count

  self.rt.batch(fn() {
    // 1. Mount newly added keys.
    for i = 0; i < mounts_to_run.length(); i = i + 1 {
      if !self.is_parent_active() {
        return
      }
      let (k, idx) = mounts_to_run[i]
      match new_scopes.get(k) {
        Some(cs) => {
          let val = self.items[idx]
          let gen = self.next_gen
          self.next_gen += 1
          let (item_atom, index_atom) = cs.with_scope(fn() {
            let ia = match self.item_eq {
              Some(eq) => @delta.Atom::new_with_eq(self.rt, val, eq)
              None => @delta.Atom::new_with_eq(self.rt, val, fn(_, _) { false })
            }
            let idxa = @delta.Atom::new(self.rt, idx)
            (ia, idxa)
          })
          let rec : EntryRecord[T] = {
            scope: cs,
            item_atom,
            index_atom,
            index: idx,
            generation: gen,
          }
          self.entries.set(k, rec)
          self.total_mounts += 1
          match self.mount {
            Some(mount_fn) =>
              cs.with_scope(fn() {
                mount_fn({
                  key: k,
                  scope: cs,
                  item: item_atom,
                  index: index_atom,
                  runtime: self.rt,
                })
              })
            None => ()
          }
        }
        None => ()
      }
    }

    // Pre-sync entry index state for moved keys so on_update observes
    // consistent final indices when both value and position changed.
    for i = 0; i < moves_to_run.length(); i = i + 1 {
      if !self.is_parent_active() {
        return
      }
      let (k, _, new_idx) = moves_to_run[i]
      match self.entries.get(k) {
        Some(rec) => {
          rec.index = new_idx
          rec.index_atom.set(new_idx)
        }
        None => ()
      }
    }

    // 2. Update surviving keys whose slot received a new value in this batch.
    for i = 0; i < updates_to_run.length(); i = i + 1 {
      if !self.is_parent_active() {
        return
      }
      let (k, idx) = updates_to_run[i]
      match self.entries.get(k) {
        Some(rec) => {
          let new_val = self.items[idx]
          let changed = match self.item_eq {
            Some(eq) => !eq(rec.item_atom.peek(), new_val)
            None => true
          }
          if changed {
            rec.item_atom.set(new_val)
            self.total_updates += 1
            match self.on_update {
              Some(cb) => cb(k, new_val, idx)
              None => ()
            }
          }
        }
        None => ()
      }
    }

    // 3. Fire move notifications for surviving keys whose index changed.
    for i = 0; i < moves_to_run.length(); i = i + 1 {
      if !self.is_parent_active() {
        return
      }
      let (k, old_idx, new_idx) = moves_to_run[i]
      self.total_moves += 1
      match self.on_move {
        Some(cb) => cb(k, old_idx, new_idx)
        None => ()
      }
    }

    // 4. Batch-end deferred disposal for keys confirmed removed.
    for i = 0; i < removed_keys.length(); i = i + 1 {
      if !self.is_parent_active() {
        return
      }
      let k = removed_keys[i]
      match self.entries.get(k) {
        Some(rec) => {
          self.entries.remove(k)
          self.total_unmounts += 1
          let sid = rec.scope.id()
          match self.on_unmount {
            Some(cb) => cb(k, sid)
            None => ()
          }
          rec.scope.dispose()
        }
        None => ()
      }
    }
  })
  Ok(())
}
