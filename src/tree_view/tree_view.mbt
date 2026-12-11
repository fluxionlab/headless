///|
/// Flattened visible row projected from a hierarchical reactive tree.
/// Dynamic metadata (`depth`, `has_children`, `is_expanded`) are exposed strictly
/// as read-only `@core.Computed` signals so:
/// 1) dynamic child count / depth updates never trigger `ListPatch::SetAt` row
///    tear-downs in Run-Once L3 hosts;
/// 2) callers can never call `.set(...)` on an internal `@set.RxSet::has` atom
///    and desynchronize `expanded_keys`.
pub struct FlatTreeNode[K, T] {
  key : K
  value : T
  depth : @core.Computed[Int32]
  has_children : @core.Computed[Bool]
  is_expanded : @core.Computed[Bool]
}

///|
pub fn[K, T] FlatTreeNode::new(
  key : K,
  value : T,
  depth : @core.Computed[Int32],
  has_children : @core.Computed[Bool],
  is_expanded : @core.Computed[Bool],
) -> FlatTreeNode[K, T] {
  { key, value, depth, has_children, is_expanded }
}
