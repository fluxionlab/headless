///|
/// Structured error returned or reported by `KeyedReconciler` and
/// `TreeProjection` when initialization fails or an incoming mutation violates
/// lifecycle, uniqueness, or bounds invariants.
#derive(Eq, Debug)
pub(all) enum ReconcileError[K] {
  ParentScopeDisposed
  DuplicateKey(K)
  InvalidPatch(String)
  NodeNotFound(K)
  InvalidIndex(Int32)
}

///|
/// Retained resource counters exposed by `src/reconcile/` instances for
/// Perceus RC zero-leak verification alongside `@delta.Runtime::diagnostics()`.
#derive(Eq, Debug)
pub(all) struct RetainedDiagnostics {
  active_scopes : Int32
  active_entries : Int32
  active_subscriptions : Int32
  retained_closures : Int32
}

///|
/// Returns `true` iff every retained resource counter is strictly zero.
pub fn RetainedDiagnostics::is_clean(self : RetainedDiagnostics) -> Bool {
  self.active_scopes == 0 &&
  self.active_entries == 0 &&
  self.active_subscriptions == 0 &&
  self.retained_closures == 0
}

///|
/// Read-only inspection snapshot of a mounted entry inside `KeyedReconciler`.
#derive(Eq, Debug)
pub(all) struct MountedEntry {
  scope_id : @delta.ScopeId
  index : Int32
  generation : Int32
  is_alive : Bool
}

///|
/// Cumulative diagnostics and activity counters for `KeyedReconciler`.
#derive(Eq, Debug)
pub(all) struct ReconcilerStats {
  item_count : Int32
  mounted_count : Int32
  total_mounts : Int32
  total_updates : Int32
  total_moves : Int32
  total_unmounts : Int32
  applied_batches : Int32
  applied_patches : Int32
  rejected_batches : Int32
}

///|
/// Run-Once mount context delivered to `mount` when a unique key enters
/// `KeyedReconciler` inside its dedicated `@delta.OwnerScope`.
pub struct KeyedMountCtx[T, K] {
  key : K
  scope : @delta.OwnerScope
  item : @delta.Atom[T]
  index : @delta.Atom[Int32]
  runtime : @delta.Runtime
}
