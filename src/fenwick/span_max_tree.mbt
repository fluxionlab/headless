///|
/// Returns the smallest power of two `>= n` (returns `0` when `n <= 0`).
fn next_power_of_two(n : Int32) -> Int32 {
  if n <= 0 {
    return 0
  }
  let mut cap : Int32 = 1
  while cap < n && cap < 1_073_741_824 {
    cap = cap << 1
  }
  cap
}

///|
/// Iterative 1-indexed binary segment tree tracking the maximum non-negative
/// item span (e.g. off-screen wide row widths) with `O(log N)` point updates
/// and `O(1)` global maximum queries.
///
/// Internal layout:
/// - When `n == 0`: `leaf_cap = 0`, `tree = []`.
/// - When `n > 0`: `leaf_cap = next_power_of_two(n)`, `tree.length() == 2 * leaf_cap`.
///   The root sits at `tree[1]`, leaves occupy `tree[leaf_cap + i]` for
///   `0 <= i < n`, and unused trailing leaf slots hold `0.0`.
pub struct SpanMaxTree {
  priv mut n : Int32
  priv mut leaf_cap : Int32
  priv mut tree : Array[Double]
  priv mut last_op_steps : Int32
}

///|
/// Rebuilds the internal segment tree in `O(N)` time from an already-sanitized
/// span array.
fn SpanMaxTree::rebuild_from_sanitized(
  self : SpanMaxTree,
  sanitized : Array[Double],
) -> Unit {
  let n = sanitized.length()
  if n == 0 {
    self.n = 0
    self.leaf_cap = 0
    self.tree = []
    return
  }
  let cap = next_power_of_two(n)
  let tree : Array[Double] = Array::make(cap * 2, 0.0)
  for i = 0; i < n; i = i + 1 {
    tree[cap + i] = sanitized[i]
  }
  for i = cap - 1; i >= 1; i = i - 1 {
    let left = tree[i << 1]
    let right = tree[(i << 1) | 1]
    tree[i] = if left >= right { left } else { right }
  }
  self.n = n
  self.leaf_cap = cap
  self.tree = tree
}

///|
/// Creates a `SpanMaxTree` of `count` items initialized to
/// `sanitize_size(default_span)`. Negative `count` clamps to `0`.
pub fn SpanMaxTree::new(count : Int32, default_span : Double) -> SpanMaxTree {
  let n = if count < 0 { 0 } else { count }
  if n == 0 {
    return { n: 0, leaf_cap: 0, tree: [], last_op_steps: 0, }
  }
  let s = sanitize_size(default_span)
  let cap = next_power_of_two(n)
  let tree : Array[Double] = Array::make(cap * 2, 0.0)
  if s > 0.0 {
    for i = 0; i < n; i = i + 1 {
      tree[cap + i] = s
    }
    for i = cap - 1; i >= 1; i = i - 1 {
      let left = tree[i << 1]
      let right = tree[(i << 1) | 1]
      tree[i] = if left >= right { left } else { right }
    }
  }
  { n, leaf_cap: cap, tree, last_op_steps: 0, }
}

///|
/// Creates a `SpanMaxTree` from an explicit span array, sanitizing every entry
/// to a finite non-negative `Double` without aliasing `spans`.
pub fn SpanMaxTree::from_spans(spans : Array[Double]) -> SpanMaxTree {
  let n = spans.length()
  if n == 0 {
    return { n: 0, leaf_cap: 0, tree: [], last_op_steps: 0, }
  }
  let cap = next_power_of_two(n)
  let tree : Array[Double] = Array::make(cap * 2, 0.0)
  for i = 0; i < n; i = i + 1 {
    tree[cap + i] = sanitize_size(spans[i])
  }
  for i = cap - 1; i >= 1; i = i - 1 {
    let left = tree[i << 1]
    let right = tree[(i << 1) | 1]
    tree[i] = if left >= right { left } else { right }
  }
  { n, leaf_cap: cap, tree, last_op_steps: 0, }
}

///|
/// Returns the number of tracked items.
pub fn SpanMaxTree::length(self : SpanMaxTree) -> Int32 {
  self.n
}

///|
/// Returns `true` iff the span tree is empty.
pub fn SpanMaxTree::is_empty(self : SpanMaxTree) -> Bool {
  self.n == 0
}

///|
/// Returns the stored sanitized span at `index`, or `None` if out of bounds.
pub fn SpanMaxTree::span_at(self : SpanMaxTree, index : Int32) -> Double? {
  if index < 0 || index >= self.n {
    None
  } else {
    Some(self.tree[self.leaf_cap + index])
  }
}

///|
/// Returns the global maximum span across all tracked items in `O(1)` time.
/// Returns `0.0` for an empty tree.
pub fn SpanMaxTree::max_span(self : SpanMaxTree) -> Double {
  if self.n == 0 {
    0.0
  } else {
    self.tree[1]
  }
}

///|
/// Returns the maximum span in the half-open range `[start, end)` in
/// `O(log N)` time.
///
/// The range is automatically clamped to `[0, length())`. Returns `0.0` (with
/// `last_op_steps = 0`) if the tree is empty or if `start >= end` after
/// clamping.
pub fn SpanMaxTree::query_max(
  self : SpanMaxTree,
  start : Int32,
  end : Int32,
) -> Double {
  let n = self.n
  if n == 0 {
    self.last_op_steps = 0
    return 0.0
  }
  let mut l = if start < 0 { 0 } else if start > n { n } else { start }
  let mut r = if end < 0 { 0 } else if end > n { n } else { end }
  if l >= r {
    self.last_op_steps = 0
    return 0.0
  }
  l = l + self.leaf_cap
  r = r + self.leaf_cap
  let mut best = 0.0
  let mut steps : Int32 = 0
  while l < r {
    if (l & 1) == 1 {
      let v = self.tree[l]
      if v > best {
        best = v
      }
      l = l + 1
    }
    if (r & 1) == 1 {
      r = r - 1
      let v = self.tree[r]
      if v > best {
        best = v
      }
    }
    l = l >> 1
    r = r >> 1
    steps += 1
  }
  self.last_op_steps = steps
  best
}

///|
/// Updates the span of item `index` in `O(log N)` time.
/// Returns `true` iff `index` is in bounds and the sanitized span changed.
pub fn SpanMaxTree::set_span(
  self : SpanMaxTree,
  index : Int32,
  new_span : Double,
) -> Bool {
  if index < 0 || index >= self.n {
    self.last_op_steps = 0
    return false
  }
  let s = sanitize_size(new_span)
  let leaf = self.leaf_cap + index
  let old = self.tree[leaf]
  if s == old {
    self.last_op_steps = 0
    return false
  }
  self.tree[leaf] = s
  let mut pos = leaf >> 1
  let mut steps : Int32 = 0
  while pos >= 1 {
    let left = self.tree[pos << 1]
    let right = self.tree[(pos << 1) | 1]
    let merged = if left >= right { left } else { right }
    steps += 1
    if self.tree[pos] == merged {
      break
    }
    self.tree[pos] = merged
    pos = pos >> 1
  }
  self.last_op_steps = steps
  true
}

///|
/// Swaps the spans of items `a` and `b` in `O(log N)` time.
/// Returns `true` iff both indices are valid.
pub fn SpanMaxTree::swap(self : SpanMaxTree, a : Int32, b : Int32) -> Bool {
  if a < 0 || a >= self.n || b < 0 || b >= self.n {
    self.last_op_steps = 0
    return false
  }
  if a == b {
    self.last_op_steps = 0
    return true
  }
  let sa = self.tree[self.leaf_cap + a]
  let sb = self.tree[self.leaf_cap + b]
  if sa == sb {
    self.last_op_steps = 0
    return true
  }
  ignore(self.set_span(a, sb))
  let steps_a = self.last_op_steps
  ignore(self.set_span(b, sa))
  self.last_op_steps = steps_a + self.last_op_steps
  true
}

///|
/// Applies a structural splice (`delete_count` items removed at `start`,
/// replaced by `inserted_spans`) and rebuilds the segment tree in `O(N)`.
/// Returns `false` without mutating state if `start` or `delete_count` is invalid.
pub fn SpanMaxTree::splice(
  self : SpanMaxTree,
  start : Int32,
  delete_count : Int32,
  inserted_spans : Array[Double],
) -> Bool {
  let n = self.n
  if start < 0 || delete_count < 0 || start > n || delete_count > n - start {
    self.last_op_steps = 0
    return false
  }
  let ins_len = inserted_spans.length()
  if delete_count == 0 && ins_len == 0 {
    self.last_op_steps = 0
    return true
  }
  let new_len = n - delete_count + ins_len
  let next : Array[Double] = Array(capacity=new_len)
  let base = self.leaf_cap
  for i = 0; i < start; i = i + 1 {
    next.push(self.tree[base + i])
  }
  for i = 0; i < ins_len; i = i + 1 {
    next.push(sanitize_size(inserted_spans[i]))
  }
  let tail_start = start + delete_count
  for i = tail_start; i < n; i = i + 1 {
    next.push(self.tree[base + i])
  }
  self.rebuild_from_sanitized(next)
  self.last_op_steps = 0
  true
}

///|
/// Reorders stored spans according to `info`.
/// Uses `O(limit * log N)` swaps for small canonical swaps and `O(N)` rebuild
/// for general permutations. Returns `false` without mutating state if `info`
/// is invalid for the current length.
pub fn SpanMaxTree::apply_reorder(
  self : SpanMaxTree,
  info : @delta.ReorderInfo,
) -> Bool {
  let n = self.n
  match validate_reorder_info(info, n) {
    Err(_) => {
      self.last_op_steps = 0
      return false
    }
    Ok(_) => ()
  }
  if info.moved_count == 0 {
    self.last_op_steps = 0
    return true
  }
  if info.is_canonical_swap() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) =>
        if limit <= 64 {
          let mut total_steps : Int32 = 0
          for i = 0; i < limit; i = i + 1 {
            ignore(self.swap(start + i, new_start + i))
            total_steps += self.last_op_steps
          }
          self.last_op_steps = total_steps
          return true
        }
      _ => ()
    }
  }
  let vals : Array[Double] = Array(capacity=n)
  let base = self.leaf_cap
  for i = 0; i < n; i = i + 1 {
    vals.push(self.tree[base + i])
  }
  info.apply_to_array(vals)
  self.rebuild_from_sanitized(vals)
  self.last_op_steps = 0
  true
}

///|
/// Replaces all stored spans and rebuilds the segment tree in `O(N)`.
pub fn SpanMaxTree::replace_all(
  self : SpanMaxTree,
  spans : Array[Double],
) -> Unit {
  let n = spans.length()
  let next : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    next.push(sanitize_size(spans[i]))
  }
  self.rebuild_from_sanitized(next)
  self.last_op_steps = 0
}

///|
/// Clears all stored spans.
pub fn SpanMaxTree::clear(self : SpanMaxTree) -> Unit {
  self.n = 0
  self.leaf_cap = 0
  self.tree = []
  self.last_op_steps = 0
}
