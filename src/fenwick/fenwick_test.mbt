///|
fn bb_abs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn bb_next_u32(state : Ref[UInt]) -> UInt {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state.val = x
  x
}

///|
fn bb_rand_int(state : Ref[UInt], bound : Int32) -> Int32 {
  (bb_next_u32(state) % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn naive_offset_of(sizes : Array[Double], index : Int32) -> Double {
  let n = sizes.length()
  if index <= 0 || n == 0 {
    return 0.0
  }
  let end = if index > n { n } else { index }
  let mut sum = 0.0
  for i = 0; i < end; i = i + 1 {
    sum = sum + sizes[i]
  }
  sum
}

///|
fn naive_index_at_offset(sizes : Array[Double], offset : Double) -> Int32 {
  let n = sizes.length()
  if n == 0 {
    return 0
  }
  if offset.is_nan() || offset <= 0.0 {
    return 0
  }
  if offset.is_inf() {
    return n - 1
  }
  let mut acc = 0.0
  for i = 0; i < n; i = i + 1 {
    acc = acc + sizes[i]
    if acc > offset {
      return i
    }
  }
  n - 1
}

///|
fn naive_visible_range(
  sizes : Array[Double],
  scroll_offset : Double,
  viewport_size : Double,
  overscan : Int32,
) -> (Int32, Int32) {
  let n = sizes.length()
  if n == 0 {
    return (0, 0)
  }
  let vh = @fenwick.sanitize_size(viewport_size)
  if vh <= 0.0 {
    return (0, 0)
  }
  let sy = @fenwick.sanitize_size(scroll_offset)
  let ov = if overscan < 0 { 0 } else { overscan }
  let total = naive_offset_of(sizes, n)
  if total > 0.0 && sy >= total {
    let start = if n > ov { n - ov } else { 0 }
    return (start, n)
  }
  let vis_start = naive_index_at_offset(sizes, sy)
  let bottom = sy + vh
  let mut acc = 0.0
  let mut pos : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    if acc + sizes[i] < bottom {
      acc = acc + sizes[i]
      pos = i + 1
    } else {
      break
    }
  }
  let raw_end = if pos < n { pos + 1 } else { n }
  let vis_end = if raw_end < vis_start { vis_start } else { raw_end }
  let start = if vis_start > ov { vis_start - ov } else { 0 }
  let end = if n - vis_end > ov { vis_end + ov } else { n }
  (start, end)
}

///|
fn assert_matches_naive(
  tree : @fenwick.FenwickHeights,
  expected : Array[Double],
) -> Unit raise {
  let n = expected.length()
  assert_eq(tree.length(), n)
  assert_eq(tree.is_empty(), n == 0)
  assert_eq(tree.size_at(-1), None)
  assert_eq(tree.size_at(n), None)
  for i = 0; i < n; i = i + 1 {
    assert_eq(tree.size_at(i), Some(expected[i]))
    assert_true(bb_abs(tree.offset_of(i) - naive_offset_of(expected, i)) < 1.0e-9)
  }
  let total = naive_offset_of(expected, n)
  assert_true(bb_abs(tree.total_size() - total) < 1.0e-9)
  assert_true(bb_abs(tree.offset_of(n) - total) < 1.0e-9)
  assert_true(bb_abs(tree.offset_of(n + 5) - total) < 1.0e-9)
  assert_eq(tree.offset_of(-3), 0.0)
}

///|
test "sanitize_size normalizes NaN, infinities, negatives, and -0.0" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  let neg_zero = -0.0

  assert_eq(@fenwick.sanitize_size(0.0), 0.0)
  assert_eq(@fenwick.sanitize_size(42.5), 42.5)
  assert_eq(@fenwick.sanitize_size(1.0e7), 1.0e7)

  let s_nan = @fenwick.sanitize_size(nan)
  assert_false(s_nan.is_nan())
  assert_eq(s_nan, 0.0)

  assert_eq(@fenwick.sanitize_size(pos_inf), 0.0)
  assert_eq(@fenwick.sanitize_size(neg_inf), 0.0)
  assert_eq(@fenwick.sanitize_size(-1.0), 0.0)
  assert_eq(@fenwick.sanitize_size(-1.0e9), 0.0)

  // Verify -0.0 becomes +0.0 (1.0 / +0.0 == +Inf > 0.0, whereas 1.0 / -0.0 == -Inf).
  let s_nz = @fenwick.sanitize_size(neg_zero)
  assert_eq(s_nz, 0.0)
  assert_true(1.0 / s_nz > 0.0)
}

///|
test "FenwickHeights constructors, sanitization, and non-aliasing" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // Negative and zero counts construct empty tables.
  let empty_neg = @fenwick.FenwickHeights::new(-10, 24.0)
  assert_true(empty_neg.is_empty())
  assert_eq(empty_neg.length(), 0)
  assert_eq(empty_neg.total_size(), 0.0)
  assert_eq(empty_neg.offset_of(0), 0.0)
  assert_eq(empty_neg.size_at(0), None)
  assert_eq(empty_neg.index_at_offset(0.0), 0)
  assert_eq(empty_neg.index_at_offset(100.0), 0)
  assert_eq(empty_neg.index_at_offset(pos_inf), 0)
  assert_eq(empty_neg.visible_range(0.0, 100.0), (0, 0))

  // Non-finite / negative default sizes clamp to 0.0.
  let t_nan = @fenwick.FenwickHeights::new(3, nan)
  assert_matches_naive(t_nan, [0.0, 0.0, 0.0])
  let t_inf = @fenwick.FenwickHeights::new(2, pos_inf)
  assert_matches_naive(t_inf, [0.0, 0.0])
  let t_neg = @fenwick.FenwickHeights::new(2, -5.0)
  assert_matches_naive(t_neg, [0.0, 0.0])

  // from_sizes sanitizes all inputs and does not alias the caller array.
  let raw : Array[Double] = [10.0, -5.0, nan, pos_inf, neg_inf, -0.0, 25.5]
  let tree = @fenwick.FenwickHeights::from_sizes(raw)
  raw[0] = 999.0
  assert_matches_naive(tree, [10.0, 0.0, 0.0, 0.0, 0.0, 0.0, 25.5])

  // Setting a 0.0 entry to another non-positive/non-finite value returns false.
  assert_false(tree.set_size(1, nan))
  assert_false(tree.set_size(1, pos_inf))
  assert_false(tree.set_size(1, -99.0))
  assert_false(tree.set_size(-1, 10.0))
  assert_false(tree.set_size(7, 10.0))
  assert_true(tree.set_size(1, 12.5))
  assert_matches_naive(tree, [10.0, 12.5, 0.0, 0.0, 0.0, 0.0, 25.5])

  // replace_all & clear.
  tree.replace_all([nan, 30.0, -4.0, 15.0])
  assert_matches_naive(tree, [0.0, 30.0, 0.0, 15.0])
  tree.clear()
  assert_matches_naive(tree, [])
  assert_true(tree.splice(0, 0, [5.0, 10.0]))
  assert_matches_naive(tree, [5.0, 10.0])
}

///|
test "FenwickHeights index_at_offset and visible_range boundary cases" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // Mixed zero-height rows (leading, interior, trailing).
  let sizes : Array[Double] = [0.0, 0.0, 10.0, 0.0, 20.0, 0.0]
  let tree = @fenwick.FenwickHeights::from_sizes(sizes)
  assert_eq(tree.total_size(), 30.0)

  assert_eq(tree.index_at_offset(nan), 0)
  assert_eq(tree.index_at_offset(neg_inf), 0)
  assert_eq(tree.index_at_offset(-5.0), 0)
  assert_eq(tree.index_at_offset(-0.0), 0)
  assert_eq(tree.index_at_offset(0.0), 0)
  assert_eq(tree.index_at_offset(0.001), 2)
  assert_eq(tree.index_at_offset(9.999), 2)
  assert_eq(tree.index_at_offset(10.0), 4)
  assert_eq(tree.index_at_offset(29.999), 4)
  assert_eq(tree.index_at_offset(30.0), 5)
  assert_eq(tree.index_at_offset(100.0), 5)
  assert_eq(tree.index_at_offset(pos_inf), 5)

  // visible_range invalid viewport sizes -> (0, 0).
  assert_eq(tree.visible_range(0.0, 0.0), (0, 0))
  assert_eq(tree.visible_range(0.0, -10.0), (0, 0))
  assert_eq(tree.visible_range(0.0, nan), (0, 0))
  assert_eq(tree.visible_range(0.0, pos_inf), (0, 0))
  assert_eq(tree.visible_range(0.0, neg_inf), (0, 0))

  // scroll_offset sanitization (NaN, +/-Inf, negative -> 0.0).
  let vr0 = tree.visible_range(0.0, 10.0)
  assert_eq(vr0, (0, 3))
  assert_eq(tree.visible_range(nan, 10.0), vr0)
  assert_eq(tree.visible_range(pos_inf, 10.0), vr0)
  assert_eq(tree.visible_range(neg_inf, 10.0), vr0)
  assert_eq(tree.visible_range(-50.0, 10.0), vr0)

  // Past-end scroll_offset with various overscan values (including Int32::max_value).
  assert_eq(tree.visible_range(30.0, 10.0, overscan=0), (6, 6))
  assert_eq(tree.visible_range(30.0, 10.0, overscan=2), (4, 6))
  assert_eq(tree.visible_range(30.0, 10.0, overscan=2_147_483_647), (0, 6))
  assert_eq(tree.visible_range(30.0, 10.0, overscan=-2_147_483_648), (6, 6))

  // Overscan overflow protection in normal middle range.
  assert_eq(tree.visible_range(10.0, 5.0, overscan=0), (4, 5))
  assert_eq(tree.visible_range(10.0, 5.0, overscan=-5), (4, 5))
  assert_eq(tree.visible_range(10.0, 5.0, overscan=2_147_483_647), (0, 6))

  // All-zero table.
  let zeros = @fenwick.FenwickHeights::new(4, 0.0)
  assert_eq(zeros.index_at_offset(0.0), 0)
  assert_eq(zeros.index_at_offset(1.0), 3)
  assert_eq(zeros.visible_range(0.0, 10.0), (0, 4))
  assert_eq(zeros.visible_range(5.0, 10.0), (3, 4))
  assert_eq(zeros.visible_range(5.0, 10.0, overscan=2), (1, 4))
}

///|
test "FenwickHeights swap and splice validation and mutation" {
  let nan = 0.0 / 0.0
  let tree = @fenwick.FenwickHeights::from_sizes([10.0, 20.0, 30.0, 40.0])

  // Invalid swaps do nothing.
  assert_false(tree.swap(-1, 0))
  assert_false(tree.swap(0, 4))
  assert_false(tree.swap(4, 1))
  assert_true(tree.swap(2, 2))
  assert_true(tree.swap(0, 3))
  assert_matches_naive(tree, [40.0, 20.0, 30.0, 10.0])

  // Invalid splices return false and preserve exact state.
  assert_false(tree.splice(-1, 0, [5.0]))
  assert_false(tree.splice(0, -1, [5.0]))
  assert_false(tree.splice(5, 0, [5.0]))
  assert_false(tree.splice(2, 3, [5.0]))
  assert_false(tree.splice(2, 2_147_483_647, [5.0]))
  assert_matches_naive(tree, [40.0, 20.0, 30.0, 10.0])

  // Valid splices: no-op, head insert, middle replace with sanitization, tail delete.
  assert_true(tree.splice(2, 0, []))
  assert_true(tree.splice(0, 0, [5.0, nan]))
  assert_matches_naive(tree, [5.0, 0.0, 40.0, 20.0, 30.0, 10.0])
  assert_true(tree.splice(2, 3, [-7.0, 15.0]))
  assert_matches_naive(tree, [5.0, 0.0, 0.0, 15.0, 10.0])
  assert_true(tree.splice(0, 5, []))
  assert_matches_naive(tree, [])
}

///|
test "R-02 validate_reorder_info and apply_reorder cover all 4 ReorderInfo representations" {
  // 1. Negative length rejected across all representations.
  let valid_perm = @delta.ReorderInfo::from_permutation(
    Sort,
    FixedArray::from_array([1, 0]),
  )
  let valid_swap = @delta.ReorderInfo::from_swap(0, 1, 1)
  let valid_repo = @delta.ReorderInfo::from_reposition(0, 1, 1)
  let empty_moves = @delta.ReorderInfo::from_moves(Reorder, [])
  assert_true(@fenwick.validate_reorder_info(valid_perm, -1) is Err(_))
  assert_true(@fenwick.validate_reorder_info(valid_swap, -1) is Err(_))
  assert_true(@fenwick.validate_reorder_info(valid_repo, -1) is Err(_))
  assert_true(@fenwick.validate_reorder_info(empty_moves, -1) is Err(_))

  // 2. PERM: valid full, partial prefix, identity, empty; invalid overlong (incl. moved_count == 0) & empty-list.
  let id_perm3 = @delta.ReorderInfo::from_permutation(
    Sort,
    FixedArray::from_array([0, 1, 2]),
  )
  let empty_perm = @delta.ReorderInfo::from_permutation(
    Sort,
    FixedArray::from_array([]),
  )
  assert_eq(@fenwick.validate_reorder_info(empty_perm, 0), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(id_perm3, 3), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(valid_perm, 4), Ok(()))
  assert_true(@fenwick.validate_reorder_info(id_perm3, 2) is Err(_))
  assert_true(@fenwick.validate_reorder_info(id_perm3, 0) is Err(_))
  assert_true(@fenwick.validate_reorder_info(valid_perm, 0) is Err(_))
  assert_true(@fenwick.validate_reorder_info(valid_perm, 1) is Err(_))

  // 3. SWAP: canonical valid (small & large > 64), degenerate no-op, out-of-bounds, empty-list.
  let block_swap = @delta.ReorderInfo::from_swap(0, 3, 2)
  assert_eq(@fenwick.validate_reorder_info(block_swap, 5), Ok(()))
  assert_true(@fenwick.validate_reorder_info(block_swap, 4) is Err(_))
  assert_true(@fenwick.validate_reorder_info(block_swap, 0) is Err(_))
  let degen_swap_same = @delta.ReorderInfo::from_swap(2, 2, 1)
  let degen_swap_zero = @delta.ReorderInfo::from_swap(0, 2, 0)
  let degen_swap_neg = @delta.ReorderInfo::from_swap(0, 2, -1)
  assert_eq(@fenwick.validate_reorder_info(degen_swap_same, 3), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(degen_swap_zero, 3), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(degen_swap_neg, 0), Ok(()))

  // 4. REPOSITION: canonical valid, degenerate no-op, out-of-bounds, empty-list.
  let block_repo = @delta.ReorderInfo::from_reposition(0, 3, 2)
  assert_eq(@fenwick.validate_reorder_info(block_repo, 5), Ok(()))
  assert_true(@fenwick.validate_reorder_info(block_repo, 4) is Err(_))
  assert_true(@fenwick.validate_reorder_info(block_repo, 0) is Err(_))
  let degen_repo_same = @delta.ReorderInfo::from_reposition(1, 1, 2)
  let degen_repo_zero = @delta.ReorderInfo::from_reposition(0, 2, 0)
  assert_eq(@fenwick.validate_reorder_info(degen_repo_same, 3), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(degen_repo_zero, 0), Ok(()))

  // 5. EXPLICIT moves: valid & all invalid categories (OOB, negative, OOB identity, duplicate identity, dup src/dst, unclosed).
  assert_eq(@fenwick.validate_reorder_info(empty_moves, 0), Ok(()))
  let cycle3 = @delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 2), (2, 0)])
  assert_eq(@fenwick.validate_reorder_info(cycle3, 3), Ok(()))
  let with_id = @delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 0), (2, 2)])
  assert_eq(@fenwick.validate_reorder_info(with_id, 3), Ok(()))
  assert_true(@fenwick.validate_reorder_info(with_id, 2) is Err(_))

  let oob_move = @delta.ReorderInfo::from_moves(Reorder, [(0, 5), (5, 0)])
  let neg_move = @delta.ReorderInfo::from_moves(Reorder, [(-1, 0), (0, -1)])
  let oob_id = @delta.ReorderInfo::from_moves(Reorder, [(99, 99)])
  let oob_id_empty = @delta.ReorderInfo::from_moves(Reorder, [(0, 0)])
  let neg_id = @delta.ReorderInfo::from_moves(Reorder, [(-1, -1)])
  let dup_id = @delta.ReorderInfo::from_moves(Reorder, [(0, 0), (0, 0)])
  let dup_src = @delta.ReorderInfo::from_moves(Reorder, [(0, 1), (0, 2)])
  let dup_dst = @delta.ReorderInfo::from_moves(Reorder, [(0, 2), (1, 2)])
  let unclosed = @delta.ReorderInfo::from_moves(Reorder, [(0, 1), (1, 2)])
  let single_unclosed = @delta.ReorderInfo::from_moves(Reorder, [(0, 1)])

  assert_true(@fenwick.validate_reorder_info(oob_move, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(neg_move, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(oob_id, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(oob_id_empty, 0) is Err(_))
  assert_true(@fenwick.validate_reorder_info(neg_id, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(dup_id, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(dup_src, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(dup_dst, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(unclosed, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(single_unclosed, 5) is Err(_))
  assert_true(@fenwick.validate_reorder_info(cycle3, 0) is Err(_))

  // 6. apply_reorder rejects all invalid inputs without mutating state.
  let tree = @fenwick.FenwickHeights::from_sizes([10.0, 20.0, 30.0, 40.0])
  let invalid_list : Array[@delta.ReorderInfo] = [
    @delta.ReorderInfo::from_permutation(
      Sort,
      FixedArray::from_array([0, 1, 2, 3, 4]),
    ),
    block_swap,
    block_repo,
    oob_move,
    neg_move,
    oob_id,
    neg_id,
    dup_id,
    dup_src,
    dup_dst,
    unclosed,
    single_unclosed,
  ]
  for i = 0; i < invalid_list.length(); i = i + 1 {
    assert_false(tree.apply_reorder(invalid_list[i]))
    assert_matches_naive(tree, [10.0, 20.0, 30.0, 40.0])
  }

  // 7. apply_reorder executes all valid forms accurately.
  assert_true(tree.apply_reorder(degen_swap_same))
  assert_true(tree.apply_reorder(degen_repo_same))
  assert_matches_naive(tree, [10.0, 20.0, 30.0, 40.0])

  // Small canonical swap (fast path: limit <= 64).
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_swap(0, 2, 2)))
  assert_matches_naive(tree, [30.0, 40.0, 10.0, 20.0])

  // Reposition forward & backward (limit=1, dist=1, limit<=dist, limit>dist).
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_reposition(0, 3, 1)))
  assert_matches_naive(tree, [40.0, 10.0, 20.0, 30.0])
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_reposition(2, 0, 2)))
  assert_matches_naive(tree, [20.0, 30.0, 40.0, 10.0])

  // Explicit 3-cycle: old 0->1, 1->2, 2->0.
  assert_true(tree.apply_reorder(cycle3))
  assert_matches_naive(tree, [40.0, 20.0, 30.0, 10.0])

  // Full permutation: perm[new_idx] = old_idx => [3, 1, 0, 2].
  let full_perm = @delta.ReorderInfo::from_permutation(
    Sort,
    FixedArray::from_array([3, 1, 0, 2]),
  )
  assert_true(tree.apply_reorder(full_perm))
  assert_matches_naive(tree, [10.0, 20.0, 40.0, 30.0])

  // Large canonical swap (limit > 64 takes rebuild path).
  let big_init : Array[Double] = Array(capacity=160)
  for i = 0; i < 160; i = i + 1 {
    big_init.push((i + 1).to_double())
  }
  let big_tree = @fenwick.FenwickHeights::from_sizes(big_init)
  let big_swap = @delta.ReorderInfo::from_swap(5, 85, 70)
  assert_true(big_tree.apply_reorder(big_swap))
  big_swap.apply_to_array(big_init)
  assert_matches_naive(big_tree, big_init)
}

///|
test "FenwickHeights deterministic randomized differential test vs naive reference" {
  let rng : Ref[UInt] = { val: 0xC0FF_EE42U }
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  let naive : Array[Double] = [12.0, 0.0, 25.5, 18.25, 0.0, 40.0]
  let tree = @fenwick.FenwickHeights::from_sizes(naive)
  assert_matches_naive(tree, naive)

  for step = 0; step < 300; step = step + 1 {
    let op = bb_rand_int(rng, 7)
    let n = naive.length()
    if op == 0 && n > 0 {
      // set_size (including occasional non-finite / negative / zero).
      let idx = bb_rand_int(rng, n)
      let raw = match bb_rand_int(rng, 10) {
        0 => 0.0
        1 => -5.0
        2 => nan
        3 => pos_inf
        4 => neg_inf
        _ => (bb_rand_int(rng, 400) + 1).to_double() * 0.25
      }
      let expected_val = @fenwick.sanitize_size(raw)
      let changed = tree.set_size(idx, raw)
      assert_eq(changed, expected_val != naive[idx])
      naive[idx] = expected_val
    } else if op == 1 && n > 0 {
      // swap
      let a = bb_rand_int(rng, n)
      let b = bb_rand_int(rng, n)
      assert_true(tree.swap(a, b))
      let tmp = naive[a]
      naive[a] = naive[b]
      naive[b] = tmp
    } else if op == 2 {
      // splice
      let start = if n == 0 { 0 } else { bb_rand_int(rng, n + 1) }
      let max_del = n - start
      let del = if max_del == 0 { 0 } else { bb_rand_int(rng, max_del + 1) }
      let ins_len = if n > 40 { 0 } else { bb_rand_int(rng, 5) }
      let ins : Array[Double] = Array(capacity=ins_len)
      for i = 0; i < ins_len; i = i + 1 {
        let v = match bb_rand_int(rng, 8) {
          0 => 0.0
          1 => nan
          2 => -3.0
          _ => (bb_rand_int(rng, 200) + 1).to_double() * 0.5
        }
        ins.push(v)
      }
      assert_true(tree.splice(start, del, ins))
      let next : Array[Double] = Array(capacity=n - del + ins_len)
      for i = 0; i < start; i = i + 1 {
        next.push(naive[i])
      }
      for i = 0; i < ins_len; i = i + 1 {
        next.push(@fenwick.sanitize_size(ins[i]))
      }
      for i = start + del; i < n; i = i + 1 {
        next.push(naive[i])
      }
      naive.clear()
      for i = 0; i < next.length(); i = i + 1 {
        naive.push(next[i])
      }
    } else if op == 3 && n >= 2 {
      // canonical reposition
      let lim = bb_rand_int(rng, n) + 1
      let max_s = n - lim + 1
      let s = bb_rand_int(rng, max_s)
      let ns = bb_rand_int(rng, max_s)
      let info = @delta.ReorderInfo::from_reposition(s, ns, lim)
      assert_true(tree.apply_reorder(info))
      info.apply_to_array(naive)
    } else if op == 4 && n >= 2 {
      // canonical swap
      let half = n / 2
      let lim = bb_rand_int(rng, half) + 1
      let a = bb_rand_int(rng, n - 2 * lim + 1)
      let b = a + lim + bb_rand_int(rng, n - (a + 2 * lim) + 1)
      let info = @delta.ReorderInfo::from_swap(a, b, lim)
      assert_true(tree.apply_reorder(info))
      info.apply_to_array(naive)
    } else if op == 5 && n >= 2 {
      // Fisher-Yates full permutation
      let perm : FixedArray[Int32] = FixedArray::makei(n, fn(i) { i })
      for i = n - 1; i > 0; i = i - 1 {
        let j = bb_rand_int(rng, i + 1)
        let tmp = perm[i]
        perm[i] = perm[j]
        perm[j] = tmp
      }
      let info = @delta.ReorderInfo::from_permutation(Sort, perm)
      assert_true(tree.apply_reorder(info))
      info.apply_to_array(naive)
    } else if op == 6 && step % 50 == 0 {
      // replace_all or clear
      if step % 100 == 0 {
        tree.clear()
        naive.clear()
      } else {
        let m = bb_rand_int(rng, 12)
        let fresh : Array[Double] = Array(capacity=m)
        for i = 0; i < m; i = i + 1 {
          fresh.push(bb_rand_int(rng, 100).to_double() * 0.5)
        }
        tree.replace_all(fresh)
        naive.clear()
        for i = 0; i < m; i = i + 1 {
          naive.push(fresh[i])
        }
      }
    }

    assert_matches_naive(tree, naive)

    // Differential check on index_at_offset and visible_range.
    let total = naive_offset_of(naive, naive.length())
    let probes : Array[Double] = [
      -10.0,
      0.0,
      0.25,
      total * 0.33,
      total * 0.5,
      total * 0.99,
      total,
      total + 50.0,
      nan,
      pos_inf,
      neg_inf,
    ]
    for p = 0; p < probes.length(); p = p + 1 {
      let y = probes[p]
      assert_eq(tree.index_at_offset(y), naive_index_at_offset(naive, y))
      let ov = bb_rand_int(rng, 6) - 1
      let vp = (bb_rand_int(rng, 120) + 1).to_double()
      assert_eq(
        tree.visible_range(y, vp, overscan=ov),
        naive_visible_range(naive, y, vp, ov),
      )
    }
  }
}

///|
test "FenwickHeights 100k rows 1e7 px blackbox precision and lookup stability" {
  let n : Int32 = 100_000
  let tree = @fenwick.FenwickHeights::new(n, 100.0)
  assert_eq(tree.length(), n)
  assert_eq(tree.total_size(), 10_000_000.0)
  assert_eq(tree.index_at_offset(0.0), 0)
  assert_eq(tree.index_at_offset(9_999_950.0), 99_999)
  assert_eq(tree.index_at_offset(10_000_000.0), 99_999)
  assert_eq(tree.visible_range(5_000_000.0, 500.0, overscan=2), (49_998, 50_007))

  // Apply 1,500 deterministic non-dyadic updates and cross-check with naive reference.
  let naive : Array[Double] = Array::make(n, 100.0)
  let rng : Ref[UInt] = { val: 0xDEAD_BEEFU }
  for k = 0; k < 1_500; k = k + 1 {
    let idx = bb_rand_int(rng, n)
    let h = 20.0 + bb_rand_int(rng, 500).to_double() * 0.3
    ignore(tree.set_size(idx, h))
    naive[idx] = h
  }
  let mut running = 0.0
  for i = 0; i < n; i = i + 1 {
    if i % 1_000 == 0 {
      assert_true(bb_abs(tree.offset_of(i) - running) < 1.0e-6)
      if naive[i] > 0.0 {
        assert_eq(tree.index_at_offset(running + naive[i] * 0.5), i)
      }
    }
    running = running + naive[i]
  }
  assert_true(bb_abs(tree.total_size() - running) < 1.0e-6)
}
