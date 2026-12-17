///|
/// Returns the largest power of two `<= n` (requires `n >= 1`).
fn max_power_of_two(n : Int32) -> Int32 {
  let mut step : Int32 = 1
  let half = n / 2
  while step <= half {
    step = step << 1
  }
  step
}

///|
/// Incremental prefix-sum index (1-indexed Fenwick / Binary Indexed Tree)
/// maintaining variable non-negative item sizes (row heights or column widths)
/// with `O(log N)` single-item updates, prefix offset queries, and
/// offset-to-index binary search.
pub struct FenwickHeights {
  priv mut sizes : Array[Double]
  priv mut bit : Array[Double]
  priv mut last_op_steps : Int32
}

///|
/// Creates a `FenwickHeights` table of `count` items initialized to
/// `sanitize_size(default_size)`. Negative `count` clamps to `0`.
pub fn FenwickHeights::new(
  count : Int32,
  default_size : Double,
) -> FenwickHeights {
  let n = if count < 0 { 0 } else { count }
  let s = sanitize_size(default_size)
  let sizes : Array[Double] = Array::make(n, s)
  let bit : Array[Double] = Array::make(n + 1, 0.0)
  let tree : FenwickHeights = { sizes, bit, last_op_steps: 0 }
  tree.rebuild()
  tree
}

///|
/// Creates a `FenwickHeights` table from an explicit size array, sanitizing
/// every entry to a finite non-negative `Double` without aliasing `sizes`.
pub fn FenwickHeights::from_sizes(sizes : Array[Double]) -> FenwickHeights {
  let n = sizes.length()
  let sanitized : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    sanitized.push(sanitize_size(sizes[i]))
  }
  let bit : Array[Double] = Array::make(n + 1, 0.0)
  let tree : FenwickHeights = { sizes: sanitized, bit, last_op_steps: 0 }
  tree.rebuild()
  tree
}

///|
/// Rebuilds the internal 1-indexed BIT in `O(N)` time using pure non-negative
/// additions.
fn FenwickHeights::rebuild(self : FenwickHeights) -> Unit {
  let n = self.sizes.length()
  if self.bit.length() != n + 1 {
    self.bit = Array::make(n + 1, 0.0)
  } else {
    self.bit[0] = 0.0
  }
  for i = 0; i < n; i = i + 1 {
    self.bit[i + 1] = self.sizes[i]
  }
  for i = 1; i <= n; i = i + 1 {
    let parent = i + (i & -i)
    if parent <= n {
      self.bit[parent] = self.bit[parent] + self.bit[i]
    }
  }
}

///|
fn is_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn needs_precision_rebuild(old : Double, next : Double) -> Bool {
  (next > 0.0 && old > next * 1.0e12) ||
  (next == 0.0 && old > 1.0e12) ||
  (old > 1.0e15 && next < old)
}

///|
/// Applies a point delta at 0-based `index` in `O(log N)` time.
/// Returns `true` if any touched BIT node was non-finite or experienced
/// catastrophic cancellation requiring a clean `rebuild()`.
fn FenwickHeights::add_delta(
  self : FenwickHeights,
  index : Int32,
  delta : Double,
) -> Bool {
  let n = self.sizes.length()
  let mut i = index + 1
  let mut steps : Int32 = 0
  let mut needs_rebuild = false
  while i <= n {
    let cur = self.bit[i]
    let next = cur + delta
    let clamped = if next <= 0.0 { 0.0 } else { next }
    if !is_finite(cur) || !is_finite(next) {
      needs_rebuild = true
    } else if delta < 0.0 && needs_precision_rebuild(cur, clamped) {
      needs_rebuild = true
    }
    self.bit[i] = clamped
    i = i + (i & -i)
    steps += 1
  }
  self.last_op_steps = steps
  needs_rebuild
}

///|
/// Returns the number of tracked items.
pub fn FenwickHeights::length(self : FenwickHeights) -> Int32 {
  self.sizes.length()
}

///|
/// Returns `true` iff the size table is empty.
pub fn FenwickHeights::is_empty(self : FenwickHeights) -> Bool {
  self.sizes.is_empty()
}

///|
/// Returns the stored sanitized size at `index`, or `None` if out of bounds.
pub fn FenwickHeights::size_at(
  self : FenwickHeights,
  index : Int32,
) -> Double? {
  if index < 0 || index >= self.sizes.length() {
    None
  } else {
    Some(self.sizes[index])
  }
}

///|
/// Returns the prefix sum of sizes for `[0, count)` clamped to `[0, length]`.
fn FenwickHeights::prefix_sum(self : FenwickHeights, count : Int32) -> Double {
  let n = self.sizes.length()
  if count <= 0 || n == 0 {
    self.last_op_steps = 0
    return 0.0
  }
  let mut i = if count > n { n } else { count }
  let mut sum = 0.0
  let mut steps : Int32 = 0
  while i > 0 {
    sum = sum + self.bit[i]
    i = i - (i & -i)
    steps += 1
  }
  self.last_op_steps = steps
  if sum <= 0.0 {
    0.0
  } else {
    sum
  }
}

///|
/// Returns the cumulative start offset of `index` in `O(log N)` time.
/// `offset_of(0) == 0.0`, and `offset_of(length()) == total_size()`.
pub fn FenwickHeights::offset_of(
  self : FenwickHeights,
  index : Int32,
) -> Double {
  self.prefix_sum(index)
}

///|
/// Returns the total size of all items in `O(log N)` time.
pub fn FenwickHeights::total_size(self : FenwickHeights) -> Double {
  self.prefix_sum(self.sizes.length())
}

///|
/// Updates the size of item `index` in `O(log N)` time (falling back to a clean
/// `O(N)` rebuild only when catastrophic floating-point cancellation or
/// non-finite BIT overflow is detected).
/// Returns `true` iff `index` is in bounds and the sanitized size changed.
pub fn FenwickHeights::set_size(
  self : FenwickHeights,
  index : Int32,
  new_size : Double,
) -> Bool {
  if index < 0 || index >= self.sizes.length() {
    self.last_op_steps = 0
    return false
  }
  let s = sanitize_size(new_size)
  let old = self.sizes[index]
  if s == old {
    self.last_op_steps = 0
    return false
  }
  self.sizes[index] = s
  if needs_precision_rebuild(old, s) {
    self.rebuild()
    self.last_op_steps = 0
    return true
  }
  if self.add_delta(index, s - old) {
    self.rebuild()
    self.last_op_steps = 0
  }
  true
}

///|
/// Swaps the sizes of items `a` and `b` in `O(log N)` time (falling back to a
/// clean `O(N)` rebuild only when catastrophic cancellation or non-finite BIT
/// overflow is detected).
/// Returns `true` iff both indices are valid.
pub fn FenwickHeights::swap(
  self : FenwickHeights,
  a : Int32,
  b : Int32,
) -> Bool {
  let n = self.sizes.length()
  if a < 0 || a >= n || b < 0 || b >= n {
    self.last_op_steps = 0
    return false
  }
  if a == b {
    self.last_op_steps = 0
    return true
  }
  let sa = self.sizes[a]
  let sb = self.sizes[b]
  if sa != sb {
    self.sizes[a] = sb
    self.sizes[b] = sa
    if needs_precision_rebuild(sa, sb) || needs_precision_rebuild(sb, sa) {
      self.rebuild()
      self.last_op_steps = 0
    } else {
      let needs_rebuild_a = self.add_delta(a, sb - sa)
      let steps_a = self.last_op_steps
      let needs_rebuild_b = self.add_delta(b, sa - sb)
      if needs_rebuild_a || needs_rebuild_b {
        self.rebuild()
        self.last_op_steps = 0
      } else {
        self.last_op_steps = steps_a + self.last_op_steps
      }
    }
  } else {
    self.last_op_steps = 0
  }
  true
}

///|
/// Applies a structural splice (`delete_count` items removed at `start`,
/// replaced by `inserted_sizes`) and rebuilds the BIT in `O(N)`.
/// Returns `false` without mutating state if `start` or `delete_count` is invalid.
pub fn FenwickHeights::splice(
  self : FenwickHeights,
  start : Int32,
  delete_count : Int32,
  inserted_sizes : Array[Double],
) -> Bool {
  let n = self.sizes.length()
  if start < 0 || delete_count < 0 || start > n || delete_count > n - start {
    self.last_op_steps = 0
    return false
  }
  let ins_len = inserted_sizes.length()
  if delete_count == 0 && ins_len == 0 {
    self.last_op_steps = 0
    return true
  }
  let new_len = n - delete_count + ins_len
  let next : Array[Double] = Array(capacity=new_len)
  for i = 0; i < start; i = i + 1 {
    next.push(self.sizes[i])
  }
  for i = 0; i < ins_len; i = i + 1 {
    next.push(sanitize_size(inserted_sizes[i]))
  }
  let tail_start = start + delete_count
  for i = tail_start; i < n; i = i + 1 {
    next.push(self.sizes[i])
  }
  self.sizes = next
  self.rebuild()
  self.last_op_steps = 0
  true
}

///|
fn validate_block_range_checked(
  start : Int32,
  new_start : Int32,
  limit : Int32,
  length : Int32,
) -> Result[Unit, String] {
  if start < 0 || limit <= 0 || start >= length || limit > length - start {
    return Err("reorder start index out of range")
  }
  if new_start < 0 || new_start >= length || limit > length - new_start {
    return Err("reorder new_start index out of range")
  }
  Ok(())
}

///|
/// Validates that a `@delta.ReorderInfo` only references in-bounds indices
/// `[0, length)` and forms a valid closed bijection on moved indices across all
/// internal representations (`PERM`, `SWAP`, `REPOSITION`, `EXPLICIT`).
pub fn validate_reorder_info(
  info : @delta.ReorderInfo,
  length : Int32,
) -> Result[Unit, String] {
  if length < 0 {
    return Err("negative list length")
  }
  if info.moved_count < 0 {
    return Err("negative moved_count")
  }
  if info.moved_count > 0 && length == 0 {
    return Err("reorder on empty list")
  }
  match info.affected_range {
    Some((lo, hi)) =>
      if lo < 0 || hi < lo || hi >= length {
        return Err("reorder affected_range out of bounds")
      }
    None => ()
  }
  if info.is_canonical_reposition() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) =>
        validate_block_range_checked(start, new_start, limit, length)
      _ => Err("canonical reposition missing range metadata")
    }
  } else if info.is_canonical_swap() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) => {
        match validate_block_range_checked(start, new_start, limit, length) {
          Err(msg) => return Err(msg)
          Ok(_) => ()
        }
        let dist = if start > new_start {
          start - new_start
        } else {
          new_start - start
        }
        if limit > 1 && dist < limit {
          return Err("swap ranges overlap")
        }
        Ok(())
      }
      _ => Err("canonical swap missing range metadata")
    }
  } else if info.is_permutation() {
    let plen = info.permutation_length()
    if plen < 0 || plen > length {
      return Err("reorder permutation length exceeds list length")
    }
    Ok(())
  } else {
    match (info.kind, info.start, info.new_start, info.limit) {
      (Reposition | Swap, Some(start), Some(new_start), Some(limit)) => {
        if limit < 0 {
          return Err("negative reorder limit")
        }
        if start < 0 || new_start < 0 || start > length || new_start > length {
          return Err("reorder range index out of range")
        }
        if limit > 0 {
          if start >= length || limit > length - start {
            return Err("reorder start range out of bounds")
          }
          if new_start >= length || limit > length - new_start {
            return Err("reorder new_start range out of bounds")
          }
          if info.kind == Swap && start != new_start && limit > 1 {
            let dist = if start > new_start {
              start - new_start
            } else {
              new_start - start
            }
            if dist < limit {
              return Err("swap ranges overlap")
            }
          }
        }
      }
      _ => ()
    }
    let moves = info.moves()
    let seen_src : Map[Int32, Unit] = Map([], capacity=moves.length())
    let seen_dst : Map[Int32, Unit] = Map([], capacity=moves.length())
    for pair in moves {
      let (old_idx, new_idx) = pair
      if old_idx < 0 || old_idx >= length || new_idx < 0 || new_idx >= length {
        return Err("reorder move index out of bounds")
      }
      if seen_src.contains(old_idx) {
        return Err("reorder contains duplicate source index")
      }
      if seen_dst.contains(new_idx) {
        return Err("reorder contains duplicate destination index")
      }
      seen_src.set(old_idx, ())
      seen_dst.set(new_idx, ())
    }
    for src, _ in seen_src {
      if !seen_dst.contains(src) {
        return Err("reorder move set is not a closed permutation")
      }
    }
    Ok(())
  }
}

///|
/// Reorders stored sizes according to `info`.
/// Uses `O(limit * log N)` updates for small canonical swaps and `O(N)` rebuild
/// for general permutations. Returns `false` without mutating state if `info`
/// is invalid for the current length.
pub fn FenwickHeights::apply_reorder(
  self : FenwickHeights,
  info : @delta.ReorderInfo,
) -> Bool {
  let n = self.sizes.length()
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
  info.apply_to_array(self.sizes)
  self.rebuild()
  self.last_op_steps = 0
  true
}

///|
/// Replaces all stored sizes and rebuilds the BIT in `O(N)`.
pub fn FenwickHeights::replace_all(
  self : FenwickHeights,
  sizes : Array[Double],
) -> Unit {
  let n = sizes.length()
  let next : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    next.push(sanitize_size(sizes[i]))
  }
  self.sizes = next
  self.rebuild()
  self.last_op_steps = 0
}

///|
/// Clears all stored sizes.
pub fn FenwickHeights::clear(self : FenwickHeights) -> Unit {
  self.sizes = []
  self.bit = [0.0]
  self.last_op_steps = 0
}

///|
/// Largest `pos` in `[0, n]` such that `prefix_sum(pos) <= target`.
fn FenwickHeights::upper_bound_le(
  self : FenwickHeights,
  target : Double,
) -> Int32 {
  let n = self.sizes.length()
  if n == 0 || target < 0.0 {
    self.last_op_steps = 0
    return 0
  }
  let mut pos : Int32 = 0
  let mut acc = 0.0
  let mut step = max_power_of_two(n)
  let mut steps : Int32 = 0
  while step > 0 {
    let next = pos + step
    if next <= n && acc + self.bit[next] <= target {
      pos = next
      acc = acc + self.bit[next]
    }
    step = step >> 1
    steps += 1
  }
  self.last_op_steps = steps
  pos
}

///|
/// Largest `pos` in `[0, n]` such that `prefix_sum(pos) < target`.
fn FenwickHeights::lower_bound_lt(
  self : FenwickHeights,
  target : Double,
) -> Int32 {
  let n = self.sizes.length()
  if n == 0 || target <= 0.0 {
    self.last_op_steps = 0
    return 0
  }
  let mut pos : Int32 = 0
  let mut acc = 0.0
  let mut step = max_power_of_two(n)
  let mut steps : Int32 = 0
  while step > 0 {
    let next = pos + step
    if next <= n && acc + self.bit[next] < target {
      pos = next
      acc = acc + self.bit[next]
    }
    step = step >> 1
    steps += 1
  }
  self.last_op_steps = steps
  pos
}

///|
/// Finds the 0-based item index covering logical `offset` in `O(log N)` time.
///
/// Edge cases:
/// - Empty table returns `0`.
/// - `offset.is_nan()` or `offset <= 0.0` (including `-Infinity` and `-0.0`)
///   returns `0` (even when item 0 has `0.0` size).
/// - `+Infinity` returns `length() - 1`.
/// - For finite `offset > 0.0`, returns the first item whose end offset
///   strictly exceeds `offset`, clamped to `length() - 1` when
///   `offset >= total_size()`.
pub fn FenwickHeights::index_at_offset(
  self : FenwickHeights,
  offset : Double,
) -> Int32 {
  let n = self.sizes.length()
  if n == 0 {
    self.last_op_steps = 0
    return 0
  }
  if offset.is_nan() || offset <= 0.0 {
    self.last_op_steps = 0
    return 0
  }
  if offset.is_inf() {
    self.last_op_steps = 0
    return n - 1
  }
  let pos = self.upper_bound_le(offset)
  if pos >= n {
    n - 1
  } else {
    pos
  }
}

///|
/// Computes the half-open materialized index range `[start, end)` for a
/// viewport `[scroll_offset, scroll_offset + viewport_size)` expanded by
/// `overscan` items on each side, clamped to `[0, length()]`.
///
/// Edge cases:
/// - `scroll_offset.is_nan()` or `scroll_offset <= 0.0` (including `-Infinity`
///   and `-0.0`) clamps to `0.0`.
/// - `+Infinity` clamps to the end of the table consistently with
///   `index_at_offset(+Infinity)` and `clamp_scroll_offset(+Infinity)`:
///   `(max(0, length() - ov), length())` for positive-total tables and
///   `(max(0, length() - 1 - ov), length())` for all-zero tables.
pub fn FenwickHeights::visible_range(
  self : FenwickHeights,
  scroll_offset : Double,
  viewport_size : Double,
  overscan? : Int32 = 0,
) -> (Int32, Int32) {
  let n = self.sizes.length()
  if n == 0 {
    self.last_op_steps = 0
    return (0, 0)
  }
  let vh = sanitize_size(viewport_size)
  if vh <= 0.0 {
    self.last_op_steps = 0
    return (0, 0)
  }
  let sy = if scroll_offset.is_nan() || scroll_offset <= 0.0 {
    0.0
  } else {
    scroll_offset
  }
  let ov = if overscan < 0 { 0 } else { overscan }
  let mut total_steps : Int32 = 0
  let total = self.total_size()
  total_steps += self.last_op_steps
  if total > 0.0 && sy >= total {
    self.last_op_steps = total_steps
    let start = if n > ov { n - ov } else { 0 }
    return (start, n)
  }
  let vis_start = self.index_at_offset(sy)
  total_steps += self.last_op_steps
  let bottom = sy + vh
  let pos = self.lower_bound_lt(bottom)
  total_steps += self.last_op_steps
  self.last_op_steps = total_steps
  let raw_end = if pos < n { pos + 1 } else { n }
  let vis_end = if raw_end < vis_start { vis_start } else { raw_end }
  let start = if vis_start > ov { vis_start - ov } else { 0 }
  let end = if n - vis_end > ov { vis_end + ov } else { n }
  (start, end)
}
