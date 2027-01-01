///|
/// Lightweight zero-per-row-scope hierarchical tree key projection onto a
/// target `@delta.RxList[K]`.
///
/// Designed for virtualized trees (100,000+ nodes) where downstream virtual
/// lists create per-row scopes strictly for the ~20 viewport rows:
/// - Owns strictly one `@delta.OwnerScope` (plus one `@delta.ScopedAction`
///   liveness sentinel) and allocates **zero** per-node child `OwnerScope`s or
///   per-row `Atom`s (`diagnostics().active_scopes == 1` while alive, `0` after
///   disposal; `rt.diagnostics().created_scopes` delta is `0` across
///   `expand_all`/`collapse_all`/`insert_subtree`/`remove_subtree`/`replace_roots`).
/// - All tree traversals, parsing, descendant collection, expansion, collapse,
///   and removal use explicit stacks (zero recursion) so 100,000-node deep
///   chains never overflow the call stack.
/// - Optional external `expanded_keys : @delta.RxSet[K]` binding incurs zero
///   `RxSet` allocation and zero subscription overhead when omitted; when
///   supplied, shares `SelfExpandedPatchFilter` with `TreeProjection` so pure
///   imperative operations trigger 0 redundant `apply_expanded_patches` runs
///   under both `rt.batch` and `QueueScheduler`.
pub struct TreeKeyProjection[T, K] {
  priv rt : @delta.Runtime
  priv scope : @delta.OwnerScope
  priv mut liveness : @delta.ScopedAction?
  priv target : @delta.RxList[K]
  priv owns_target : Bool
  priv expanded_set : @delta.RxSet[K]?
  priv mut expanded_sub : @delta.PatchSubscription?
  priv mut on_error : ((ReconcileError[K]) -> Unit)?
  priv mut nodes : Map[K, TreeNodeRecord[T, K]]
  priv mut root_keys : Array[K]
  priv mut visible_keys : Array[K]
  priv mut visible_indices : Map[K, Int32]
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
fn[K : Hash + Eq] build_visible_index_map(keys : Array[K]) -> Map[K, Int32] {
  let n = keys.length()
  let indices : Map[K, Int32] = Map([], capacity=n)
  for i = 0; i < n; i = i + 1 {
    indices.set(keys[i], i)
  }
  indices
}

///|
fn[T, K : Hash + Eq] finish_tree_key_projection_init(
  rt : @delta.Runtime,
  owner : @delta.OwnerScope,
  parsed_nodes : Map[K, TreeNodeRecord[T, K]],
  root_keys : Array[K],
  init_visible_keys : Array[K],
  expanded_keys : @delta.RxSet[K]?,
  target : @delta.RxList[K]?,
  scheduler : &@delta.Scheduler?,
  on_error : ((ReconcileError[K]) -> Unit)?,
) -> Result[TreeKeyProjection[T, K], ReconcileError[K]] {
  // Acquire strictly one isolated child scope under owner (rejects disposed or
  // DISPOSING owner with zero Arena slots).
  let projection_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }

  // Validate optional external expanded_keys before writing to external target.
  match expanded_keys {
    Some(ext_set) =>
      if !ext_set.is_alive() {
        projection_scope.dispose()
        return Err(InvalidPatch("expanded_keys RxSet is disposed"))
      }
    None => ()
  }

  // Create or bind target RxList[K].
  let (target_list, owns_target) = match target {
    Some(ext_target) => {
      if !ext_target.is_alive() || ext_target.is_readonly() {
        projection_scope.dispose()
        return Err(InvalidPatch("target RxList is disposed or readonly"))
      }
      if ext_target.peek_length() == 0 {
        if !init_visible_keys.is_empty() {
          ignore(ext_target.splice(0, 0, inserted=init_visible_keys))
        }
      } else {
        ext_target.replace_data(init_visible_keys)
      }
      (ext_target, false)
    }
    None => {
      let own_target = projection_scope.with_scope(fn() {
        @delta.rx_list(rt, init_visible_keys)
      })
      (own_target, true)
    }
  }

  let vis_indices = build_visible_index_map(init_visible_keys)
  let liveness = @delta.ScopedAction::empty(rt, owner=projection_scope)
  let self : TreeKeyProjection[T, K] = {
    rt,
    scope: projection_scope,
    liveness: Some(liveness),
    target: target_list,
    owns_target,
    expanded_set: expanded_keys,
    expanded_sub: None,
    on_error,
    nodes: parsed_nodes,
    root_keys,
    visible_keys: init_visible_keys,
    visible_indices: vis_indices,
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

  match expanded_keys {
    Some(ext_set) => {
      let sub = projection_scope.with_scope(fn() {
        ext_set.on_change(scheduler?, fn(patches) {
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
    }
    None => ()
  }

  Ok(self)
}

///|
/// Creates a `TreeKeyProjection[T, K]` from declarative `TreeNodeInput[T, K]`
/// roots attached to `owner` via `rt.try_create_child_scope(owner=owner)`.
///
/// Atomically validates external `target`/`expanded_keys` liveness &
/// writability and full-tree key uniqueness (including collapsed subtrees)
/// iteratively via an explicit stack before allocating any `OwnerScope`.
///
/// Initial expansion merge policy:
/// - When `expanded_keys` is `Some(ext_set)`, `ext_set` is the single source of
///   truth (`node.expanded = ext_set.peek_has(key)`).
/// - When `expanded_keys` is `None`, each `TreeNodeInput.expanded` initializes
///   the node's expanded state with zero `RxSet` allocation or subscription.
pub fn[T, K : Hash + Eq] TreeKeyProjection::try_new(
  rt : @delta.Runtime,
  owner~ : @delta.OwnerScope,
  roots~ : Array[TreeNodeInput[T, K]],
  expanded_keys? : @delta.RxSet[K],
  target? : @delta.RxList[K],
  scheduler? : &@delta.Scheduler,
  on_error? : (ReconcileError[K]) -> Unit,
) -> Result[TreeKeyProjection[T, K], ReconcileError[K]] {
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
  let (parsed_nodes, root_keys, init_visible_keys, _init_expanded_keys) = match
    parse_tree_inputs(roots, None, 0, true, None, expanded_keys) {
    Ok(res) => res
    Err(err) => return Err(err)
  }
  finish_tree_key_projection_init(
    rt, owner, parsed_nodes, root_keys, init_visible_keys, expanded_keys, target,
    scheduler, on_error,
  )
}

///|
/// Creates a `TreeKeyProjection[T, K]` from domain root values using explicit
/// `key_of`, `children_of`, and optional `is_expanded` accessors without
/// recursion.
///
/// Follows the exact same validation, initial expansion authority, and single
/// scope ownership rules as `TreeKeyProjection::try_new`.
pub fn[T, K : Hash + Eq] TreeKeyProjection::try_new_with_accessor(
  rt : @delta.Runtime,
  owner~ : @delta.OwnerScope,
  roots~ : Array[T],
  key_of~ : (T) -> K,
  children_of~ : (T) -> Array[T],
  is_expanded? : (T) -> Bool,
  expanded_keys? : @delta.RxSet[K],
  target? : @delta.RxList[K],
  scheduler? : &@delta.Scheduler,
  on_error? : (ReconcileError[K]) -> Unit,
) -> Result[TreeKeyProjection[T, K], ReconcileError[K]] {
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
  let (parsed_nodes, root_keys, init_visible_keys, _init_expanded_keys) = match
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
  finish_tree_key_projection_init(
    rt, owner, parsed_nodes, root_keys, init_visible_keys, expanded_keys, target,
    scheduler, on_error,
  )
}

///|
fn[T, K] TreeKeyProjection::cleanup_resources(
  self : TreeKeyProjection[T, K],
) -> Unit {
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
  self.visible_indices.clear()
  self.visible_keys.clear()
  self.visible_keys.shrink_to_fit()
  self.dirty_index_from = 0
  self.nodes.clear()
  self.root_keys.clear()
  self.root_keys.shrink_to_fit()
}

///|
/// Idempotently disposes this projection, its optional subscription, and clears
/// every retained closure slot and internal table.
///
/// External `target` lists have their contents cleared without disposing the
/// external list itself; internally owned `target` is disposed together with
/// this projection's single `OwnerScope`.
pub fn[T, K] TreeKeyProjection::dispose(
  self : TreeKeyProjection[T, K],
) -> Unit {
  self.cleanup_resources()
  self.scope.dispose()
}

///|
/// Returns `true` iff this projection and its backing scope are active
/// (neither disposed nor currently disposing).
pub fn[T, K] TreeKeyProjection::is_alive(
  self : TreeKeyProjection[T, K],
) -> Bool {
  self.is_parent_active()
}

///|
/// Returns the single `OwnerScope` owned by this projection.
pub fn[T, K] TreeKeyProjection::scope(
  self : TreeKeyProjection[T, K],
) -> @delta.OwnerScope {
  self.scope
}

///|
/// Returns the target `@delta.RxList[K]` projected into by this projection.
pub fn[T, K] TreeKeyProjection::target(
  self : TreeKeyProjection[T, K],
) -> @delta.RxList[K] {
  self.target
}

///|
/// Returns the externally bound `@delta.RxSet[K]` if one was supplied at
/// construction, or `None` when running without external `RxSet` overhead.
pub fn[T, K] TreeKeyProjection::expanded_keys(
  self : TreeKeyProjection[T, K],
) -> @delta.RxSet[K]? {
  self.expanded_set
}

///|
/// Returns total number of nodes in the authoritative full tree (visible +
/// collapsed).
pub fn[T, K] TreeKeyProjection::node_count(
  self : TreeKeyProjection[T, K],
) -> Int32 {
  self.nodes.length()
}

///|
/// Returns current number of visible flattened keys projected into `target`.
pub fn[T, K] TreeKeyProjection::visible_count(
  self : TreeKeyProjection[T, K],
) -> Int32 {
  self.visible_keys.length()
}

///|
/// Returns `true` iff `key` exists anywhere in the full tree (visible or
/// collapsed).
pub fn[T, K : Hash + Eq] TreeKeyProjection::contains_key(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Bool {
  self.nodes.contains(key)
}

///|
/// Returns `true` iff `key` is currently visible in the flattened projection.
pub fn[T, K : Hash + Eq] TreeKeyProjection::is_visible(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Bool {
  self.visible_indices.contains(key)
}

///|
/// Returns the depth (`0` for roots) of `key`, or `None` if `key` is absent.
pub fn[T, K : Hash + Eq] TreeKeyProjection::depth(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Int32? {
  match self.nodes.get(key) {
    Some(rec) => Some(rec.depth)
    None => None
  }
}

///|
/// Returns `true` iff `key` exists in the tree and has at least one child.
pub fn[T, K : Hash + Eq] TreeKeyProjection::has_children(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Bool {
  match self.nodes.get(key) {
    Some(rec) => !rec.children.is_empty()
    None => false
  }
}

///|
/// Returns `true` iff `key` exists in the tree and its authoritative state is
/// expanded (even if currently hidden under a collapsed ancestor).
pub fn[T, K : Hash + Eq] TreeKeyProjection::is_expanded(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Bool {
  match self.nodes.get(key) {
    Some(rec) => rec.expanded
    None => false
  }
}

///|
/// Returns the parent key of `key`, or `None` if `key` is a root or absent.
pub fn[T, K : Hash + Eq] TreeKeyProjection::parent_key(
  self : TreeKeyProjection[T, K],
  key : K,
) -> K? {
  match self.nodes.get(key) {
    Some(rec) => rec.parent
    None => None
  }
}

///|
/// Returns the stored payload data of `key`, or `None` if `key` is absent.
pub fn[T, K : Hash + Eq] TreeKeyProjection::data(
  self : TreeKeyProjection[T, K],
  key : K,
) -> T? {
  match self.nodes.get(key) {
    Some(rec) => Some(rec.data)
    None => None
  }
}

///|
/// Returns the number of direct children of `key`, or `0` if `key` is absent.
pub fn[T, K : Hash + Eq] TreeKeyProjection::child_count(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Int32 {
  match self.nodes.get(key) {
    Some(rec) => rec.children.length()
    None => 0
  }
}

///|
/// Returns a defensive copy of the direct child keys of `key`, or `[]` if
/// `key` is absent.
pub fn[T, K : Hash + Eq] TreeKeyProjection::children_of(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Array[K] {
  match self.nodes.get(key) {
    Some(rec) => rec.children.copy()
    None => []
  }
}

///|
/// Returns a defensive copy of currently visible keys in flattened DFS order.
pub fn[T, K] TreeKeyProjection::visible_keys(
  self : TreeKeyProjection[T, K],
) -> Array[K] {
  self.visible_keys.copy()
}

///|
/// Returns the visible key at `index`, or `None` if out of bounds.
pub fn[T, K] TreeKeyProjection::visible_key_at(
  self : TreeKeyProjection[T, K],
  index : Int32,
) -> K? {
  if index < 0 || index >= self.visible_keys.length() {
    None
  } else {
    Some(self.visible_keys[index])
  }
}

///|
/// Lazily synchronizes cached `visible_indices` entries for the dirty suffix
/// `[dirty_index_from, visible_keys.length())`. Returns in O(1) with zero
/// relabel steps when the index cache is already clean.
fn[T, K : Hash + Eq] TreeKeyProjection::ensure_visible_indices_synced(
  self : TreeKeyProjection[T, K],
) -> Unit {
  let len = self.visible_keys.length()
  if self.dirty_index_from >= len {
    self.dirty_index_from = len
    return
  }
  let mut steps = self.index_relabel_steps
  let mut i = if self.dirty_index_from < 0 { 0 } else { self.dirty_index_from }
  while i < len {
    self.visible_indices.set(self.visible_keys[i], i)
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
pub fn[T, K : Hash + Eq] TreeKeyProjection::visible_index_of(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Int32? {
  match self.visible_indices.get(key) {
    Some(idx) =>
      if self.dirty_index_from < self.visible_keys.length() {
        self.ensure_visible_indices_synced()
        self.visible_indices.get(key)
      } else {
        Some(idx)
      }
    None => None
  }
}

///|
/// Returns a read-only snapshot of `key` from the authoritative full-tree table
/// (`scope_id` is always `None` because `TreeKeyProjection` allocates zero
/// per-row scopes).
pub fn[T, K : Hash + Eq] TreeKeyProjection::node_snapshot(
  self : TreeKeyProjection[T, K],
  key : K,
) -> TreeNodeSnapshot[T, K]? {
  match self.nodes.get(key) {
    Some(rec) =>
      Some({
        key,
        parent: rec.parent,
        data: rec.data,
        depth: rec.depth,
        expanded: rec.expanded,
        has_children: !rec.children.is_empty(),
        child_count: rec.children.length(),
        visible: self.visible_indices.contains(key),
        scope_id: None,
      })
    None => None
  }
}

///|
/// Returns the most recent `ReconcileError[K]` recorded by a rejected operation.
pub fn[T, K] TreeKeyProjection::last_error(
  self : TreeKeyProjection[T, K],
) -> ReconcileError[K]? {
  self.last_error
}

///|
/// Clears `last_error`.
pub fn[T, K] TreeKeyProjection::clear_error(
  self : TreeKeyProjection[T, K],
) -> Unit {
  self.last_error = None
}

///|
/// Returns cumulative projection diagnostics and activity counters.
pub fn[T, K] TreeKeyProjection::stats(
  self : TreeKeyProjection[T, K],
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
///
/// `active_scopes` is strictly `1` while alive (only this projection's own
/// `OwnerScope`, zero per-row child scopes) and `0` after disposal;
/// `active_entries` reports `self.nodes.length()` (cleared to `0` on disposal).
pub fn[T, K] TreeKeyProjection::diagnostics(
  self : TreeKeyProjection[T, K],
) -> RetainedDiagnostics {
  let active_scopes : Int32 = if self.is_alive() { 1 } else { 0 }
  let active_entries = self.nodes.length()
  let active_subscriptions = match self.expanded_sub {
    Some(s) => if s.is_alive() { 1 } else { 0 }
    None => 0
  }
  let retained_closures : Int32 = if self.on_error is Some(_) { 1 } else { 0 }
  { active_scopes, active_entries, active_subscriptions, retained_closures, }
}

///|
fn[T, K] TreeKeyProjection::has_active_expanded_sub(
  self : TreeKeyProjection[T, K],
) -> Bool {
  match self.expanded_sub {
    Some(s) => s.is_alive()
    None => false
  }
}

///|
fn[T, K] TreeKeyProjection::is_parent_active(
  self : TreeKeyProjection[T, K],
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
fn[T, K, R] TreeKeyProjection::record_error(
  self : TreeKeyProjection[T, K],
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
fn[T, K] TreeKeyProjection::check_bound_expanded_set_writable(
  self : TreeKeyProjection[T, K],
) -> ReconcileError[K]? {
  match self.expanded_set {
    Some(ext_set) =>
      if !ext_set.is_alive() {
        Some(InvalidPatch("expanded_keys RxSet is disposed"))
      } else if ext_set.is_readonly() {
        Some(InvalidPatch("expanded_keys RxSet is readonly"))
      } else {
        None
      }
    None => None
  }
}

///|
fn[T, K : Hash + Eq] TreeKeyProjection::collect_visible_descendants(
  self : TreeKeyProjection[T, K],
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
fn[T, K : Hash + Eq] TreeKeyProjection::collect_all_subtree_keys(
  self : TreeKeyProjection[T, K],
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
fn[T, K : Hash + Eq] TreeKeyProjection::visible_descendant_count(
  self : TreeKeyProjection[T, K],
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
fn[T, K : Hash + Eq] TreeKeyProjection::expand_visible_node_at(
  self : TreeKeyProjection[T, K],
  key : K,
  hint_pos : Int32,
) -> Result[Int32, ReconcileError[K]] {
  if !self.visible_indices.contains(key) {
    return Ok(0)
  }
  let desc_keys = self.collect_visible_descendants(key)
  if desc_keys.is_empty() {
    self.expand_ops += 1
    return Ok(0)
  }
  if !self.target.is_alive() || self.target.is_readonly() {
    return Err(InvalidPatch("target RxList is disposed or readonly"))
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
  let insert_pos = pos + 1
  let ins_len = desc_keys.length()
  splice_array_in_place(self.visible_keys, insert_pos, 0, desc_keys)
  for i = 0; i < ins_len; i = i + 1 {
    self.visible_indices.set(desc_keys[i], insert_pos + i)
  }
  if insert_pos <= self.dirty_index_from {
    self.dirty_index_from = insert_pos + ins_len
  }
  ignore(self.target.splice(insert_pos, 0, inserted=desc_keys))
  self.total_splices += 1
  self.expand_ops += 1
  Ok(ins_len)
}

///|
fn[T, K : Hash + Eq] TreeKeyProjection::expand_visible_node(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Result[Unit, ReconcileError[K]] {
  match self.expand_visible_node_at(key, -1) {
    Ok(_) => Ok(())
    Err(err) => Err(err)
  }
}

///|
fn[T, K : Hash + Eq] TreeKeyProjection::collapse_visible_node_at(
  self : TreeKeyProjection[T, K],
  key : K,
  hint_pos : Int32,
) -> Result[Int32, ReconcileError[K]] {
  if !self.visible_indices.contains(key) {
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
  if desc_count > 0 {
    let del_pos = pos + 1
    for i = del_pos; i < del_pos + desc_count; i = i + 1 {
      self.visible_indices.remove(self.visible_keys[i])
    }
    splice_array_in_place(self.visible_keys, del_pos, desc_count, [])
    if del_pos < self.dirty_index_from {
      self.dirty_index_from = del_pos
    }
    ignore(self.target.splice(del_pos, desc_count, inserted=[]))
    self.total_splices += 1
  }
  self.collapse_ops += 1
  Ok(desc_count)
}

///|
fn[T, K : Hash + Eq] TreeKeyProjection::collapse_visible_node(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Result[Unit, ReconcileError[K]] {
  match self.collapse_visible_node_at(key, -1) {
    Ok(_) => Ok(())
    Err(err) => Err(err)
  }
}

///|
/// Sets the authoritative expanded state of `key` and synchronizes the
/// flattened `target` list (via a single local `Splice` if `key` is visible)
/// and, when bound, the external `expanded_keys` `RxSet`.
///
/// Returns `Ok(true)` if the node's expanded state changed, `Ok(false)` if it
/// was already in the requested state.
pub fn[T, K : Hash + Eq] TreeKeyProjection::set_expanded(
  self : TreeKeyProjection[T, K],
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
  match self.check_bound_expanded_set_writable() {
    Some(err) => return self.record_error(err)
    None => ()
  }
  if node_rec.expanded == expanded {
    match self.expanded_set {
      Some(ext_set) =>
        self.expanded_filter.emit_set_key(
          ext_set,
          key,
          expanded,
          self.has_active_expanded_sub(),
        )
      None => ()
    }
    return Ok(false)
  }

  let prev_expanded = node_rec.expanded
  node_rec.expanded = expanded
  let is_vis = self.visible_indices.contains(key)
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
    match self.expanded_set {
      Some(ext_set) => {
        if !self.is_parent_active() ||
          !ext_set.is_alive() ||
          ext_set.is_readonly() {
          return
        }
        self.expanded_filter.emit_set_key(
          ext_set,
          key,
          expanded,
          self.has_active_expanded_sub(),
        )
      }
      None => ()
    }
  })
  match apply_err {
    Some(err) => self.record_error(err)
    None => Ok(true)
  }
}

///|
/// Expands `key`. Returns `Ok(true)` if its state transitioned from collapsed
/// to expanded, `Ok(false)` if already expanded.
pub fn[T, K : Hash + Eq] TreeKeyProjection::expand(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Result[Bool, ReconcileError[K]] {
  self.set_expanded(key, true)
}

///|
/// Collapses `key`. Returns `Ok(true)` if its state transitioned from expanded
/// to collapsed, `Ok(false)` if already collapsed.
pub fn[T, K : Hash + Eq] TreeKeyProjection::collapse(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Result[Bool, ReconcileError[K]] {
  self.set_expanded(key, false)
}

///|
/// Toggles `key`'s expanded state and returns the new expanded state (`true`
/// if now expanded, `false` if now collapsed).
pub fn[T, K : Hash + Eq] TreeKeyProjection::toggle(
  self : TreeKeyProjection[T, K],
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
/// Expands every node in the tree using an explicit stack (zero recursion,
/// zero child `OwnerScope` allocation) and synchronizes `target` and any bound
/// external `expanded_keys` (preserving unrelated external keys).
pub fn[T, K : Hash + Eq] TreeKeyProjection::expand_all(
  self : TreeKeyProjection[T, K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  if !self.target.is_alive() || self.target.is_readonly() {
    return self.record_error(
      InvalidPatch("target RxList is disposed or readonly"),
    )
  }
  match self.check_bound_expanded_set_writable() {
    Some(err) => return self.record_error(err)
    None => ()
  }

  let total = self.nodes.length()
  let all_visible : Array[K] = Array(capacity=total)
  let next_indices : Map[K, Int32] = Map([], capacity=total)
  let stack : Array[K] = []
  let mut r = self.root_keys.length() - 1
  while r >= 0 {
    stack.push(self.root_keys[r])
    r -= 1
  }
  let mut any_changed = false
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    let idx = all_visible.length()
    all_visible.push(cur)
    next_indices.set(cur, idx)
    match self.nodes.get(cur) {
      Some(cn) => {
        if !cn.expanded {
          cn.expanded = true
          any_changed = true
        }
        let mut j = cn.children.length() - 1
        while j >= 0 {
          stack.push(cn.children[j])
          j -= 1
        }
      }
      None => ()
    }
  }

  let vis_changed = all_visible.length() != self.visible_keys.length()
  self.visible_keys = all_visible
  self.visible_indices = next_indices
  self.dirty_index_from = all_visible.length()

  self.rt.batch(fn() {
    if vis_changed {
      self.target.replace_data(all_visible)
      self.total_splices += 1
    }
    match self.expanded_set {
      Some(ext_set) => {
        if !self.is_parent_active() ||
          !ext_set.is_alive() ||
          ext_set.is_readonly() {
          return
        }
        let current = ext_set.peek_array()
        let next_ext : Array[K] = Array(
          capacity=all_visible.length() + current.length(),
        )
        for i = 0; i < current.length(); i = i + 1 {
          let k = current[i]
          if !self.nodes.contains(k) {
            next_ext.push(k)
          }
        }
        for i = 0; i < all_visible.length(); i = i + 1 {
          next_ext.push(all_visible[i])
        }
        self.expanded_filter.emit_batch(
          ext_set,
          replace_with=next_ext,
          has_active_sub=self.has_active_expanded_sub(),
        )
      }
      None => ()
    }
  })

  if any_changed {
    self.expand_ops += 1
  }
  Ok(())
}

///|
/// Collapses every node in the tree to root level (zero recursion, zero child
/// `OwnerScope` allocation) and synchronizes `target` and any bound external
/// `expanded_keys` (preserving unrelated external keys).
pub fn[T, K : Hash + Eq] TreeKeyProjection::collapse_all(
  self : TreeKeyProjection[T, K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  if !self.target.is_alive() || self.target.is_readonly() {
    return self.record_error(
      InvalidPatch("target RxList is disposed or readonly"),
    )
  }
  match self.check_bound_expanded_set_writable() {
    Some(err) => return self.record_error(err)
    None => ()
  }

  let mut any_changed = false
  self.nodes.each(fn(_k, rec) {
    if rec.expanded {
      rec.expanded = false
      any_changed = true
    }
  })

  let next_visible = self.root_keys.copy()
  let next_indices = build_visible_index_map(next_visible)
  let vis_changed = next_visible.length() != self.visible_keys.length()
  self.visible_keys = next_visible
  self.visible_indices = next_indices
  self.dirty_index_from = next_visible.length()

  self.rt.batch(fn() {
    if vis_changed {
      self.target.replace_data(next_visible)
      self.total_splices += 1
    }
    match self.expanded_set {
      Some(ext_set) => {
        if !self.is_parent_active() ||
          !ext_set.is_alive() ||
          ext_set.is_readonly() {
          return
        }
        let current = ext_set.peek_array()
        let next_ext : Array[K] = []
        for i = 0; i < current.length(); i = i + 1 {
          let k = current[i]
          if !self.nodes.contains(k) {
            next_ext.push(k)
          }
        }
        self.expanded_filter.emit_batch(
          ext_set,
          replace_with=next_ext,
          has_active_sub=self.has_active_expanded_sub(),
        )
      }
      None => ()
    }
  })

  if any_changed {
    self.collapse_ops += 1
  }
  Ok(())
}

///|
/// Applies a batch of `@delta.SetPatch[K]` changes using two-phase
/// authoritative state merge and position-ordered idempotent visible
/// reconciliation (shallow-to-deep collapse first, then shallow-to-deep expand).
pub fn[T, K : Hash + Eq] TreeKeyProjection::apply_expanded_patches(
  self : TreeKeyProjection[T, K],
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
      if self.visible_indices.contains(k) {
        match self.nodes.get(k) {
          Some(rec) =>
            if !rec.children.is_empty() {
              needs_target_splice = true
              break
            }
          None => ()
        }
      }
    }
    if !needs_target_splice {
      for i = 0; i < to_expand.length(); i = i + 1 {
        let k = to_expand[i]
        if self.visible_indices.contains(k) {
          match self.nodes.get(k) {
            Some(rec) =>
              if !rec.children.is_empty() {
                needs_target_splice = true
                break
              }
            None => ()
          }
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

  // Synchronize visible indices once before Phase 2 so position-ordered
  // Collapse and Expand passes run with zero per-node rescans.
  self.ensure_visible_indices_synced()

  let vis_collapses : Array[(K, Int32)] = []
  let hidden_collapses : Array[K] = []
  for i = 0; i < to_collapse.length(); i = i + 1 {
    let k = to_collapse[i]
    match self.visible_indices.get(k) {
      Some(vidx) => vis_collapses.push((k, vidx))
      None => hidden_collapses.push(k)
    }
  }
  if vis_collapses.length() > 1 {
    vis_collapses.sort_by(fn(a, b) { a.1.compare(b.1) })
  }

  // Phase 2: Reconcile visible projection inside a single Runtime batch.
  let mut apply_err : ReconcileError[K]? = None
  let mut any_committed = false
  let mut applied_collapse : Int32 = 0
  let mut entered_expand = false
  let mut vis_expands_ref : Array[(K, Int32)] = []
  let mut applied_expand : Int32 = 0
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
      if !self.visible_indices.contains(k) {
        self.collapse_ops += 1
        applied_collapse = i + 1
        continue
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
            applied_collapse = i + 1
            continue
          }
        }
      }
      match self.collapse_visible_node_at(k, actual_pos) {
        Ok(desc_count) => {
          any_committed = true
          applied_collapse = i + 1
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
      entered_expand = true
      if cum_deleted > 0 || self.dirty_index_from < self.visible_keys.length() {
        self.ensure_visible_indices_synced()
      }
      let vis_expands : Array[(K, Int32)] = []
      let hidden_expands : Array[K] = []
      for i = 0; i < to_expand.length(); i = i + 1 {
        let k = to_expand[i]
        match self.visible_indices.get(k) {
          Some(vidx) => vis_expands.push((k, vidx))
          None => hidden_expands.push(k)
        }
      }
      if vis_expands.length() > 1 {
        vis_expands.sort_by(fn(a, b) { a.1.compare(b.1) })
      }
      vis_expands_ref = vis_expands
      let mut cum_inserted : Int32 = 0
      for i = 0; i < vis_expands.length(); i = i + 1 {
        if !self.is_parent_active() {
          apply_err = Some(ParentScopeDisposed)
          return
        }
        let (k, init_pos) = vis_expands[i]
        if !self.visible_indices.contains(k) {
          applied_expand = i + 1
          continue
        }
        let cur_pos = init_pos + cum_inserted
        let actual_pos = if cur_pos >= 0 &&
          cur_pos < self.visible_keys.length() &&
          self.visible_keys[cur_pos] == k {
          cur_pos
        } else {
          match self.visible_index_of(k) {
            Some(p) => p
            None => {
              applied_expand = i + 1
              continue
            }
          }
        }
        match self.expand_visible_node_at(k, actual_pos) {
          Ok(ins_len) => {
            any_committed = true
            applied_expand = i + 1
            cum_inserted = actual_pos - init_pos + ins_len
          }
          Err(err) => {
            apply_err = Some(err)
            return
          }
        }
      }
      for i = 0; i < hidden_expands.length(); i = i + 1 {
        if !self.visible_indices.contains(hidden_expands[i]) {
          self.expand_ops += 1
        }
      }
    }
  })

  match apply_err {
    Some(err) => {
      if !any_committed {
        for i = 0; i < changed_prev.length(); i = i + 1 {
          let (k, prev) = changed_prev[i]
          match self.nodes.get(k) {
            Some(rec) => rec.expanded = prev
            None => ()
          }
        }
      } else {
        for i = applied_collapse; i < vis_collapses.length(); i = i + 1 {
          let (k, _) = vis_collapses[i]
          if self.visible_indices.contains(k) {
            match self.nodes.get(k) {
              Some(rec) => rec.expanded = true
              None => ()
            }
          }
        }
        if !entered_expand {
          for i = 0; i < to_expand.length(); i = i + 1 {
            let k = to_expand[i]
            if self.visible_indices.contains(k) {
              match self.nodes.get(k) {
                Some(rec) => rec.expanded = false
                None => ()
              }
            }
          }
        } else {
          for i = applied_expand; i < vis_expands_ref.length(); i = i + 1 {
            let (k, _) = vis_expands_ref[i]
            if self.visible_indices.contains(k) {
              match self.nodes.get(k) {
                Some(rec) => rec.expanded = false
                None => ()
              }
            }
          }
        }
      }
      self.record_error(err)
    }
    None => Ok(())
  }
}

///|
fn[T, K : Hash + Eq] TreeKeyProjection::commit_parsed_subtree_insert(
  self : TreeKeyProjection[T, K],
  parent : K?,
  insert_idx : Int32,
  base_depth : Int32,
  root_visible : Bool,
  parsed_nodes : Map[K, TreeNodeRecord[T, K]],
  top_keys : Array[K],
  vis_keys : Array[K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  if top_keys.is_empty() {
    return Ok(())
  }
  let top_key = top_keys[0]

  let mut insert_vis_pos_opt : Int32? = None
  if root_visible && !vis_keys.is_empty() {
    if !self.target.is_alive() || self.target.is_readonly() {
      return self.record_error(
        InvalidPatch("target RxList is disposed or readonly"),
      )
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
    insert_vis_pos_opt = Some(insert_vis_pos)
  }

  self.rt.batch(fn() {
    // 1. Merge parsed nodes into authoritative tree table.
    parsed_nodes.each(fn(k, rec) { self.nodes.set(k, rec) })

    // 2. Link top_key into parent's children (or root_keys).
    match parent {
      None => tree_array_insert_at(self.root_keys, insert_idx, top_key)
      Some(pk) =>
        match self.nodes.get(pk) {
          Some(prec) => tree_array_insert_at(prec.children, insert_idx, top_key)
          None => ()
        }
    }

    // 3. Emit single local Splice if inserted subtree is visible.
    match insert_vis_pos_opt {
      Some(insert_vis_pos) => {
        let ins_len = vis_keys.length()
        splice_array_in_place(self.visible_keys, insert_vis_pos, 0, vis_keys)
        for i = 0; i < ins_len; i = i + 1 {
          self.visible_indices.set(vis_keys[i], insert_vis_pos + i)
        }
        if insert_vis_pos <= self.dirty_index_from {
          self.dirty_index_from = insert_vis_pos + ins_len
        }
        ignore(self.target.splice(insert_vis_pos, 0, inserted=vis_keys))
        self.total_splices += 1
      }
      None => ()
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
/// optional external `expanded_keys` liveness, and tree-wide key uniqueness
/// (including collapsed subtrees) iteratively via an explicit stack before any
/// mutation.
pub fn[T, K : Hash + Eq] TreeKeyProjection::insert_subtree(
  self : TreeKeyProjection[T, K],
  parent? : K,
  index? : Int32,
  node : TreeNodeInput[T, K],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  match self.expanded_set {
    Some(ext_set) =>
      if !ext_set.is_alive() {
        return self.record_error(InvalidPatch("expanded_keys RxSet is disposed"))
      }
    None => ()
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
            self.visible_indices.contains(pk) && prec.expanded,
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
  let (parsed_nodes, top_keys, vis_keys, _exp_keys) = match
    parse_tree_inputs(
      [node],
      parent,
      base_depth,
      root_visible,
      Some(self.nodes),
      self.expanded_set,
    ) {
    Ok(res) => res
    Err(err) => return self.record_error(err)
  }
  self.commit_parsed_subtree_insert(
    parent, insert_idx, base_depth, root_visible, parsed_nodes, top_keys, vis_keys,
  )
}

///|
/// Incrementally inserts a domain subtree under `parent` (`None` inserts a new
/// root) at `index` using explicit `key_of` / `children_of` / optional
/// `is_expanded` accessors without recursion.
pub fn[T, K : Hash + Eq] TreeKeyProjection::insert_subtree_with_accessor(
  self : TreeKeyProjection[T, K],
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
  match self.expanded_set {
    Some(ext_set) =>
      if !ext_set.is_alive() {
        return self.record_error(InvalidPatch("expanded_keys RxSet is disposed"))
      }
    None => ()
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
            self.visible_indices.contains(pk) && prec.expanded,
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
  let (parsed_nodes, top_keys, vis_keys, _exp_keys) = match
    parse_tree_with_accessor(
      [root],
      key_of,
      children_of,
      is_expanded,
      parent,
      base_depth,
      root_visible,
      Some(self.nodes),
      self.expanded_set,
    ) {
    Ok(res) => res
    Err(err) => return self.record_error(err)
  }
  self.commit_parsed_subtree_insert(
    parent, insert_idx, base_depth, root_visible, parsed_nodes, top_keys, vis_keys,
  )
}

///|
/// Removes `key` and its entire subtree (both visible and collapsed
/// descendants) using an explicit stack, emitting at most one local `Splice` on
/// `target`.
///
/// Returns the total number of tree nodes removed.
pub fn[T, K : Hash + Eq] TreeKeyProjection::remove_subtree(
  self : TreeKeyProjection[T, K],
  key : K,
) -> Result[Int32, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  let target_rec = match self.nodes.get(key) {
    Some(r) => r
    None => return self.record_error(NodeNotFound(key))
  }
  let is_vis = self.visible_indices.contains(key)
  if is_vis && (!self.target.is_alive() || self.target.is_readonly()) {
    return self.record_error(
      InvalidPatch("target RxList is disposed or readonly"),
    )
  }

  let all_keys = self.collect_all_subtree_keys(key)
  let removed_total = all_keys.length()

  self.rt.batch(fn() {
    // 1. Remove visible span via a single local Splice.
    if is_vis {
      match self.visible_index_of(key) {
        Some(pos) => {
          let vis_span = 1 +
            self.visible_descendant_count(pos, target_rec.depth)
          for i = pos; i < pos + vis_span; i = i + 1 {
            self.visible_indices.remove(self.visible_keys[i])
          }
          splice_array_in_place(self.visible_keys, pos, vis_span, [])
          if pos < self.dirty_index_from {
            self.dirty_index_from = pos
          }
          ignore(self.target.splice(pos, vis_span, inserted=[]))
          self.total_splices += 1
        }
        None => ()
      }
    }

    // 2. Unlink from parent (or root_keys).
    match target_rec.parent {
      None => ignore(tree_array_remove_first(self.root_keys, key))
      Some(pk) =>
        match self.nodes.get(pk) {
          Some(prec) => ignore(tree_array_remove_first(prec.children, key))
          None => ()
        }
    }

    // 3. Remove all subtree records from authoritative table.
    for i = 0; i < all_keys.length(); i = i + 1 {
      self.nodes.remove(all_keys[i])
    }
  })

  self.remove_ops += 1
  Ok(removed_total)
}

///|
/// Updates the payload `data` of `key` in place with zero `target` list
/// mutations and zero scope allocations.
pub fn[T, K : Hash + Eq] TreeKeyProjection::update_data(
  self : TreeKeyProjection[T, K],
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
  self.update_ops += 1
  Ok(())
}

///|
/// Atomically replaces the entire tree with `roots` after validating scope
/// liveness, target writability, bound `expanded_keys` writability, and
/// full-tree key uniqueness via an explicit stack.
///
/// Each `TreeNodeInput.expanded` determines the new tree's authoritative
/// expanded state. When an external `expanded_keys` `RxSet` is bound, unrelated
/// keys belonging to neither the old nor the new tree are preserved while the
/// tree's key domain is synchronized to the new tree's expanded keys via
/// `SelfExpandedPatchFilter` (`RxSet::replace` / `clear`, triggering 0
/// redundant `apply_expanded_patches` runs).
pub fn[T, K : Hash + Eq] TreeKeyProjection::replace_roots(
  self : TreeKeyProjection[T, K],
  roots : Array[TreeNodeInput[T, K]],
) -> Result[Unit, ReconcileError[K]] {
  if !self.is_parent_active() {
    return self.record_error(ParentScopeDisposed)
  }
  if !self.target.is_alive() || self.target.is_readonly() {
    return self.record_error(
      InvalidPatch("target RxList is disposed or readonly"),
    )
  }
  match self.check_bound_expanded_set_writable() {
    Some(err) => return self.record_error(err)
    None => ()
  }

  let (next_nodes, next_roots, next_visible, next_expanded) = match
    parse_tree_inputs(roots, None, 0, true, None, None) {
    Ok(res) => res
    Err(err) => return self.record_error(err)
  }

  let old_nodes = self.nodes
  let next_ext_opt : Array[K]? = match self.expanded_set {
    Some(ext_set) => {
      let current = ext_set.peek_array()
      let next_ext : Array[K] = Array(
        capacity=next_expanded.length() + current.length(),
      )
      for i = 0; i < current.length(); i = i + 1 {
        let k = current[i]
        if !old_nodes.contains(k) && !next_nodes.contains(k) {
          next_ext.push(k)
        }
      }
      for i = 0; i < next_expanded.length(); i = i + 1 {
        next_ext.push(next_expanded[i])
      }
      Some(next_ext)
    }
    None => None
  }

  let next_indices = build_visible_index_map(next_visible)
  self.nodes = next_nodes
  self.root_keys = next_roots
  self.visible_keys = next_visible
  self.visible_indices = next_indices
  self.dirty_index_from = next_visible.length()

  self.rt.batch(fn() {
    if !(next_visible.is_empty() && self.target.peek_length() == 0) {
      self.target.replace_data(next_visible)
      self.total_splices += 1
    }
    match (self.expanded_set, next_ext_opt) {
      (Some(ext_set), Some(next_ext)) => {
        if !self.is_parent_active() ||
          !ext_set.is_alive() ||
          ext_set.is_readonly() {
          return
        }
        self.expanded_filter.emit_batch(
          ext_set,
          replace_with=next_ext,
          has_active_sub=self.has_active_expanded_sub(),
        )
      }
      _ => ()
    }
  })

  Ok(())
}
