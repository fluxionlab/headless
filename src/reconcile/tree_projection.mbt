///|
priv struct TreeNodeRecord[T, K] {
  mut data : T
  parent : K?
  children : Array[K]
  mut expanded : Bool
  depth : Int32
}

///|
priv struct VisibleNodeRecord[T, K] {
  scope : @delta.OwnerScope
  node : FlattenedTreeNode[T, K]
  mut rendered_expanded : Bool
  mut visible_index : Int32
}

///|
fn[K] tree_array_insert_at(arr : Array[K], index : Int32, value : K) -> Unit {
  let n = arr.length()
  arr.push(value)
  let mut i = n
  while i > index {
    arr[i] = arr[i - 1]
    i -= 1
  }
  arr[index] = value
}

///|
fn[K : Eq] tree_array_remove_first(arr : Array[K], target : K) -> Bool {
  let n = arr.length()
  let mut found : Int32 = -1
  for i = 0; i < n; i = i + 1 {
    if arr[i] == target {
      found = i
      break
    }
  }
  if found < 0 {
    return false
  }
  for i = found; i + 1 < n; i = i + 1 {
    arr[i] = arr[i + 1]
  }
  truncate_array_released(arr, n - 1)
  true
}

///|
/// Iteratively validates full-tree key uniqueness (including collapsed
/// subtrees) and builds node records using an explicit stack so arbitrarily
/// deep trees never overflow the call stack.
fn[T, K : Hash + Eq] parse_tree_inputs(
  inputs : Array[TreeNodeInput[T, K]],
  root_parent : K?,
  base_depth : Int32,
  root_visible : Bool,
  existing_nodes : Map[K, TreeNodeRecord[T, K]]?,
  expanded_override : @delta.RxSet[K]?,
) -> Result[
  (Map[K, TreeNodeRecord[T, K]], Array[K], Array[K], Array[K]),
  ReconcileError[K],
] {
  let parsed : Map[K, TreeNodeRecord[T, K]] = Map([])
  let top_keys : Array[K] = Array(capacity=inputs.length())
  let visible_keys : Array[K] = []
  let expanded_keys : Array[K] = []
  let stack : Array[(TreeNodeInput[T, K], K?, Int32, Bool)] = []

  let mut r = inputs.length() - 1
  while r >= 0 {
    stack.push((inputs[r], root_parent, base_depth, root_visible))
    r -= 1
  }

  while !stack.is_empty() {
    let (input, parent_k, depth, is_vis) = stack.pop().unwrap()
    if parsed.contains(input.key) {
      return Err(DuplicateKey(input.key))
    }
    match existing_nodes {
      Some(existing) =>
        if existing.contains(input.key) {
          return Err(DuplicateKey(input.key))
        }
      None => ()
    }
    let is_exp = match expanded_override {
      Some(ext) => ext.peek_has(input.key)
      None => input.expanded
    }
    let child_count = input.children.length()
    let child_keys : Array[K] = Array(capacity=child_count)
    for c = 0; c < child_count; c = c + 1 {
      child_keys.push(input.children[c].key)
    }
    parsed.set(input.key, {
      data: input.data,
      parent: parent_k,
      children: child_keys,
      expanded: is_exp,
      depth,
    })
    if depth == base_depth {
      top_keys.push(input.key)
    }
    if is_vis {
      visible_keys.push(input.key)
    }
    if is_exp {
      expanded_keys.push(input.key)
    }
    let children_vis = is_vis && is_exp
    let mut c = child_count - 1
    while c >= 0 {
      stack.push((input.children[c], Some(input.key), depth + 1, children_vis))
      c -= 1
    }
  }

  Ok((parsed, top_keys, visible_keys, expanded_keys))
}

///|
/// Explicit-stack iterative parser for domain tree objects accessed through
/// `key_of` / `children_of` / optional `is_expanded`. Calls `key_of` and
/// `children_of` strictly once per node.
fn[T, K : Hash + Eq] parse_tree_with_accessor(
  roots : Array[T],
  key_of : (T) -> K,
  children_of : (T) -> Array[T],
  is_expanded : ((T) -> Bool)?,
  root_parent : K?,
  base_depth : Int32,
  root_visible : Bool,
  existing_nodes : Map[K, TreeNodeRecord[T, K]]?,
  expanded_override : @delta.RxSet[K]?,
) -> Result[
  (Map[K, TreeNodeRecord[T, K]], Array[K], Array[K], Array[K]),
  ReconcileError[K],
] {
  let parsed : Map[K, TreeNodeRecord[T, K]] = Map([])
  let top_keys : Array[K] = Array(capacity=roots.length())
  let visible_keys : Array[K] = []
  let expanded_keys : Array[K] = []
  let stack : Array[(T, K, K?, Int32, Bool)] = []

  let root_pairs : Array[(T, K)] = Array(capacity=roots.length())
  for i = 0; i < roots.length(); i = i + 1 {
    let item = roots[i]
    root_pairs.push((item, key_of(item)))
  }
  let mut r = root_pairs.length() - 1
  while r >= 0 {
    let (item, k) = root_pairs[r]
    stack.push((item, k, root_parent, base_depth, root_visible))
    r -= 1
  }

  while !stack.is_empty() {
    let (item, k, parent_k, depth, is_vis) = stack.pop().unwrap()
    if parsed.contains(k) {
      return Err(DuplicateKey(k))
    }
    match existing_nodes {
      Some(existing) => if existing.contains(k) { return Err(DuplicateKey(k)) }
      None => ()
    }
    let is_exp = match expanded_override {
      Some(ext) => ext.peek_has(k)
      None =>
        match is_expanded {
          Some(f) => f(item)
          None => false
        }
    }
    let children = children_of(item)
    let child_count = children.length()
    let child_keys : Array[K] = Array(capacity=child_count)
    for c = 0; c < child_count; c = c + 1 {
      child_keys.push(key_of(children[c]))
    }
    parsed.set(k, {
      data: item,
      parent: parent_k,
      children: child_keys,
      expanded: is_exp,
      depth,
    })
    if depth == base_depth {
      top_keys.push(k)
    }
    if is_vis {
      visible_keys.push(k)
    }
    if is_exp {
      expanded_keys.push(k)
    }
    let children_vis = is_vis && is_exp
    let mut c = child_count - 1
    while c >= 0 {
      stack.push((children[c], child_keys[c], Some(k), depth + 1, children_vis))
      c -= 1
    }
  }

  Ok((parsed, top_keys, visible_keys, expanded_keys))
}

///|
/// Non-recursive hierarchical tree incremental flattening projection onto a
/// target `@delta.RxList[FlattenedTreeNode[T, K]]`.
///
/// Key invariants:
/// - All tree parsing, descendant collection, and subtree removals use explicit
///   stacks (zero recursion) so 5,000+ deep chains cannot overflow the stack.
/// - Expanding or collapsing a single visible node emits strictly one local
///   `ListPatch::Splice` covering `O(|Δ_visible|)` descendants with zero
///   `SetAt` / `ReplaceAll` churn on surviving siblings.
/// - Each visible node owns a dedicated child `@delta.OwnerScope` whose
///   `Atom`s are deterministically disposed the moment the node is collapsed,
///   removed, or the projection is disposed.
/// - When an external `expanded_keys : @delta.RxSet[K]` is supplied, it serves
///   as the authoritative initial and reactive source of truth for expanded
///   keys; otherwise an internal `RxSet[K]` owned by this projection is
///   initialized from the input nodes.
pub struct TreeProjection[T, K] {
  priv rt : @delta.Runtime
  priv scope : @delta.OwnerScope
  priv mut liveness : @delta.ScopedAction?
  priv target : @delta.RxList[FlattenedTreeNode[T, K]]
  priv owns_target : Bool
  priv expanded_set : @delta.RxSet[K]
  priv owns_expanded_set : Bool
  priv mut expanded_sub : @delta.PatchSubscription?
  priv mut data_eq : ((T, T) -> Bool)?
  priv mut on_error : ((ReconcileError[K]) -> Unit)?
  priv nodes : Map[K, TreeNodeRecord[T, K]]
  priv root_keys : Array[K]
  priv visible_keys : Array[K]
  priv visible_entries : Map[K, VisibleNodeRecord[T, K]]
  priv mut dirty_index_from : Int32
  priv mut index_relabel_steps : Int32
  priv expanded_filter : SelfExpandedPatchFilter[K]
  priv mut expanded_patch_apply_runs : Int32
  priv mut alive : Bool
  priv mut cleaned_up : Bool
  priv mut last_error : ReconcileError[K]?
  priv mut total_splices : Int32
  priv mut expand_ops : Int32
  priv mut collapse_ops : Int32
  priv mut insert_ops : Int32
  priv mut remove_ops : Int32
  priv mut update_ops : Int32
  priv mut rejected_ops : Int32
}

///|
fn[T, K : Hash + Eq] build_visible_nodes_for_keys(
  rt : @delta.Runtime,
  projection_scope : @delta.OwnerScope,
  nodes : Map[K, TreeNodeRecord[T, K]],
  data_eq : ((T, T) -> Bool)?,
  keys : Array[K],
) -> Result[
  (Array[VisibleNodeRecord[T, K]], Array[FlattenedTreeNode[T, K]]),
  ReconcileError[K],
] {
  let n = keys.length()
  let records : Array[VisibleNodeRecord[T, K]] = Array(capacity=n)
  let flattened : Array[FlattenedTreeNode[T, K]] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let k = keys[i]
    let rec = match nodes.get(k) {
      Some(r) => r
      None => {
        for j = records.length() - 1; j >= 0; j = j - 1 {
          records[j].scope.dispose()
        }
        return Err(NodeNotFound(k))
      }
    }
    let ns = match rt.try_create_child_scope(owner=projection_scope) {
      Some(s) => s
      None => {
        for j = records.length() - 1; j >= 0; j = j - 1 {
          records[j].scope.dispose()
        }
        return Err(ParentScopeDisposed)
      }
    }
    let (data_atom, expanded_atom, has_children_atom) = ns.with_scope(fn() {
      let da = match data_eq {
        Some(eq) => @delta.Atom::new_with_eq(rt, rec.data, eq)
        None => @delta.Atom::new_with_eq(rt, rec.data, fn(_, _) { false })
      }
      let ea = @delta.Atom::new(rt, rec.expanded)
      let ha = @delta.Atom::new(rt, !rec.children.is_empty())
      (da, ea, ha)
    })
    let flat : FlattenedTreeNode[T, K] = {
      key: k,
      parent: rec.parent,
      depth: rec.depth,
      scope_id: ns.id(),
      data: data_atom,
      expanded: expanded_atom,
      has_children: has_children_atom,
    }
    records.push({
      scope: ns,
      node: flat,
      rendered_expanded: rec.expanded,
      visible_index: 0,
    })
    flattened.push(flat)
  }
  Ok((records, flattened))
}

///|
fn[T, K : Hash + Eq] finish_tree_projection_init(
  rt : @delta.Runtime,
  owner : @delta.OwnerScope,
  parsed_nodes : Map[K, TreeNodeRecord[T, K]],
  root_keys : Array[K],
  init_visible_keys : Array[K],
  init_expanded_keys : Array[K],
  expanded_keys : @delta.RxSet[K]?,
  target : @delta.RxList[FlattenedTreeNode[T, K]]?,
  data_eq : ((T, T) -> Bool)?,
  scheduler : &@delta.Scheduler?,
  on_error : ((ReconcileError[K]) -> Unit)?,
) -> Result[TreeProjection[T, K], ReconcileError[K]] {
  // Acquire isolated child scope under owner (rejects disposed or DISPOSING owner with zero Arena slots).
  let projection_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }

  // Atomically allocate per-visible-node scopes and fine-grained Atoms.
  let (vis_records, init_flattened) = match
    build_visible_nodes_for_keys(
      rt, projection_scope, parsed_nodes, data_eq, init_visible_keys,
    ) {
    Ok(pair) => pair
    Err(err) => {
      projection_scope.dispose()
      return Err(err)
    }
  }

  let vis_entries : Map[K, VisibleNodeRecord[T, K]] = Map(
    [],
    capacity=init_visible_keys.length(),
  )
  for i = 0; i < init_visible_keys.length(); i = i + 1 {
    vis_records[i].visible_index = i
    vis_entries.set(init_visible_keys[i], vis_records[i])
  }

  // Create or bind target RxList.
  let (target_list, owns_target) = match target {
    Some(ext_target) => {
      if !ext_target.is_alive() || ext_target.is_readonly() {
        projection_scope.dispose()
        return Err(InvalidPatch("target RxList is disposed or readonly"))
      }
      if ext_target.peek_length() == 0 {
        if !init_flattened.is_empty() {
          ignore(ext_target.splice(0, 0, inserted=init_flattened))
        }
      } else {
        ext_target.replace_data(init_flattened)
      }
      (ext_target, false)
    }
    None => {
      let own_target = projection_scope.with_scope(fn() {
        @delta.rx_list(rt, init_flattened)
      })
      (own_target, true)
    }
  }

  // Create or bind expanded_keys RxSet.
  let (exp_set, owns_exp) = match expanded_keys {
    Some(ext_set) => {
      if !ext_set.is_alive() {
        if !owns_target &&
          target_list.is_alive() &&
          !target_list.is_readonly() &&
          target_list.peek_length() > 0 {
          target_list.clear()
        }
        projection_scope.dispose()
        return Err(InvalidPatch("expanded_keys RxSet is disposed"))
      }
      (ext_set, false)
    }
    None => {
      let own_set = projection_scope.with_scope(fn() {
        @delta.rx_set(rt, init_expanded_keys)
      })
      (own_set, true)
    }
  }

  let liveness = @delta.ScopedAction::empty(rt, owner=projection_scope)
  let self : TreeProjection[T, K] = {
    rt,
    scope: projection_scope,
    liveness: Some(liveness),
    target: target_list,
    owns_target,
    expanded_set: exp_set,
    owns_expanded_set: owns_exp,
    expanded_sub: None,
    data_eq,
    on_error,
    nodes: parsed_nodes,
    root_keys,
    visible_keys: init_visible_keys,
    visible_entries: vis_entries,
    dirty_index_from: init_visible_keys.length(),
    index_relabel_steps: 0,
    expanded_filter: SelfExpandedPatchFilter::new(),
    expanded_patch_apply_runs: 0,
    alive: true,
    cleaned_up: false,
    last_error: None,
    total_splices: 0,
    expand_ops: 0,
    collapse_ops: 0,
    insert_ops: 0,
    remove_ops: 0,
    update_ops: 0,
    rejected_ops: 0,
  }

  projection_scope.on_cleanup(fn() { self.cleanup_resources() })

  if !self.is_parent_active() {
    self.dispose()
    return Err(ParentScopeDisposed)
  }

  let sub = projection_scope.with_scope(fn() {
    exp_set.on_change(scheduler?, fn(patches) {
      match
        self.expanded_filter.filter_incoming(patches, fn(k) {
          match self.nodes.get(k) {
            Some(rec) => Some(rec.expanded)
            None => None
          }
        }) {
        Some(effective) => ignore(self.apply_expanded_patches(effective))
        None => ()
      }
    })
  })
  self.expanded_sub = Some(sub)

  Ok(self)
}

///|
/// Creates a `TreeProjection[T, K]` from declarative `TreeNodeInput[T, K]`
/// roots attached to `owner` via `rt.try_create_child_scope(owner=owner)`.
///
/// Atomically validates external `target`/`expanded_keys` liveness &
/// writability and full-tree key uniqueness (including collapsed subtrees)
/// before allocating any `OwnerScope`.
///
/// Initial expansion merge policy:
/// - When `expanded_keys` is `Some(ext_set)`, `ext_set` is the single source of
///   truth (`node.expanded = ext_set.peek_has(key)`).
/// - When `expanded_keys` is `None`, each `TreeNodeInput.expanded` initializes
///   an internal `RxSet[K]` owned by this projection.
pub fn[T, K : Hash + Eq] TreeProjection::try_new(
  rt : @delta.Runtime,
  owner~ : @delta.OwnerScope,
  roots~ : Array[TreeNodeInput[T, K]],
  expanded_keys? : @delta.RxSet[K],
  target? : @delta.RxList[FlattenedTreeNode[T, K]],
  data_eq? : (T, T) -> Bool,
  scheduler? : &@delta.Scheduler,
  on_error? : (ReconcileError[K]) -> Unit,
) -> Result[TreeProjection[T, K], ReconcileError[K]] {
  match target {
    Some(ext_target) =>
      if !ext_target.is_alive() || ext_target.is_readonly() {
        return Err(InvalidPatch("target RxList is disposed or readonly"))
      }
    None => ()
  }
  match expanded_keys {
    Some(ext_set) =>
      if !ext_set.is_alive() {
        return Err(InvalidPatch("expanded_keys RxSet is disposed"))
      }
    None => ()
  }
  let (parsed_nodes, root_keys, init_visible_keys, init_expanded_keys) = match
    parse_tree_inputs(roots, None, 0, true, None, expanded_keys) {
    Ok(res) => res
    Err(err) => return Err(err)
  }
  finish_tree_projection_init(
    rt, owner, parsed_nodes, root_keys, init_visible_keys, init_expanded_keys, expanded_keys,
    target, data_eq, scheduler, on_error,
  )
}

///|
/// Creates a `TreeProjection[T, K]` from domain root values using explicit
/// `key_of`, `children_of`, and optional `is_expanded` accessors without
/// recursion.
///
/// Follows the exact same validation, initial expansion authority, and scope
/// ownership rules as `TreeProjection::try_new`.
pub fn[T, K : Hash + Eq] TreeProjection::try_new_with_accessor(
  rt : @delta.Runtime,
  owner~ : @delta.OwnerScope,
  roots~ : Array[T],
  key_of~ : (T) -> K,
  children_of~ : (T) -> Array[T],
  is_expanded? : (T) -> Bool,
  expanded_keys? : @delta.RxSet[K],
  target? : @delta.RxList[FlattenedTreeNode[T, K]],
  data_eq? : (T, T) -> Bool,
  scheduler? : &@delta.Scheduler,
  on_error? : (ReconcileError[K]) -> Unit,
) -> Result[TreeProjection[T, K], ReconcileError[K]] {
  match target {
    Some(ext_target) =>
      if !ext_target.is_alive() || ext_target.is_readonly() {
        return Err(InvalidPatch("target RxList is disposed or readonly"))
      }
    None => ()
  }
  match expanded_keys {
    Some(ext_set) =>
      if !ext_set.is_alive() {
        return Err(InvalidPatch("expanded_keys RxSet is disposed"))
      }
    None => ()
  }
  let (parsed_nodes, root_keys, init_visible_keys, init_expanded_keys) = match
    parse_tree_with_accessor(
      roots,
      key_of,
      children_of,
      is_expanded,
      None,
      0,
      true,
      None,
      expanded_keys,
    ) {
    Ok(res) => res
    Err(err) => return Err(err)
  }
  finish_tree_projection_init(
    rt, owner, parsed_nodes, root_keys, init_visible_keys, init_expanded_keys, expanded_keys,
    target, data_eq, scheduler, on_error,
  )
}

///|
fn[T, K] TreeProjection::cleanup_resources(self : TreeProjection[T, K]) -> Unit {
  if self.cleaned_up {
    return
  }
  self.cleaned_up = true
  self.alive = false
  let sub_opt = self.expanded_sub
  // Sever all closure slots and subscription references first to break Perceus RC cycles.
  self.expanded_sub = None
  self.expanded_filter.clear()
  self.liveness = None
  self.data_eq = None
  self.on_error = None
  match sub_opt {
    Some(s) => s.dispose()
    None => ()
  }
  // If target was supplied externally, clear its contents without disposing the external list.
  if !self.owns_target &&
    self.target.is_alive() &&
    !self.target.is_readonly() &&
    self.target.peek_length() > 0 {
    self.target.clear()
  }
  let drained_scopes : Array[@delta.OwnerScope] = Array(
    capacity=self.visible_entries.length(),
  )
  self.visible_entries.each(fn(_k, rec) { drained_scopes.push(rec.scope) })
  self.visible_entries.clear()
  self.visible_keys.clear()
  self.visible_keys.shrink_to_fit()
  self.dirty_index_from = 0
  self.nodes.clear()
  self.root_keys.clear()
  self.root_keys.shrink_to_fit()
  for i = 0; i < drained_scopes.length(); i = i + 1 {
    drained_scopes[i].dispose()
  }
}

///|
/// Idempotently disposes this projection, its subscription, all per-node child
/// scopes, and clears every retained closure slot.
///
/// External `target` lists have their contents cleared without disposing the
/// external list itself; internally owned `target` and `expanded_keys` are
/// disposed together with this projection's `OwnerScope`.
pub fn[T, K] TreeProjection::dispose(self : TreeProjection[T, K]) -> Unit {
  self.cleanup_resources()
  self.scope.dispose()
}

///|
/// Returns `true` iff this projection and its backing scope are active
/// (neither disposed nor currently disposing).
pub fn[T, K] TreeProjection::is_alive(self : TreeProjection[T, K]) -> Bool {
  self.is_parent_active()
}

///|
/// Returns the `OwnerScope` owned by this projection.
pub fn[T, K] TreeProjection::scope(
  self : TreeProjection[T, K],
) -> @delta.OwnerScope {
  self.scope
}

///|
/// Returns the target `@delta.RxList[FlattenedTreeNode[T, K]]` projected into
/// by this projection.
pub fn[T, K] TreeProjection::target(
  self : TreeProjection[T, K],
) -> @delta.RxList[FlattenedTreeNode[T, K]] {
  self.target
}

///|
/// Returns the reactive `@delta.RxSet[K]` backing expanded node keys (either
/// the externally supplied set or the projection-owned set).
pub fn[T, K] TreeProjection::expanded_keys(
  self : TreeProjection[T, K],
) -> @delta.RxSet[K] {
  self.expanded_set
}

///|
/// Returns total number of nodes in the authoritative full tree (visible +
/// collapsed).
pub fn[T, K] TreeProjection::node_count(self : TreeProjection[T, K]) -> Int32 {
  self.nodes.length()
}

///|
/// Returns current number of visible flattened nodes projected into `target`.
pub fn[T, K] TreeProjection::visible_count(
  self : TreeProjection[T, K],
) -> Int32 {
  self.visible_keys.length()
}

///|
/// Returns `true` iff `key` exists anywhere in the full tree (visible or
/// collapsed).
pub fn[T, K : Hash + Eq] TreeProjection::contains_key(
  self : TreeProjection[T, K],
  key : K,
) -> Bool {
  self.nodes.contains(key)
}

///|
/// Returns `true` iff `key` is currently visible in the flattened projection.
pub fn[T, K : Hash + Eq] TreeProjection::is_visible(
  self : TreeProjection[T, K],
  key : K,
) -> Bool {
  self.visible_entries.contains(key)
}

///|
/// Returns `true` iff `key` exists in the tree and its authoritative state is
/// expanded (even if currently hidden under a collapsed ancestor).
pub fn[T, K : Hash + Eq] TreeProjection::is_expanded(
  self : TreeProjection[T, K],
  key : K,
) -> Bool {
  match self.nodes.get(key) {
    Some(rec) => rec.expanded
    None => false
  }
}

///|
/// Returns a defensive copy of currently visible keys in flattened DFS order.
pub fn[T, K] TreeProjection::visible_keys(
  self : TreeProjection[T, K],
) -> Array[K] {
  self.visible_keys.copy()
}

///|
/// Returns the visible key at `index`, or `None` if out of bounds.
pub fn[T, K] TreeProjection::visible_key_at(
  self : TreeProjection[T, K],
  index : Int32,
) -> K? {
  if index < 0 || index >= self.visible_keys.length() {
    None
  } else {
    Some(self.visible_keys[index])
  }
}

///|
/// Lazily synchronizes cached `visible_index` fields for the dirty suffix
/// `[dirty_index_from, visible_keys.length())`. Returns in O(1) with zero
/// relabel steps when the index cache is already clean.
fn[T, K : Hash + Eq] TreeProjection::ensure_visible_indices_synced(
  self : TreeProjection[T, K],
) -> Unit {
  let len = self.visible_keys.length()
  if self.dirty_index_from >= len {
    self.dirty_index_from = len
    return
  }
  let mut steps = self.index_relabel_steps
  let mut i = if self.dirty_index_from < 0 { 0 } else { self.dirty_index_from }
  while i < len {
    match self.visible_entries.get(self.visible_keys[i]) {
      Some(vis) => vis.visible_index = i
      None => ()
    }
    steps += 1
    self.index_relabel_steps = steps
    i += 1
  }
  self.dirty_index_from = len
}

///|
/// Returns the current index of `key` in the flattened visible list, or `None`
/// if `key` is hidden or absent. Runs in O(1) when the visible index cache is
/// synced (amortized O(1) across queries after lazy suffix relabeling).
pub fn[T, K : Hash + Eq] TreeProjection::visible_index_of(
  self : TreeProjection[T, K],
  key : K,
) -> Int32? {
  match self.visible_entries.get(key) {
    Some(vis) => {
      if self.dirty_index_from < self.visible_keys.length() {
        self.ensure_visible_indices_synced()
      }
      Some(vis.visible_index)
    }
    None => None
  }
}

///|
/// Returns the `ScopeId` of `key`'s dedicated visible node scope, or `None` if
/// `key` is collapsed/hidden or absent.
pub fn[T, K : Hash + Eq] TreeProjection::visible_scope_id(
  self : TreeProjection[T, K],
  key : K,
) -> @delta.ScopeId? {
  match self.visible_entries.get(key) {
    Some(vis) => Some(vis.node.scope_id)
    None => None
  }
}

///|
/// Returns a read-only snapshot of `key` from the authoritative full-tree table.
pub fn[T, K : Hash + Eq] TreeProjection::node_snapshot(
  self : TreeProjection[T, K],
  key : K,
) -> TreeNodeSnapshot[T, K]? {
  match self.nodes.get(key) {
    Some(rec) => {
      let (visible, scope_id) = match self.visible_entries.get(key) {
        Some(vis) => (true, Some(vis.node.scope_id))
        None => (false, None)
      }
      Some({
        key,
        parent: rec.parent,
        data: rec.data,
        depth: rec.depth,
        expanded: rec.expanded,
        has_children: !rec.children.is_empty(),
        child_count: rec.children.length(),
        visible,
        scope_id,
      })
    }
    None => None
  }
}

///|
/// Returns the most recent `ReconcileError[K]` recorded by a rejected operation.
pub fn[T, K] TreeProjection::last_error(
  self : TreeProjection[T, K],
) -> ReconcileError[K]? {
  self.last_error
}

///|
/// Clears `last_error`.
pub fn[T, K] TreeProjection::clear_error(self : TreeProjection[T, K]) -> Unit {
  self.last_error = None
}

///|
/// Returns cumulative projection diagnostics and activity counters.
pub fn[T, K] TreeProjection::stats(
  self : TreeProjection[T, K],
) -> TreeProjectionStats {
  {
    total_node_count: self.nodes.length(),
    visible_count: self.visible_keys.length(),
    total_splices: self.total_splices,
    expand_ops: self.expand_ops,
    collapse_ops: self.collapse_ops,
    insert_ops: self.insert_ops,
    remove_ops: self.remove_ops,
    update_ops: self.update_ops,
    rejected_ops: self.rejected_ops,
  }
}

///|
/// Returns retained resource diagnostics for Perceus RC zero-leak verification.
pub fn[T, K] TreeProjection::diagnostics(
  self : TreeProjection[T, K],
) -> RetainedDiagnostics {
  let own_scope_alive = if self.is_alive() { 1 } else { 0 }
  let active_entries = self.visible_entries.length()
  let active_scopes = if own_scope_alive == 1 { 1 + active_entries } else { 0 }
  let active_subscriptions = match self.expanded_sub {
    Some(s) => if s.is_alive() { 1 } else { 0 }
    None => 0
  }
  let mut retained_closures : Int32 = 0
  if self.data_eq is Some(_) {
    retained_closures += 1
  }
  if self.on_error is Some(_) {
    retained_closures += 1
  }
  { active_scopes, active_entries, active_subscriptions, retained_closures, }
}

///|
fn[T, K] TreeProjection::has_active_expanded_sub(
  self : TreeProjection[T, K],
) -> Bool {
  match self.expanded_sub {
    Some(s) => s.is_alive()
    None => false
  }
}

///|
fn[T, K] TreeProjection::is_parent_active(self : TreeProjection[T, K]) -> Bool {
  if !self.alive || self.cleaned_up {
    return false
  }
  match self.liveness {
    Some(s) => s.is_alive()
    None => false
  }
}

///|
fn[T, K, R] TreeProjection::record_error(
  self : TreeProjection[T, K],
  err : ReconcileError[K],
) -> Result[R, ReconcileError[K]] {
  self.rejected_ops += 1
  self.last_error = Some(err)
  match self.on_error {
    Some(cb) => cb(err)
    None => ()
  }
  Err(err)
}

///|
fn[T, K : Hash + Eq] TreeProjection::collect_visible_descendants(
  self : TreeProjection[T, K],
  parent_key : K,
) -> Array[K] {
  let out : Array[K] = []
  match self.nodes.get(parent_key) {
    Some(parent_rec) => {
      let stack : Array[K] = []
      let mut c = parent_rec.children.length() - 1
      while c >= 0 {
        stack.push(parent_rec.children[c])
        c -= 1
      }
      while !stack.is_empty() {
        let cur_k = stack.pop().unwrap()
        out.push(cur_k)
        match self.nodes.get(cur_k) {
          Some(cur_rec) =>
            if cur_rec.expanded {
              let mut j = cur_rec.children.length() - 1
              while j >= 0 {
                stack.push(cur_rec.children[j])
                j -= 1
              }
            }
          None => ()
        }
      }
    }
    None => ()
  }
  out
}

///|
fn[T, K : Hash + Eq] TreeProjection::collect_all_subtree_keys(
  self : TreeProjection[T, K],
  root_key : K,
) -> Array[K] {
  let out : Array[K] = []
  let stack : Array[K] = [root_key]
  while !stack.is_empty() {
    let cur_k = stack.pop().unwrap()
    out.push(cur_k)
    match self.nodes.get(cur_k) {
      Some(rec) => {
        let mut j = rec.children.length() - 1
        while j >= 0 {
          stack.push(rec.children[j])
          j -= 1
        }
      }
      None => ()
    }
  }
  out
}

///|
fn[T, K : Hash + Eq] TreeProjection::visible_descendant_count(
  self : TreeProjection[T, K],
  pos : Int32,
  base_depth : Int32,
) -> Int32 {
  let mut count : Int32 = 0
  let total = self.visible_keys.length()
  let mut i = pos + 1
  while i < total {
    match self.nodes.get(self.visible_keys[i]) {
      Some(rec) =>
        if rec.depth > base_depth {
          count += 1
          i += 1
        } else {
          break
        }
      None => break
    }
  }
  count
}

///|
fn[T, K : Hash + Eq] TreeProjection::expand_visible_node_at(
  self : TreeProjection[T, K],
  key : K,
  hint_pos : Int32,
) -> Result[Int32, ReconcileError[K]] {
  let vis_rec = match self.visible_entries.get(key) {
    Some(v) => v
    None => return Ok(0)
  }
  if vis_rec.rendered_expanded {
    return Ok(0)
  }
  let desc_keys = self.collect_visible_descendants(key)
  if desc_keys.is_empty() {
    vis_rec.rendered_expanded = true
    vis_rec.node.expanded.set(true)
    self.expand_ops += 1
    return Ok(0)
  }
  if !self.target.is_alive() || self.target.is_readonly() {
    return Err(InvalidPatch("target RxList is disposed or readonly"))
  }
  let (new_records, new_nodes) = match
    build_visible_nodes_for_keys(
      self.rt,
      self.scope,
      self.nodes,
      self.data_eq,
      desc_keys,
    ) {
    Ok(pair) => pair
    Err(err) => return Err(err)
  }
  let pos = if hint_pos >= 0 &&
    hint_pos < self.visible_keys.length() &&
    self.visible_keys[hint_pos] == key {
    hint_pos
  } else {
    match self.visible_index_of(key) {
      Some(p) => p
      None => {
        for j = new_records.length() - 1; j >= 0; j = j - 1 {
          new_records[j].scope.dispose()
        }
        return Ok(0)
      }
    }
  }
  let insert_pos = pos + 1
  let ins_len = desc_keys.length()
  vis_rec.rendered_expanded = true
  vis_rec.node.expanded.set(true)
  splice_array_in_place(self.visible_keys, insert_pos, 0, desc_keys)
  for i = 0; i < ins_len; i = i + 1 {
    new_records[i].visible_index = insert_pos + i
    self.visible_entries.set(desc_keys[i], new_records[i])
  }
  if insert_pos <= self.dirty_index_from {
    self.dirty_index_from = insert_pos + ins_len
  }
  ignore(self.target.splice(insert_pos, 0, inserted=new_nodes))
  self.total_splices += 1
  self.expand_ops += 1
  Ok(ins_len)
}

///|
fn[T, K : Hash + Eq] TreeProjection::expand_visible_node(
  self : TreeProjection[T, K],
  key : K,
) -> Result[Unit, ReconcileError[K]] {
  match self.expand_visible_node_at(key, -1) {
    Ok(_) => Ok(())
    Err(err) => Err(err)
  }
}

///|
fn[T, K : Hash + Eq] TreeProjection::collapse_visible_node_at(
  self : TreeProjection[T, K],
  key : K,
  hint_pos : Int32,
) -> Result[Int32, ReconcileError[K]] {
  let vis_rec = match self.visible_entries.get(key) {
    Some(v) => v
    None => return Ok(0)
  }
  if !vis_rec.rendered_expanded {
    return Ok(0)
  }
  let pos = if hint_pos >= 0 &&
    hint_pos < self.visible_keys.length() &&
    self.visible_keys[hint_pos] == key {
    hint_pos
  } else {
    match self.visible_index_of(key) {
      Some(p) => p
      None => return Ok(0)
    }
  }
  let base_depth = match self.nodes.get(key) {
    Some(r) => r.depth
    None => return Ok(0)
  }
  let desc_count = self.visible_descendant_count(pos, base_depth)
  if desc_count > 0 && (!self.target.is_alive() || self.target.is_readonly()) {
    return Err(InvalidPatch("target RxList is disposed or readonly"))
  }
  vis_rec.rendered_expanded = false
  vis_rec.node.expanded.set(false)
  if desc_count > 0 {
    let del_pos = pos + 1
    let removed_scopes : Array[@delta.OwnerScope] = Array(capacity=desc_count)
    for i = del_pos; i < del_pos + desc_count; i = i + 1 {
      let dk = self.visible_keys[i]
      match self.visible_entries.get(dk) {
        Some(drec) => {
          removed_scopes.push(drec.scope)
          self.visible_entries.remove(dk)
        }
        None => ()
      }
    }
    splice_array_in_place(self.visible_keys, del_pos, desc_count, [])
    if del_pos < self.dirty_index_from {
      self.dirty_index_from = del_pos
    }
    ignore(self.target.splice(del_pos, desc_count, inserted=[]))
    self.total_splices += 1
    for i = 0; i < removed_scopes.length(); i = i + 1 {
      removed_scopes[i].dispose()
    }
  }
  self.collapse_ops += 1
  Ok(desc_count)
}

///|
fn[T, K : Hash + Eq] TreeProjection::collapse_visible_node(
  self : TreeProjection[T, K],
  key : K,
) -> Result[Unit, ReconcileError[K]] {
  match self.collapse_visible_node_at(key, -1) {
    Ok(_) => Ok(())
    Err(err) => Err(err)
  }
}

///|
/// Sets the authoritative expanded state of `key` and synchronizes both the
/// flattened `target` list (via a single local `Splice` if `key` is visible)
/// and the backing `expanded_keys` `RxSet`.
///
/// Returns `Ok(true)` if the node's expanded state changed, `Ok(false)` if it
/// was already in the requested state.
pub fn[T, K : Hash + Eq] TreeProjection::set_expanded(
  self : TreeProjection[T, K],
  key : K,
  expanded : Bool,
) -> Result[Bool, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let node_rec = match self.nodes.get(key) {
    Some(r) => r
    None => return self.record_error(NodeNotFound(key))
  }
  if !self.expanded_set.is_alive() {
    return self.record_error(InvalidPatch("expanded_keys RxSet is disposed"))
  }
  if self.expanded_set.is_readonly() {
    return self.record_error(InvalidPatch("expanded_keys RxSet is readonly"))
  }
  if node_rec.expanded == expanded {
    self.expanded_filter.emit_set_key(
      self.expanded_set,
      key,
      expanded,
      self.has_active_expanded_sub(),
    )
    return Ok(false)
  }

  let prev_expanded = node_rec.expanded
  node_rec.expanded = expanded
  let is_vis = self.visible_entries.contains(key)
  let mut apply_err : ReconcileError[K]? = None
  self.rt.batch(fn() {
    if is_vis {
      let res = if expanded {
        self.expand_visible_node(key)
      } else {
        self.collapse_visible_node(key)
      }
      match res {
        Ok(_) => ()
        Err(err) => {
          node_rec.expanded = prev_expanded
          apply_err = Some(err)
          return
        }
      }
    } else if expanded {
      self.expand_ops += 1
    } else {
      self.collapse_ops += 1
    }
    if !self.is_parent_active() ||
      !self.expanded_set.is_alive() ||
      self.expanded_set.is_readonly() {
      return
    }
    self.expanded_filter.emit_set_key(
      self.expanded_set,
      key,
      expanded,
      self.has_active_expanded_sub(),
    )
  })
  match apply_err {
    Some(err) => self.record_error(err)
    None => Ok(true)
  }
}

///|
/// Expands `key`. Returns `Ok(true)` if its state transitioned from collapsed
/// to expanded, `Ok(false)` if already expanded.
pub fn[T, K : Hash + Eq] TreeProjection::expand(
  self : TreeProjection[T, K],
  key : K,
) -> Result[Bool, ReconcileError[K]] {
  self.set_expanded(key, true)
}

///|
/// Collapses `key`, immediately disposing scopes and `Atom`s of any hidden
/// descendants. Returns `Ok(true)` if its state transitioned from expanded to
/// collapsed, `Ok(false)` if already collapsed.
pub fn[T, K : Hash + Eq] TreeProjection::collapse(
  self : TreeProjection[T, K],
  key : K,
) -> Result[Bool, ReconcileError[K]] {
  self.set_expanded(key, false)
}

///|
/// Toggles `key`'s expanded state and returns the new expanded state (`true`
/// if now expanded, `false` if now collapsed).
pub fn[T, K : Hash + Eq] TreeProjection::toggle(
  self : TreeProjection[T, K],
  key : K,
) -> Result[Bool, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let next = match self.nodes.get(key) {
    Some(r) => !r.expanded
    None => return self.record_error(NodeNotFound(key))
  }
  match self.set_expanded(key, next) {
    Ok(_) => Ok(next)
    Err(err) => Err(err)
  }
}

///|
/// Applies a batch of `@delta.SetPatch[K]` changes (e.g. from `expanded_keys`)
/// using two-phase authoritative state merge and depth-ordered idempotent
/// visible reconciliation:
/// 1. Merge net desired expanded states into `self.nodes` for all known keys.
/// 2. Collapse visible nodes shallow-to-deep first (pruning descendants in a
///    single splice), then expand visible nodes shallow-to-deep (emitting
///    expanded subtrees in a single splice without duplicate inserts).
pub fn[T, K : Hash + Eq] TreeProjection::apply_expanded_patches(
  self : TreeProjection[T, K],
  patches : Array[@delta.SetPatch[K]],
) -> Result[Unit, ReconcileError[K]] {
  let runs = self.expanded_patch_apply_runs
  self.expanded_patch_apply_runs = runs + 1
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  if patches.is_empty() {
    return Ok(())
  }

  // Compute net desired expanded state per touched key in batch order.
  let desired : Map[K, Bool] = Map([])
  let touched : Array[K] = []
  let record_want = fn(k : K, want : Bool) {
    if !desired.contains(k) {
      touched.push(k)
    }
    desired.set(k, want)
  }
  for i = 0; i < patches.length(); i = i + 1 {
    match patches[i] {
      Add(k) => record_want(k, true)
      Delete(k) => record_want(k, false)
      Replace(added~, deleted~) => {
        for j = 0; j < deleted.length(); j = j + 1 {
          record_want(deleted[j], false)
        }
        for j = 0; j < added.length(); j = j + 1 {
          record_want(added[j], true)
        }
      }
    }
  }

  // Phase 1: Update authoritative expanded state for known nodes and collect
  // collapse/expand worklists.
  let to_collapse : Array[K] = []
  let to_expand : Array[K] = []
  let changed_prev : Array[(K, Bool)] = []
  for i = 0; i < touched.length(); i = i + 1 {
    let k = touched[i]
    let want = desired.get(k).unwrap()
    match self.nodes.get(k) {
      Some(rec) =>
        if rec.expanded != want {
          changed_prev.push((k, rec.expanded))
          rec.expanded = want
          if want {
            to_expand.push(k)
          } else {
            to_collapse.push(k)
          }
        }
      None => ()
    }
  }

  if to_collapse.is_empty() && to_expand.is_empty() {
    return Ok(())
  }

  // Pre-check target writability before committing any partial leaf state changes
  // when at least one visible node in this batch requires a target splice.
  if !self.target.is_alive() || self.target.is_readonly() {
    let mut needs_target_splice = false
    for i = 0; i < to_collapse.length(); i = i + 1 {
      let k = to_collapse[i]
      match (self.visible_entries.get(k), self.nodes.get(k)) {
        (Some(vis), Some(rec)) =>
          if vis.rendered_expanded && !rec.children.is_empty() {
            needs_target_splice = true
            break
          }
        _ => ()
      }
    }
    if !needs_target_splice {
      for i = 0; i < to_expand.length(); i = i + 1 {
        let k = to_expand[i]
        match (self.visible_entries.get(k), self.nodes.get(k)) {
          (Some(vis), Some(rec)) =>
            if !vis.rendered_expanded && !rec.children.is_empty() {
              needs_target_splice = true
              break
            }
          _ => ()
        }
      }
    }
    if needs_target_splice {
      for i = 0; i < changed_prev.length(); i = i + 1 {
        let (k, prev) = changed_prev[i]
        match self.nodes.get(k) {
          Some(rec) => rec.expanded = prev
          None => ()
        }
      }
      return self.record_error(
        InvalidPatch("target RxList is disposed or readonly"),
      )
    }
  }

  // Ensure cached visible indices are synchronized once before Phase 2 so
  // position-ordered Collapse and Expand passes run with zero per-node rescans.
  self.ensure_visible_indices_synced()

  let vis_collapses : Array[(K, Int32)] = []
  let hidden_collapses : Array[K] = []
  for i = 0; i < to_collapse.length(); i = i + 1 {
    let k = to_collapse[i]
    match self.visible_entries.get(k) {
      Some(vis) =>
        if vis.rendered_expanded {
          vis_collapses.push((k, vis.visible_index))
        }
      None => hidden_collapses.push(k)
    }
  }
  if vis_collapses.length() > 1 {
    vis_collapses.sort_by(fn(a, b) { a.1.compare(b.1) })
  }

  // Phase 2: Reconcile visible projection inside a single Runtime batch.
  let mut apply_err : ReconcileError[K]? = None
  let mut any_committed = false
  self.rt.batch(fn() {
    if !hidden_collapses.is_empty() {
      if !self.is_parent_active() {
        apply_err = Some(ParentScopeDisposed)
        return
      }
      self.collapse_ops += hidden_collapses.length()
    }
    let mut cum_deleted : Int32 = 0
    let mut pruned_until : Int32 = -1
    for i = 0; i < vis_collapses.length(); i = i + 1 {
      if !self.is_parent_active() {
        apply_err = Some(ParentScopeDisposed)
        return
      }
      let (k, init_pos) = vis_collapses[i]
      match self.visible_entries.get(k) {
        None => {
          self.collapse_ops += 1
          continue
        }
        Some(vis) => if !vis.rendered_expanded { continue }
      }
      let cur_pos = init_pos - cum_deleted
      let actual_pos = if init_pos > pruned_until &&
        cur_pos >= 0 &&
        cur_pos < self.visible_keys.length() &&
        self.visible_keys[cur_pos] == k {
        cur_pos
      } else {
        match self.visible_index_of(k) {
          Some(p) => p
          None => {
            self.collapse_ops += 1
            continue
          }
        }
      }
      match self.collapse_visible_node_at(k, actual_pos) {
        Ok(desc_count) => {
          any_committed = true
          cum_deleted = init_pos - actual_pos + desc_count
          if init_pos + desc_count > pruned_until {
            pruned_until = init_pos + desc_count
          }
        }
        Err(err) => {
          apply_err = Some(err)
          return
        }
      }
    }

    if !to_expand.is_empty() {
      if cum_deleted > 0 || self.dirty_index_from < self.visible_keys.length() {
        self.ensure_visible_indices_synced()
      }
      let vis_expands : Array[(K, Int32)] = []
      let hidden_expands : Array[K] = []
      for i = 0; i < to_expand.length(); i = i + 1 {
        let k = to_expand[i]
        match self.visible_entries.get(k) {
          Some(vis) =>
            if !vis.rendered_expanded {
              vis_expands.push((k, vis.visible_index))
            }
          None => hidden_expands.push(k)
        }
      }
      if vis_expands.length() > 1 {
        vis_expands.sort_by(fn(a, b) { a.1.compare(b.1) })
      }
      let mut cum_inserted : Int32 = 0
      for i = 0; i < vis_expands.length(); i = i + 1 {
        if !self.is_parent_active() {
          apply_err = Some(ParentScopeDisposed)
          return
        }
        let (k, init_pos) = vis_expands[i]
        match self.visible_entries.get(k) {
          Some(vis) =>
            if !vis.rendered_expanded {
              let cur_pos = init_pos + cum_inserted
              let actual_pos = if cur_pos >= 0 &&
                cur_pos < self.visible_keys.length() &&
                self.visible_keys[cur_pos] == k {
                cur_pos
              } else {
                match self.visible_index_of(k) {
                  Some(p) => p
                  None => continue
                }
              }
              match self.expand_visible_node_at(k, actual_pos) {
                Ok(ins_len) => {
                  any_committed = true
                  cum_inserted = actual_pos - init_pos + ins_len
                }
                Err(err) => {
                  apply_err = Some(err)
                  return
                }
              }
            }
          None => ()
        }
      }
      for i = 0; i < hidden_expands.length(); i = i + 1 {
        if !self.visible_entries.contains(hidden_expands[i]) {
          self.expand_ops += 1
        }
      }
    }
  })

  match apply_err {
    Some(err) => {
      if !any_committed {
        // Full atomic rollback when failure occurred before any splice committed
        // (e.g. DISPOSING parent scope or disposed external target).
        for i = 0; i < changed_prev.length(); i = i + 1 {
          let (k, prev) = changed_prev[i]
          match self.nodes.get(k) {
            Some(rec) => rec.expanded = prev
            None => ()
          }
        }
      } else {
        // Symmetrically restore any not-yet-rendered collapse and expansion flags
        // so `nodes[k].expanded == visible_entries[k].rendered_expanded` holds.
        for i = 0; i < to_collapse.length(); i = i + 1 {
          let k = to_collapse[i]
          match self.visible_entries.get(k) {
            Some(vis) =>
              if vis.rendered_expanded {
                match self.nodes.get(k) {
                  Some(rec) => rec.expanded = true
                  None => ()
                }
              }
            None => ()
          }
        }
        for i = 0; i < to_expand.length(); i = i + 1 {
          let k = to_expand[i]
          match self.visible_entries.get(k) {
            Some(vis) =>
              if !vis.rendered_expanded {
                match self.nodes.get(k) {
                  Some(rec) => rec.expanded = false
                  None => ()
                }
              }
            None => ()
          }
        }
      }
      self.record_error(err)
    }
    None => Ok(())
  }
}

///|
fn[T, K : Hash + Eq] TreeProjection::commit_parsed_subtree_insert(
  self : TreeProjection[T, K],
  parent : K?,
  insert_idx : Int32,
  base_depth : Int32,
  root_visible : Bool,
  parsed_nodes : Map[K, TreeNodeRecord[T, K]],
  top_keys : Array[K],
  vis_keys : Array[K],
  exp_keys : Array[K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  if top_keys.is_empty() {
    return Ok(())
  }
  let top_key = top_keys[0]

  // Prepare visible nodes atomically before mutating authoritative tree state.
  let mut prepared_vis : (
    Array[VisibleNodeRecord[T, K]],
    Array[FlattenedTreeNode[T, K]],
    Int32,
  )? = None
  if root_visible && !vis_keys.is_empty() {
    if !self.target.is_alive() || self.target.is_readonly() {
      return self.record_error(
        InvalidPatch("target RxList is disposed or readonly"),
      )
    }
    let (new_records, new_nodes) = match
      build_visible_nodes_for_keys(
        self.rt,
        self.scope,
        parsed_nodes,
        self.data_eq,
        vis_keys,
      ) {
      Ok(pair) => pair
      Err(err) => return self.record_error(err)
    }
    let insert_vis_pos : Int32 = if insert_idx == 0 {
      match parent {
        None => 0
        Some(pk) =>
          match self.visible_index_of(pk) {
            Some(p) => p + 1
            None => self.visible_keys.length()
          }
      }
    } else {
      let prev_sib = match parent {
        None => self.root_keys[insert_idx - 1]
        Some(pk) => self.nodes.get(pk).unwrap().children[insert_idx - 1]
      }
      match self.visible_index_of(prev_sib) {
        Some(prev_pos) =>
          prev_pos + 1 + self.visible_descendant_count(prev_pos, base_depth)
        None => self.visible_keys.length()
      }
    }
    prepared_vis = Some((new_records, new_nodes, insert_vis_pos))
  }

  self.rt.batch(fn() {
    // 1. Merge parsed nodes into authoritative tree table.
    parsed_nodes.each(fn(k, rec) { self.nodes.set(k, rec) })

    // 2. Link top_key into parent's children (or root_keys) and update parent has_children.
    match parent {
      None => tree_array_insert_at(self.root_keys, insert_idx, top_key)
      Some(pk) =>
        match self.nodes.get(pk) {
          Some(prec) => {
            let was_empty = prec.children.is_empty()
            tree_array_insert_at(prec.children, insert_idx, top_key)
            if was_empty {
              match self.visible_entries.get(pk) {
                Some(pvis) => pvis.node.has_children.set(true)
                None => ()
              }
            }
          }
          None => ()
        }
    }

    // 3. Emit single local Splice if inserted subtree is visible.
    match prepared_vis {
      Some((new_records, new_nodes, insert_vis_pos)) => {
        let ins_len = vis_keys.length()
        splice_array_in_place(self.visible_keys, insert_vis_pos, 0, vis_keys)
        for i = 0; i < ins_len; i = i + 1 {
          new_records[i].visible_index = insert_vis_pos + i
          self.visible_entries.set(vis_keys[i], new_records[i])
        }
        if insert_vis_pos <= self.dirty_index_from {
          self.dirty_index_from = insert_vis_pos + ins_len
        }
        ignore(self.target.splice(insert_vis_pos, 0, inserted=new_nodes))
        self.total_splices += 1
      }
      None => ()
    }

    // 4. Sync newly inserted expanded keys into internally owned expanded_set.
    if self.owns_expanded_set &&
      !exp_keys.is_empty() &&
      self.expanded_set.is_alive() &&
      !self.expanded_set.is_readonly() {
      self.expanded_filter.emit_batch(
        self.expanded_set,
        add=exp_keys,
        has_active_sub=self.has_active_expanded_sub(),
      )
    }
  })

  self.insert_ops += 1
  Ok(())
}

///|
/// Incrementally inserts a subtree under `parent` (`None` inserts a new root)
/// at `index` (defaults to appending at the end of siblings).
///
/// Validates parent existence, index bounds (`0 <= index <= sibling_count`),
/// and tree-wide key uniqueness (including collapsed subtrees) iteratively via
/// an explicit stack before any mutation or scope allocation.
pub fn[T, K : Hash + Eq] TreeProjection::insert_subtree(
  self : TreeProjection[T, K],
  parent? : K,
  index? : Int32,
  node : TreeNodeInput[T, K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let (sibling_len, base_depth, root_visible) : (Int32, Int32, Bool) = match
    parent {
    None => (self.root_keys.length(), 0, true)
    Some(pk) =>
      match self.nodes.get(pk) {
        Some(prec) =>
          (
            prec.children.length(),
            prec.depth + 1,
            self.visible_entries.contains(pk) && prec.expanded,
          )
        None => return self.record_error(NodeNotFound(pk))
      }
  }
  let insert_idx = match index {
    Some(i) => i
    None => sibling_len
  }
  if insert_idx < 0 || insert_idx > sibling_len {
    return self.record_error(InvalidIndex(insert_idx))
  }
  let exp_override : @delta.RxSet[K]? = if self.owns_expanded_set {
    None
  } else {
    Some(self.expanded_set)
  }
  let (parsed_nodes, top_keys, vis_keys, exp_keys) = match
    parse_tree_inputs(
      [node],
      parent,
      base_depth,
      root_visible,
      Some(self.nodes),
      exp_override,
    ) {
    Ok(res) => res
    Err(err) => return self.record_error(err)
  }
  self.commit_parsed_subtree_insert(
    parent, insert_idx, base_depth, root_visible, parsed_nodes, top_keys, vis_keys,
    exp_keys,
  )
}

///|
/// Incrementally inserts a domain subtree under `parent` (`None` inserts a new
/// root) at `index` using explicit `key_of` / `children_of` / optional
/// `is_expanded` accessors without recursion.
pub fn[T, K : Hash + Eq] TreeProjection::insert_subtree_with_accessor(
  self : TreeProjection[T, K],
  parent? : K,
  index? : Int32,
  root : T,
  key_of~ : (T) -> K,
  children_of~ : (T) -> Array[T],
  is_expanded? : (T) -> Bool,
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let (sibling_len, base_depth, root_visible) : (Int32, Int32, Bool) = match
    parent {
    None => (self.root_keys.length(), 0, true)
    Some(pk) =>
      match self.nodes.get(pk) {
        Some(prec) =>
          (
            prec.children.length(),
            prec.depth + 1,
            self.visible_entries.contains(pk) && prec.expanded,
          )
        None => return self.record_error(NodeNotFound(pk))
      }
  }
  let insert_idx = match index {
    Some(i) => i
    None => sibling_len
  }
  if insert_idx < 0 || insert_idx > sibling_len {
    return self.record_error(InvalidIndex(insert_idx))
  }
  let exp_override : @delta.RxSet[K]? = if self.owns_expanded_set {
    None
  } else {
    Some(self.expanded_set)
  }
  let (parsed_nodes, top_keys, vis_keys, exp_keys) = match
    parse_tree_with_accessor(
      [root],
      key_of,
      children_of,
      is_expanded,
      parent,
      base_depth,
      root_visible,
      Some(self.nodes),
      exp_override,
    ) {
    Ok(res) => res
    Err(err) => return self.record_error(err)
  }
  self.commit_parsed_subtree_insert(
    parent, insert_idx, base_depth, root_visible, parsed_nodes, top_keys, vis_keys,
    exp_keys,
  )
}

///|
/// Removes `key` and its entire subtree (both visible and collapsed
/// descendants) using an explicit stack, emitting at most one local `Splice` on
/// `target` and immediately disposing all removed visible node scopes.
///
/// Returns the total number of tree nodes removed.
pub fn[T, K : Hash + Eq] TreeProjection::remove_subtree(
  self : TreeProjection[T, K],
  key : K,
) -> Result[Int32, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let target_rec = match self.nodes.get(key) {
    Some(r) => r
    None => return self.record_error(NodeNotFound(key))
  }
  let is_vis = self.visible_entries.contains(key)
  if is_vis && (!self.target.is_alive() || self.target.is_readonly()) {
    return self.record_error(
      InvalidPatch("target RxList is disposed or readonly"),
    )
  }

  let all_keys = self.collect_all_subtree_keys(key)
  let removed_total = all_keys.length()

  self.rt.batch(fn() {
    // 1. Remove visible span via a single local Splice and dispose removed scopes.
    if is_vis {
      match self.visible_index_of(key) {
        Some(pos) => {
          let vis_span = 1 +
            self.visible_descendant_count(pos, target_rec.depth)
          let removed_scopes : Array[@delta.OwnerScope] = Array(
            capacity=vis_span,
          )
          for i = pos; i < pos + vis_span; i = i + 1 {
            let dk = self.visible_keys[i]
            match self.visible_entries.get(dk) {
              Some(drec) => {
                removed_scopes.push(drec.scope)
                self.visible_entries.remove(dk)
              }
              None => ()
            }
          }
          splice_array_in_place(self.visible_keys, pos, vis_span, [])
          if pos < self.dirty_index_from {
            self.dirty_index_from = pos
          }
          ignore(self.target.splice(pos, vis_span, inserted=[]))
          self.total_splices += 1
          for i = 0; i < removed_scopes.length(); i = i + 1 {
            removed_scopes[i].dispose()
          }
        }
        None => ()
      }
    }

    // 2. Unlink from parent (or root_keys) and update parent has_children Atom.
    match target_rec.parent {
      None => ignore(tree_array_remove_first(self.root_keys, key))
      Some(pk) =>
        match self.nodes.get(pk) {
          Some(prec) => {
            ignore(tree_array_remove_first(prec.children, key))
            if prec.children.is_empty() {
              match self.visible_entries.get(pk) {
                Some(pvis) => pvis.node.has_children.set(false)
                None => ()
              }
            }
          }
          None => ()
        }
    }

    // 3. Remove all subtree records from authoritative table and internal expanded_set.
    if self.owns_expanded_set &&
      self.expanded_set.is_alive() &&
      !self.expanded_set.is_readonly() {
      let has_sub = self.has_active_expanded_sub()
      for i = 0; i < all_keys.length(); i = i + 1 {
        let rk = all_keys[i]
        self.nodes.remove(rk)
        self.expanded_filter.emit_delete(self.expanded_set, rk, has_sub)
      }
    } else {
      for i = 0; i < all_keys.length(); i = i + 1 {
        self.nodes.remove(all_keys[i])
      }
    }
  })

  self.remove_ops += 1
  Ok(removed_total)
}

///|
/// Updates the payload `data` of `key` in place. When `key` is currently
/// visible, updates only its fine-grained `data : @delta.Atom[T]` with zero
/// `ListPatch::Splice` or `ListPatch::SetAt` emissions on `target`.
pub fn[T, K : Hash + Eq] TreeProjection::update_data(
  self : TreeProjection[T, K],
  key : K,
  data : T,
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let rec = match self.nodes.get(key) {
    Some(r) => r
    None => return self.record_error(NodeNotFound(key))
  }
  rec.data = data
  match self.visible_entries.get(key) {
    Some(vis) => vis.node.data.set(data)
    None => ()
  }
  self.update_ops += 1
  Ok(())
}
