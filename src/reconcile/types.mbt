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

///|
/// Declarative input node used to initialize or incrementally insert subtrees
/// into `TreeProjection`.
pub(all) struct TreeNodeInput[T, K] {
  key : K
  data : T
  expanded : Bool
  children : Array[TreeNodeInput[T, K]]
}

///|
/// Constructs a `TreeNodeInput` with optional default `expanded = false` and
/// empty `children = []`.
pub fn[T, K] TreeNodeInput::new(
  key~ : K,
  data~ : T,
  expanded~ : Bool = false,
  children~ : Array[TreeNodeInput[T, K]] = [],
) -> TreeNodeInput[T, K] {
  { key, data, expanded, children, }
}

///|
/// Flattened visible tree row emitted into the target `@delta.RxList` by
/// `TreeProjection`.
///
/// Dynamic per-row metadata (`data`, `expanded`, `has_children`) are exposed as
/// fine-grained `@delta.Atom` instances owned by this node's dedicated child
/// `@delta.OwnerScope` (`scope_id`), avoiding `ListPatch::SetAt` row rebuilds
/// and guaranteeing deterministic disposal when the node is collapsed or
/// removed.
pub struct FlattenedTreeNode[T, K] {
  key : K
  parent : K?
  depth : Int32
  scope_id : @delta.ScopeId
  data : @delta.Atom[T]
  expanded : @delta.Atom[Bool]
  has_children : @delta.Atom[Bool]
}

///|
/// Read-only inspection snapshot of any node (visible or collapsed) stored in
/// `TreeProjection`'s authoritative tree table.
#derive(Eq, Debug)
pub(all) struct TreeNodeSnapshot[T, K] {
  key : K
  parent : K?
  data : T
  depth : Int32
  expanded : Bool
  has_children : Bool
  child_count : Int32
  visible : Bool
  scope_id : @delta.ScopeId?
}

///|
/// Cumulative diagnostics and activity counters for `TreeProjection`.
#derive(Eq, Debug)
pub(all) struct TreeProjectionStats {
  total_node_count : Int32
  visible_count : Int32
  total_splices : Int32
  expand_ops : Int32
  collapse_ops : Int32
  insert_ops : Int32
  remove_ops : Int32
  update_ops : Int32
  rejected_ops : Int32
}
