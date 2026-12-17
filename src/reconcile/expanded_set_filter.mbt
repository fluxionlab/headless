///|
/// Package-private record of a `SetPatch` emitted by a tree projection's own
/// imperative sync onto its bound `expanded_set : @delta.RxSet[K]`.
///
/// Shared by `TreeProjection` and `TreeKeyProjection`.
priv enum SelfExpandedPatch[K] {
  SelfAdd(K)
  SelfDelete(K)
  SelfReplace(added~ : Array[K], deleted~ : Array[K])
}

///|
/// Single-authority self-emitted `SetPatch` filter shared by `TreeProjection`
/// and `TreeKeyProjection`.
///
/// - Imperative writes to `expanded_set` go through `emit_add`, `emit_delete`,
///   `emit_set_key`, or `emit_batch` which pre-check liveness, mutability, and
///   effective membership diff so every queued `SelfExpandedPatch` corresponds
///   strictly 1:1 with one emitted `@delta.SetPatch`.
/// - `filter_incoming` atomically drains `self_emitted` on delivery (safe
///   under re-entrant callbacks) and dispatches across three branches:
///   1. Pure external (`expected.is_empty()`): zero-overhead passthrough.
///   2. Pure self exact match (`patches.length() == expected.length()` and
///      pairwise equal, with `SelfReplace` compared as unordered sets):
///      returns `None` (0 redundant `apply_expanded_patches` runs under both
///      `rt.batch` and `QueueScheduler`).
///   3. Mixed batch / length mismatch: folds `patches` in strict emission order
///      into net desired expanded states and emits minimal `Add`/`Delete` diffs
///      against current authoritative node states (or `None` if already synced).
priv struct SelfExpandedPatchFilter[K] {
  mut self_emitted : Array[SelfExpandedPatch[K]]
}

///|
fn[K] SelfExpandedPatchFilter::new() -> SelfExpandedPatchFilter[K] {
  { self_emitted: [], }
}

///|
fn[K] SelfExpandedPatchFilter::clear(self : SelfExpandedPatchFilter[K]) -> Unit {
  self.self_emitted = []
}

///|
fn[K : Hash + Eq] SelfExpandedPatchFilter::emit_add(
  self : SelfExpandedPatchFilter[K],
  set : @delta.RxSet[K],
  key : K,
  has_active_sub : Bool,
) -> Unit {
  if !set.is_alive() || set.is_readonly() || set.peek_has(key) {
    return
  }
  if has_active_sub {
    self.self_emitted.push(SelfAdd(key))
  }
  set.add(key)
}

///|
fn[K : Hash + Eq] SelfExpandedPatchFilter::emit_delete(
  self : SelfExpandedPatchFilter[K],
  set : @delta.RxSet[K],
  key : K,
  has_active_sub : Bool,
) -> Unit {
  if !set.is_alive() || set.is_readonly() || !set.peek_has(key) {
    return
  }
  if has_active_sub {
    self.self_emitted.push(SelfDelete(key))
  }
  set.delete(key)
}

///|
fn[K : Hash + Eq] SelfExpandedPatchFilter::emit_set_key(
  self : SelfExpandedPatchFilter[K],
  set : @delta.RxSet[K],
  key : K,
  expanded : Bool,
  has_active_sub : Bool,
) -> Unit {
  if expanded {
    self.emit_add(set, key, has_active_sub)
  } else {
    self.emit_delete(set, key, has_active_sub)
  }
}

///|
/// Batch imperative write entrypoint supporting bulk adds, deletes, and full
/// set replacement/clear (`replace_with=Some([])` delegates to `RxSet::clear`,
/// `replace_with=Some(items)` computes exact membership diff and delegates to
/// `RxSet::replace`).
fn[K : Hash + Eq] SelfExpandedPatchFilter::emit_batch(
  self : SelfExpandedPatchFilter[K],
  set : @delta.RxSet[K],
  add~ : Array[K] = [],
  delete~ : Array[K] = [],
  replace_with? : Array[K],
  has_active_sub~ : Bool,
) -> Unit {
  if !set.is_alive() || set.is_readonly() {
    return
  }
  match replace_with {
    Some(items) => {
      if items.is_empty() {
        if set.peek_size() == 0 {
          return
        }
        if has_active_sub {
          let deleted = set.peek_array()
          self.self_emitted.push(SelfReplace(added=[], deleted~))
        }
        set.clear()
        return
      }
      let dedup : Map[K, Unit] = Map([], capacity=items.length())
      let added : Array[K] = []
      for i = 0; i < items.length(); i = i + 1 {
        let x = items[i]
        if !dedup.contains(x) {
          dedup.set(x, ())
          if !set.peek_has(x) {
            added.push(x)
          }
        }
      }
      let current = set.peek_array()
      let deleted : Array[K] = []
      for i = 0; i < current.length(); i = i + 1 {
        let x = current[i]
        if !dedup.contains(x) {
          deleted.push(x)
        }
      }
      if added.is_empty() && deleted.is_empty() {
        return
      }
      if has_active_sub {
        self.self_emitted.push(SelfReplace(added~, deleted~))
      }
      set.replace(items)
    }
    None => {
      for i = 0; i < delete.length(); i = i + 1 {
        self.emit_delete(set, delete[i], has_active_sub)
      }
      for i = 0; i < add.length(); i = i + 1 {
        self.emit_add(set, add[i], has_active_sub)
      }
    }
  }
}

///|
fn[K : Hash + Eq] key_arrays_equal_as_set(
  a : Array[K],
  b : Array[K],
) -> Bool {
  let len = a.length()
  if len != b.length() {
    return false
  }
  if len == 0 {
    return true
  }
  if len == 1 {
    return a[0] == b[0]
  }
  let mut same_order = true
  for i = 0; i < len; i = i + 1 {
    if a[i] != b[i] {
      same_order = false
      break
    }
  }
  if same_order {
    return true
  }
  let counts : Map[K, Int32] = Map([], capacity=len)
  for i = 0; i < len; i = i + 1 {
    let k = a[i]
    match counts.get(k) {
      Some(c) => counts.set(k, c + 1)
      None => counts.set(k, 1)
    }
  }
  for i = 0; i < len; i = i + 1 {
    let k = b[i]
    match counts.get(k) {
      Some(c) =>
        if c <= 1 {
          counts.remove(k)
        } else {
          counts.set(k, c - 1)
        }
      None => return false
    }
  }
  counts.is_empty()
}

///|
fn[K : Hash + Eq] self_patch_matches_incoming(
  expected : SelfExpandedPatch[K],
  actual : @delta.SetPatch[K],
) -> Bool {
  match (expected, actual) {
    (SelfAdd(ek), @delta.SetPatch::Add(ak)) => ek == ak
    (SelfDelete(ek), @delta.SetPatch::Delete(ak)) => ek == ak
    (
      SelfReplace(added=ea, deleted=ed),
      @delta.SetPatch::Replace(added=aa, deleted=ad),
    ) => key_arrays_equal_as_set(ea, aa) && key_arrays_equal_as_set(ed, ad)
    _ => false
  }
}

///|
fn[K : Hash + Eq] SelfExpandedPatchFilter::filter_incoming(
  self : SelfExpandedPatchFilter[K],
  patches : Array[@delta.SetPatch[K]],
  current_expanded : (K) -> Bool?,
) -> Array[@delta.SetPatch[K]]? {
  let expected = self.self_emitted
  self.self_emitted = []
  if patches.is_empty() {
    return None
  }
  // Branch 1: pure external batch -> zero-overhead passthrough.
  if expected.is_empty() {
    return Some(patches)
  }
  // Branch 2: pure self-emitted exact match fast path -> 0 redundant runs.
  if patches.length() == expected.length() {
    let mut all_match = true
    for i = 0; i < patches.length(); i = i + 1 {
      if !self_patch_matches_incoming(expected[i], patches[i]) {
        all_match = false
        break
      }
    }
    if all_match {
      return None
    }
  }
  // Branch 3: mixed batch or length mismatch -> fold patches in strict emission
  // order into net desired state and compute minimal diff against current nodes.
  let desired : Map[K, Bool] = Map([])
  let touched : Array[K] = []
  for i = 0; i < patches.length(); i = i + 1 {
    match patches[i] {
      Add(k) => {
        if !desired.contains(k) {
          touched.push(k)
        }
        desired.set(k, true)
      }
      Delete(k) => {
        if !desired.contains(k) {
          touched.push(k)
        }
        desired.set(k, false)
      }
      Replace(added~, deleted~) => {
        for j = 0; j < deleted.length(); j = j + 1 {
          let k = deleted[j]
          if !desired.contains(k) {
            touched.push(k)
          }
          desired.set(k, false)
        }
        for j = 0; j < added.length(); j = j + 1 {
          let k = added[j]
          if !desired.contains(k) {
            touched.push(k)
          }
          desired.set(k, true)
        }
      }
    }
  }
  let effective : Array[@delta.SetPatch[K]] = []
  for i = 0; i < touched.length(); i = i + 1 {
    let k = touched[i]
    let want = desired.get(k).unwrap()
    match current_expanded(k) {
      Some(cur) =>
        if cur != want {
          if want {
            effective.push(@delta.SetPatch::Add(k))
          } else {
            effective.push(@delta.SetPatch::Delete(k))
          }
        }
      None => ()
    }
  }
  if effective.is_empty() {
    None
  } else {
    Some(effective)
  }
}
