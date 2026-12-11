///|
/// Flattened visible row projected from a hierarchical reactive tree, pairing
/// structural `depth : Int32` (`@delta` convention) with fine-grained expansion
/// state.
pub struct FlatTreeNode[K, T] {
  key : K
  value : T
  depth : Int32
  has_children : Bool
  is_expanded : @core.Atom[Bool]
}

///|
pub fn[K, T] FlatTreeNode::new(
  key : K,
  value : T,
  depth : Int32,
  has_children : Bool,
  is_expanded : @core.Atom[Bool],
) -> FlatTreeNode[K, T] {
  { key, value, depth, has_children, is_expanded }
}
