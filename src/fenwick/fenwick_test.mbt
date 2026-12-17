///|
fn bb_abs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn bb_next_u32(state : Ref[UInt32]) -> UInt32 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state.val = x
  x
}

///|
fn bb_rand_int(state : Ref[UInt32], bound : Int32) -> Int32 {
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
  let sy = if scroll_offset.is_nan() || scroll_offset <= 0.0 {
    0.0
  } else {
    scroll_offset
  }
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
    assert_true(
      bb_abs(tree.offset_of(i) - naive_offset_of(expected, i)) < 1.0e-9,
    )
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

  // scroll_offset sanitization: NaN, -Inf, negative, -0.0 -> 0.0; +Inf clamps to end.
  let vr0 = tree.visible_range(0.0, 10.0)
  assert_eq(vr0, (0, 3))
  assert_eq(tree.visible_range(nan, 10.0), vr0)
  assert_eq(tree.visible_range(neg_inf, 10.0), vr0)
  assert_eq(tree.visible_range(-50.0, 10.0), vr0)
  assert_eq(tree.visible_range(-0.0, 10.0), vr0)
  assert_eq(tree.visible_range(pos_inf, 10.0), (6, 6))
  assert_eq(tree.visible_range(pos_inf, 10.0, overscan=2), (4, 6))
  assert_eq(tree.visible_range(pos_inf, 10.0, overscan=2_147_483_647), (0, 6))
  assert_eq(tree.visible_range(pos_inf, 10.0, overscan=-5), (6, 6))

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
  assert_eq(zeros.index_at_offset(pos_inf), 3)
  assert_eq(zeros.visible_range(0.0, 10.0), (0, 4))
  assert_eq(zeros.visible_range(nan, 10.0), (0, 4))
  assert_eq(zeros.visible_range(neg_inf, 10.0), (0, 4))
  assert_eq(zeros.visible_range(-0.0, 10.0), (0, 4))
  assert_eq(zeros.visible_range(5.0, 10.0), (3, 4))
  assert_eq(zeros.visible_range(5.0, 10.0, overscan=2), (1, 4))
  assert_eq(zeros.visible_range(pos_inf, 10.0), (3, 4))
  assert_eq(zeros.visible_range(pos_inf, 10.0, overscan=2), (1, 4))
  assert_eq(zeros.visible_range(pos_inf, 10.0, overscan=2_147_483_647), (0, 4))
  assert_eq(zeros.visible_range(pos_inf, 10.0, overscan=-10), (3, 4))

  // Full domain cross-check against naive_visible_range for both positive-total and all-zero tables.
  let zero_sizes : Array[Double] = [0.0, 0.0, 0.0, 0.0]
  let offsets : Array[Double] = [
    nan, neg_inf, -100.0, -0.0, 0.0, 5.0, 10.0, 30.0, 100.0, pos_inf,
  ]
  let overscans : Array[Int32] = [-2_147_483_648, -1, 0, 1, 2, 2_147_483_647]
  for oi = 0; oi < offsets.length(); oi = oi + 1 {
    let off = offsets[oi]
    for ovi = 0; ovi < overscans.length(); ovi = ovi + 1 {
      let ov = overscans[ovi]
      assert_eq(
        tree.visible_range(off, 10.0, overscan=ov),
        naive_visible_range(sizes, off, 10.0, ov),
      )
      assert_eq(
        zeros.visible_range(off, 10.0, overscan=ov),
        naive_visible_range(zero_sizes, off, 10.0, ov),
      )
    }
  }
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
  let degen_swap_oob = @delta.ReorderInfo::from_swap(99, 99, 1)
  let degen_swap_block_oob = @delta.ReorderInfo::from_swap(2, 2, 2)
  assert_eq(@fenwick.validate_reorder_info(degen_swap_same, 3), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(degen_swap_zero, 3), Ok(()))
  assert_eq(
    @fenwick.validate_reorder_info(@delta.ReorderInfo::from_swap(0, 0, 0), 0),
    Ok(()),
  )
  assert_true(@fenwick.validate_reorder_info(degen_swap_neg, 0) is Err(_))
  assert_true(@fenwick.validate_reorder_info(degen_swap_neg, 3) is Err(_))
  assert_true(@fenwick.validate_reorder_info(degen_swap_oob, 3) is Err(_))
  assert_true(@fenwick.validate_reorder_info(degen_swap_block_oob, 3) is Err(_))
  assert_true(@fenwick.validate_reorder_info(degen_swap_zero, 0) is Err(_))

  // 4. REPOSITION: canonical valid, degenerate no-op, out-of-bounds, empty-list.
  let block_repo = @delta.ReorderInfo::from_reposition(0, 3, 2)
  assert_eq(@fenwick.validate_reorder_info(block_repo, 5), Ok(()))
  assert_true(@fenwick.validate_reorder_info(block_repo, 4) is Err(_))
  assert_true(@fenwick.validate_reorder_info(block_repo, 0) is Err(_))
  let degen_repo_same = @delta.ReorderInfo::from_reposition(1, 1, 2)
  let degen_repo_zero = @delta.ReorderInfo::from_reposition(0, 2, 0)
  let degen_repo_oob = @delta.ReorderInfo::from_reposition(99, 99, 1)
  let degen_repo_neg = @delta.ReorderInfo::from_reposition(0, 1, -2)
  assert_eq(@fenwick.validate_reorder_info(degen_repo_same, 3), Ok(()))
  assert_eq(@fenwick.validate_reorder_info(degen_repo_zero, 3), Ok(()))
  assert_eq(
    @fenwick.validate_reorder_info(
      @delta.ReorderInfo::from_reposition(0, 0, 0),
      0,
    ),
    Ok(()),
  )
  assert_true(@fenwick.validate_reorder_info(degen_repo_zero, 0) is Err(_))
  assert_true(@fenwick.validate_reorder_info(degen_repo_oob, 3) is Err(_))
  assert_true(@fenwick.validate_reorder_info(degen_repo_neg, 3) is Err(_))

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
  let rng : Ref[UInt32] = { val: 0xC0FF_EE42U, }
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
  assert_eq(
    tree.visible_range(5_000_000.0, 500.0, overscan=2),
    (49_998, 50_007),
  )

  // Apply 1,500 deterministic non-dyadic updates and cross-check with naive reference.
  let naive : Array[Double] = Array::make(n, 100.0)
  let rng : Ref[UInt32] = { val: 0xDEAD_BEEFU, }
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

///|
fn naive_max_span(spans : Array[Double]) -> Double {
  let mut best = 0.0
  for i = 0; i < spans.length(); i = i + 1 {
    if spans[i] > best {
      best = spans[i]
    }
  }
  best
}

///|
fn assert_non_neg_finite_no_neg_zero(v : Double) -> Unit raise {
  assert_false(v.is_nan())
  assert_false(v.is_inf())
  assert_true(v >= 0.0)
  if v == 0.0 {
    assert_true(1.0 / v > 0.0)
  }
}

///|
fn assert_span_matches_naive(
  tree : @fenwick.SpanMaxTree,
  expected : Array[Double],
) -> Unit raise {
  let n = expected.length()
  assert_eq(tree.length(), n)
  assert_eq(tree.is_empty(), n == 0)
  assert_eq(tree.span_at(-1), None)
  assert_eq(tree.span_at(n), None)
  for i = 0; i < n; i = i + 1 {
    let got = tree.span_at(i).unwrap()
    assert_non_neg_finite_no_neg_zero(got)
    assert_eq(got, expected[i])
  }
  let m = tree.max_span()
  assert_non_neg_finite_no_neg_zero(m)
  assert_eq(m, naive_max_span(expected))
}

///|
test "SpanMaxTree constructors, sanitization, non-aliasing, and capacity boundaries" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // Negative and zero counts construct empty trees.
  let empty_neg = @fenwick.SpanMaxTree::new(-8, 120.0)
  assert_span_matches_naive(empty_neg, [])
  let empty_zero = @fenwick.SpanMaxTree::new(0, 120.0)
  assert_span_matches_naive(empty_zero, [])
  let empty_from = @fenwick.SpanMaxTree::from_spans([])
  assert_span_matches_naive(empty_from, [])

  // Non-finite / negative / -0.0 default spans clamp to +0.0.
  assert_span_matches_naive(@fenwick.SpanMaxTree::new(4, nan), [
    0.0, 0.0, 0.0, 0.0,
  ])
  assert_span_matches_naive(@fenwick.SpanMaxTree::new(3, pos_inf), [
    0.0, 0.0, 0.0,
  ])
  assert_span_matches_naive(@fenwick.SpanMaxTree::new(2, neg_inf), [0.0, 0.0])
  assert_span_matches_naive(@fenwick.SpanMaxTree::new(2, -12.0), [0.0, 0.0])
  assert_span_matches_naive(@fenwick.SpanMaxTree::new(2, -0.0), [0.0, 0.0])

  // Power-of-two and non-power-of-two sizes (1..9).
  for sz = 1; sz <= 9; sz = sz + 1 {
    let init = @fenwick.SpanMaxTree::new(sz, 42.5)
    let exp = Array::make(sz, 42.5)
    assert_span_matches_naive(init, exp)
    // Lower every element one by one to ensure unused leaf slots stay 0.0.
    for i = 0; i < sz; i = i + 1 {
      let next_v = (sz - i).to_double()
      assert_true(init.set_span(i, next_v))
      exp[i] = next_v
      assert_span_matches_naive(init, exp)
    }
  }

  // from_spans sanitizes and does not alias the caller array.
  let raw : Array[Double] = [100.0, -5.0, nan, pos_inf, neg_inf, -0.0, 250.5]
  let tree = @fenwick.SpanMaxTree::from_spans(raw)
  raw[0] = 9_999.0
  assert_span_matches_naive(tree, [100.0, 0.0, 0.0, 0.0, 0.0, 0.0, 250.5])

  // set_span Bool return semantics: OOB or unchanged sanitized value returns false.
  assert_false(tree.set_span(-1, 50.0))
  assert_false(tree.set_span(7, 50.0))
  assert_false(tree.set_span(1, nan))
  assert_false(tree.set_span(1, pos_inf))
  assert_false(tree.set_span(1, -99.0))
  assert_false(tree.set_span(1, -0.0))
  assert_false(tree.set_span(0, 100.0))
  assert_true(tree.set_span(1, 300.25))
  assert_span_matches_naive(tree, [100.0, 300.25, 0.0, 0.0, 0.0, 0.0, 250.5])

  // replace_all does not alias caller array; clear resets to empty.
  let fresh : Array[Double] = [nan, 180.0, -3.0, 90.0]
  tree.replace_all(fresh)
  fresh[1] = 1.0
  assert_span_matches_naive(tree, [0.0, 180.0, 0.0, 90.0])
  tree.clear()
  assert_span_matches_naive(tree, [])
  assert_false(tree.set_span(0, 10.0))
}

///|
test "SpanMaxTree max fallback on shrink, duplicates, splice, swap, and reorder" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0

  // Unique and duplicate maxima shrinking / zeroing / deleting.
  let tree = @fenwick.SpanMaxTree::from_spans([
    120.0, 500.0, 320.5, 500.0, 80.0, 500.0, 410.0,
  ])
  assert_eq(tree.max_span(), 500.0)

  // Shrink first duplicate -> still 500.0.
  assert_true(tree.set_span(1, 200.0))
  assert_eq(tree.max_span(), 500.0)

  // Zero second duplicate via NaN -> still 500.0.
  assert_true(tree.set_span(3, nan))
  assert_eq(tree.max_span(), 500.0)

  // Shrink final duplicate below 410.0 -> exact fallback to 410.0.
  assert_true(tree.set_span(5, 399.75))
  assert_eq(tree.max_span(), 410.0)

  // Delete index 6 (410.0) via splice -> exact fallback to 399.75.
  assert_true(tree.splice(6, 1, []))
  assert_eq(tree.max_span(), 399.75)

  // Replace index 5 (399.75) with -Inf -> sanitized to 0.0, fallback to 320.5.
  assert_true(tree.set_span(5, -pos_inf))
  assert_eq(tree.max_span(), 320.5)

  // Invalid swap and splice return false and preserve exact state.
  let snapshot : Array[Double] = [120.0, 200.0, 320.5, 0.0, 80.0, 0.0]
  assert_span_matches_naive(tree, snapshot)
  assert_false(tree.swap(-1, 0))
  assert_false(tree.swap(0, 6))
  assert_false(tree.splice(-1, 0, [999.0]))
  assert_false(tree.splice(0, -1, [999.0]))
  assert_false(tree.splice(7, 0, [999.0]))
  assert_false(tree.splice(4, 3, [999.0]))
  assert_false(tree.splice(2, 2_147_483_647, [999.0]))
  assert_span_matches_naive(tree, snapshot)

  // Valid no-op swap & splice, head insert with larger max, then remove head.
  assert_true(tree.swap(2, 2))
  assert_true(tree.splice(2, 0, []))
  assert_true(tree.splice(0, 0, [777.0, nan]))
  assert_span_matches_naive(tree, [
    777.0, 0.0, 120.0, 200.0, 320.5, 0.0, 80.0, 0.0,
  ])
  assert_true(tree.splice(0, 2, []))
  assert_span_matches_naive(tree, snapshot)

  // Invalid ReorderInfo rejected with zero state mutation across all 4 representations.
  let invalid_reorders : Array[@delta.ReorderInfo] = [
    @delta.ReorderInfo::from_permutation(
      Sort,
      FixedArray::from_array([0, 1, 2, 3, 4, 5, 6]),
    ),
    @delta.ReorderInfo::from_swap(0, 5, 2),
    @delta.ReorderInfo::from_reposition(0, 5, 2),
    @delta.ReorderInfo::from_moves(Reorder, [(0, 6), (6, 0)]),
    @delta.ReorderInfo::from_moves(Reorder, [(99, 99)]),
    @delta.ReorderInfo::from_moves(Reorder, [(0, 1)]),
  ]
  for i = 0; i < invalid_reorders.length(); i = i + 1 {
    assert_false(tree.apply_reorder(invalid_reorders[i]))
    assert_span_matches_naive(tree, snapshot)
  }

  // Valid reorders (small SWAP, REPOSITION, EXPLICIT, PERM) keep internal nodes synced
  // so shrinking the moved maximum still falls back accurately.
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_swap(0, 2, 2)))
  assert_span_matches_naive(tree, [320.5, 0.0, 120.0, 200.0, 80.0, 0.0])
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_reposition(0, 4, 2)))
  assert_span_matches_naive(tree, [120.0, 200.0, 80.0, 0.0, 320.5, 0.0])
  assert_true(
    tree.apply_reorder(
      @delta.ReorderInfo::from_moves(Reorder, [(4, 1), (1, 4)]),
    ),
  )
  assert_span_matches_naive(tree, [120.0, 320.5, 80.0, 0.0, 200.0, 0.0])
  assert_true(
    tree.apply_reorder(
      @delta.ReorderInfo::from_permutation(
        Sort,
        FixedArray::from_array([5, 4, 3, 2, 1, 0]),
      ),
    ),
  )
  assert_span_matches_naive(tree, [0.0, 200.0, 0.0, 80.0, 320.5, 120.0])

  // Shrink relocated max (index 4 -> 50.0) and verify fallback to 200.0.
  assert_true(tree.set_span(4, 50.0))
  assert_eq(tree.max_span(), 200.0)

  // Large canonical swap (limit > 64 takes rebuild path) and fallback check.
  let big_init : Array[Double] = Array(capacity=160)
  for i = 0; i < 160; i = i + 1 {
    big_init.push((i + 1).to_double())
  }
  let big_tree = @fenwick.SpanMaxTree::from_spans(big_init)
  let big_swap = @delta.ReorderInfo::from_swap(5, 85, 70)
  assert_true(big_tree.apply_reorder(big_swap))
  big_swap.apply_to_array(big_init)
  assert_span_matches_naive(big_tree, big_init)
  // Item 159 (value 160.0) wasn't moved; shrink it to verify fallback to 159.0.
  assert_true(big_tree.set_span(159, 0.0))
  big_init[159] = 0.0
  assert_span_matches_naive(big_tree, big_init)
  // Shrink relocated item at index 74 (came from index 154, value 155.0).
  assert_true(big_tree.set_span(74, 10.0))
  big_init[74] = 10.0
  assert_span_matches_naive(big_tree, big_init)

  // Splice delete-all to empty, degenerate/empty reorders on empty tree, then re-populate.
  assert_true(tree.splice(0, tree.length(), []))
  assert_span_matches_naive(tree, [])
  assert_true(
    tree.apply_reorder(
      @delta.ReorderInfo::from_permutation(Sort, FixedArray::from_array([])),
    ),
  )
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_moves(Reorder, [])))
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_swap(0, 0, 0)))
  assert_false(tree.apply_reorder(@delta.ReorderInfo::from_swap(0, 1, 1)))
  assert_false(
    tree.apply_reorder(@delta.ReorderInfo::from_moves(Reorder, [(0, 0)])),
  )
  assert_true(tree.splice(0, 0, [45.0, 95.5]))
  assert_span_matches_naive(tree, [45.0, 95.5])
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_swap(1, 1, 1)))
  assert_true(tree.apply_reorder(@delta.ReorderInfo::from_reposition(0, 0, 2)))
  assert_span_matches_naive(tree, [45.0, 95.5])
}

///|
test "SpanMaxTree deterministic randomized differential test vs naive reference" {
  let rng : Ref[UInt32] = { val: 0xFACE_B00CU, }
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  let naive : Array[Double] = [50.0, 0.0, 300.0, 120.25, 300.0, 15.0]
  let tree = @fenwick.SpanMaxTree::from_spans(naive)
  assert_span_matches_naive(tree, naive)

  for step = 0; step < 400; step = step + 1 {
    let op = bb_rand_int(rng, 8)
    let n = naive.length()
    if op == 0 && n > 0 {
      // set_span (including zero, negative, NaN, +/-Inf, spikes)
      let idx = bb_rand_int(rng, n)
      let raw = match bb_rand_int(rng, 11) {
        0 => 0.0
        1 => -10.0
        2 => nan
        3 => pos_inf
        4 => neg_inf
        5 => -0.0
        6 => 10_000.0
        _ => (bb_rand_int(rng, 800) + 1).to_double() * 0.5
      }
      let expected_val = @fenwick.sanitize_size(raw)
      let changed = tree.set_span(idx, raw)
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
      let ins_len = if n > 48 { 0 } else { bb_rand_int(rng, 6) }
      let ins : Array[Double] = Array(capacity=ins_len)
      for i = 0; i < ins_len; i = i + 1 {
        let v = match bb_rand_int(rng, 8) {
          0 => 0.0
          1 => nan
          2 => -4.0
          3 => pos_inf
          _ => (bb_rand_int(rng, 500) + 1).to_double() * 0.25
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
      // full permutation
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
    } else if op == 6 && n >= 3 {
      // explicit 3-cycle moves
      let i0 = bb_rand_int(rng, n)
      let i1 = (i0 + 1) % n
      let i2 = (i0 + 2) % n
      let info = @delta.ReorderInfo::from_moves(Reorder, [
        (i0, i1),
        (i1, i2),
        (i2, i0),
      ])
      assert_true(tree.apply_reorder(info))
      info.apply_to_array(naive)
    } else if op == 7 && step % 40 == 0 {
      if step % 80 == 0 {
        tree.clear()
        naive.clear()
      } else {
        let m = bb_rand_int(rng, 16)
        let fresh : Array[Double] = Array(capacity=m)
        for i = 0; i < m; i = i + 1 {
          let raw = if i % 5 == 0 {
            nan
          } else {
            bb_rand_int(rng, 250).to_double() * 0.5
          }
          fresh.push(raw)
        }
        tree.replace_all(fresh)
        naive.clear()
        for i = 0; i < m; i = i + 1 {
          naive.push(@fenwick.sanitize_size(fresh[i]))
        }
      }
    }

    assert_span_matches_naive(tree, naive)
  }
}

///|
test "SpanMaxTree 100k blackbox max tracking and fallback" {
  let n : Int32 = 100_000
  let tree = @fenwick.SpanMaxTree::new(n, 80.0)
  let naive : Array[Double] = Array::make(n, 80.0)
  assert_eq(tree.length(), n)
  assert_eq(tree.max_span(), 80.0)

  // Inject descending peaks at distant off-screen indices and verify exact fallback chain.
  let peaks : Array[(Int32, Double)] = [
    (7, 9_500.0),
    (32_768, 7_200.5),
    (65_535, 7_200.5),
    (99_999, 4_123.75),
    (50_000, 1_250.0),
  ]
  for i = 0; i < peaks.length(); i = i + 1 {
    let (idx, v) = peaks[i]
    assert_true(tree.set_span(idx, v))
    naive[idx] = v
  }
  assert_eq(tree.max_span(), 9_500.0)

  // Remove peak 9_500.0 -> fallback to duplicate 7_200.5.
  assert_true(tree.set_span(7, 40.0))
  naive[7] = 40.0
  assert_eq(tree.max_span(), 7_200.5)

  // Remove one 7_200.5 -> still 7_200.5.
  assert_true(tree.set_span(32_768, 0.0))
  naive[32_768] = 0.0
  assert_eq(tree.max_span(), 7_200.5)

  // Remove second 7_200.5 -> fallback to 4_123.75.
  assert_true(tree.set_span(65_535, 100.0))
  naive[65_535] = 100.0
  assert_eq(tree.max_span(), 4_123.75)

  // Remove 4_123.75 -> fallback to 1_250.0.
  assert_true(tree.set_span(99_999, 80.0))
  naive[99_999] = 80.0
  assert_eq(tree.max_span(), 1_250.0)

  // Remove 1_250.0 -> fallback to 100.0 (from index 65_535).
  assert_true(tree.set_span(50_000, 10.0))
  naive[50_000] = 10.0
  assert_eq(tree.max_span(), 100.0)

  // 1,500 deterministic random updates across 100,000 items match naive max 100%.
  let rng : Ref[UInt32] = { val: 0x0BAD_F00DU, }
  for k = 0; k < 1_500; k = k + 1 {
    let idx = bb_rand_int(rng, n)
    let v = if k % 4 == 0 {
      0.0
    } else {
      bb_rand_int(rng, 20_000).to_double() * 0.25
    }
    ignore(tree.set_span(idx, v))
    naive[idx] = v
  }
  assert_eq(tree.max_span(), naive_max_span(naive))
}

///|
test "compute_anchor_scroll_adjustment core scenarios, clamping, and non-finite immunity" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // 1. Prepend / growth above anchor preserves exact visual offset:
  //    anchor_new_offset - result == anchor_old_offset - current_scroll_offset.
  let s_grow = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=500.0,
    anchor_old_offset=620.0,
    anchor_new_offset=740.0,
    max_scroll=2_000.0,
  )
  assert_eq(s_grow, 620.0)
  assert_eq(740.0 - s_grow, 620.0 - 500.0)

  // 2. Deletion / shrink above anchor shifts scroll up without visual jump.
  let s_shrink = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=500.0,
    anchor_old_offset=620.0,
    anchor_new_offset=470.0,
    max_scroll=2_000.0,
  )
  assert_eq(s_shrink, 350.0)
  assert_eq(470.0 - s_shrink, 620.0 - 500.0)

  // 3. Changes below anchor (old == new) cause zero scroll drift.
  let s_below = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=500.0,
    anchor_old_offset=620.0,
    anchor_new_offset=620.0,
    max_scroll=2_000.0,
  )
  assert_eq(s_below, 500.0)

  // 4. preserve_at_top behavior when scrolled to top (0.0) vs non-zero.
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=0.0,
      anchor_old_offset=0.0,
      anchor_new_offset=120.0,
      max_scroll=2_000.0,
      preserve_at_top=true,
    ),
    120.0,
  )
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=0.0,
      anchor_old_offset=0.0,
      anchor_new_offset=120.0,
      max_scroll=2_000.0,
      preserve_at_top=false,
    ),
    0.0,
  )
  // Negative current_scroll_offset sanitizes to 0.0 and honors preserve_at_top=false.
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=-30.0,
      anchor_old_offset=0.0,
      anchor_new_offset=120.0,
      max_scroll=2_000.0,
      preserve_at_top=false,
    ),
    0.0,
  )
  // Non-zero scroll ignores preserve_at_top=false and still compensates.
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=10.0,
      anchor_old_offset=20.0,
      anchor_new_offset=140.0,
      max_scroll=2_000.0,
      preserve_at_top=false,
    ),
    130.0,
  )

  // 5. [0.0, max_scroll] clamping & max_scroll <= 0.0 / non-finite -> +0.0.
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=100.0,
      anchor_old_offset=500.0,
      anchor_new_offset=100.0,
      max_scroll=2_000.0,
    ),
    0.0,
  )
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=900.0,
      anchor_old_offset=950.0,
      anchor_new_offset=1_500.0,
      max_scroll=1_000.0,
    ),
    1_000.0,
  )
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=800.0,
      anchor_old_offset=600.0,
      anchor_new_offset=600.0,
      max_scroll=400.0,
    ),
    400.0,
  )
  let zero_max_inputs : Array[Double] = [
    0.0, -0.0, -100.0, nan, pos_inf, neg_inf,
  ]
  for i = 0; i < zero_max_inputs.length(); i = i + 1 {
    let res = @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=250.0,
      anchor_old_offset=100.0,
      anchor_new_offset=300.0,
      max_scroll=zero_max_inputs[i],
    )
    assert_non_neg_finite_no_neg_zero(res)
    assert_eq(res, 0.0)
  }

  // 6. Non-finite anchor offsets apply zero delta and clamp sanitized current scroll.
  let bad_anchors : Array[(Double, Double)] = [
    (nan, 200.0),
    (200.0, nan),
    (pos_inf, 200.0),
    (200.0, pos_inf),
    (neg_inf, 200.0),
    (200.0, neg_inf),
    (pos_inf, pos_inf),
    (nan, nan),
  ]
  for i = 0; i < bad_anchors.length(); i = i + 1 {
    let (old_o, new_o) = bad_anchors[i]
    assert_eq(
      @fenwick.compute_anchor_scroll_adjustment(
        current_scroll_offset=350.0,
        anchor_old_offset=old_o,
        anchor_new_offset=new_o,
        max_scroll=1_000.0,
      ),
      350.0,
    )
    assert_eq(
      @fenwick.compute_anchor_scroll_adjustment(
        current_scroll_offset=1_500.0,
        anchor_old_offset=old_o,
        anchor_new_offset=new_o,
        max_scroll=1_000.0,
      ),
      1_000.0,
    )
    assert_eq(
      @fenwick.compute_anchor_scroll_adjustment(
        current_scroll_offset=nan,
        anchor_old_offset=old_o,
        anchor_new_offset=new_o,
        max_scroll=1_000.0,
      ),
      0.0,
    )
  }

  // 7. Negative finite anchor offsets clamp to 0.0 before differencing; extreme 1e308 addition clamps cleanly.
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=200.0,
      anchor_old_offset=-50.0,
      anchor_new_offset=80.0,
      max_scroll=1_000.0,
    ),
    280.0,
  )
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=1.0e308,
      anchor_old_offset=0.0,
      anchor_new_offset=1.0e308,
      max_scroll=1.0e308,
    ),
    1.0e308,
  )

  // 8. Exhaustive grid of adversarial inputs guarantees finite non-negative result in [0, sanitize_size(max_scroll)].
  let vals : Array[Double] = [
    nan, pos_inf, neg_inf, -100.0, -0.0, 0.0, 50.0, 500.0, 1.0e308,
  ]
  for a = 0; a < vals.length(); a = a + 1 {
    for b = 0; b < vals.length(); b = b + 1 {
      for c = 0; c < vals.length(); c = c + 1 {
        for d = 0; d < vals.length(); d = d + 1 {
          let max_s = @fenwick.sanitize_size(vals[d])
          let r_true = @fenwick.compute_anchor_scroll_adjustment(
            current_scroll_offset=vals[a],
            anchor_old_offset=vals[b],
            anchor_new_offset=vals[c],
            max_scroll=vals[d],
            preserve_at_top=true,
          )
          assert_non_neg_finite_no_neg_zero(r_true)
          assert_true(r_true <= max_s)

          let r_false = @fenwick.compute_anchor_scroll_adjustment(
            current_scroll_offset=vals[a],
            anchor_old_offset=vals[b],
            anchor_new_offset=vals[c],
            max_scroll=vals[d],
            preserve_at_top=false,
          )
          assert_non_neg_finite_no_neg_zero(r_false)
          assert_true(r_false <= max_s)
        }
      }
    }
  }
}

///|
test "FenwickHeights + SpanMaxTree + compute_anchor_scroll_adjustment end-to-end zero-jump" {
  let viewport_h = 200.0
  let heights = @fenwick.FenwickHeights::new(20, 40.0)
  let widths = @fenwick.SpanMaxTree::new(20, 300.0)
  // Wide off-screen row 0 drives horizontal scroll domain.
  assert_true(widths.set_span(0, 1_450.0))

  // Scrolled into middle of list: anchor is first visible item (row 8, offset 320.0).
  let mut scroll = 335.0
  let mut anchor_idx = heights.index_at_offset(scroll)
  assert_eq(anchor_idx, 8)
  let screen_rel_before = heights.offset_of(anchor_idx) - scroll
  assert_eq(screen_rel_before, -15.0)

  // Scenario A: Head insert 3 variable-height rows above anchor.
  let old_off_a = heights.offset_of(anchor_idx)
  assert_true(heights.splice(0, 0, [55.0, 25.0, 70.0]))
  assert_true(widths.splice(0, 0, [280.0, 900.0, 310.0]))
  anchor_idx = anchor_idx + 3
  let new_off_a = heights.offset_of(anchor_idx)
  let max_s_a = heights.total_size() - viewport_h
  scroll = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll,
    anchor_old_offset=old_off_a,
    anchor_new_offset=new_off_a,
    max_scroll=max_s_a,
  )
  assert_eq(scroll, 485.0)
  assert_eq(heights.offset_of(anchor_idx) - scroll, screen_rel_before)
  // Wide row shifted to index 3 (still off-screen), max_span remains 1_450.0.
  assert_eq(widths.max_span(), 1_450.0)

  // Scenario B: Delete 2 rows above anchor (indices 1..3).
  let old_off_b = heights.offset_of(anchor_idx)
  assert_true(heights.splice(1, 2, []))
  assert_true(widths.splice(1, 2, []))
  anchor_idx = anchor_idx - 2
  let new_off_b = heights.offset_of(anchor_idx)
  let max_s_b = heights.total_size() - viewport_h
  scroll = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll,
    anchor_old_offset=old_off_b,
    anchor_new_offset=new_off_b,
    max_scroll=max_s_b,
  )
  assert_eq(scroll, 390.0)
  assert_eq(heights.offset_of(anchor_idx) - scroll, screen_rel_before)
  // Wide row (now at index 1) is still preserved; shrinking it falls back to 300.0.
  assert_eq(widths.max_span(), 1_450.0)
  assert_true(widths.set_span(1, 300.0))
  assert_eq(widths.max_span(), 300.0)

  // Scenario C: Row above anchor grows (+65.0) then shrinks (-30.0) -> zero visual jump.
  let old_off_c1 = heights.offset_of(anchor_idx)
  assert_true(heights.set_size(anchor_idx - 1, 105.0))
  scroll = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll,
    anchor_old_offset=old_off_c1,
    anchor_new_offset=heights.offset_of(anchor_idx),
    max_scroll=heights.total_size() - viewport_h,
  )
  assert_eq(heights.offset_of(anchor_idx) - scroll, screen_rel_before)

  let old_off_c2 = heights.offset_of(anchor_idx)
  assert_true(heights.set_size(anchor_idx - 1, 75.0))
  scroll = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll,
    anchor_old_offset=old_off_c2,
    anchor_new_offset=heights.offset_of(anchor_idx),
    max_scroll=heights.total_size() - viewport_h,
  )
  assert_eq(heights.offset_of(anchor_idx) - scroll, screen_rel_before)

  // Scenario D: Row below anchor grows -> zero scroll drift.
  let scroll_before_d = scroll
  let old_off_d = heights.offset_of(anchor_idx)
  assert_true(heights.set_size(anchor_idx + 2, 240.0))
  scroll = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll,
    anchor_old_offset=old_off_d,
    anchor_new_offset=heights.offset_of(anchor_idx),
    max_scroll=heights.total_size() - viewport_h,
  )
  assert_eq(scroll, scroll_before_d)
  assert_eq(heights.offset_of(anchor_idx) - scroll, screen_rel_before)

  // Scenario E: Deleting many rows below anchor shrinks max_scroll below current scroll -> clamps cleanly.
  let old_off_e = heights.offset_of(anchor_idx)
  assert_true(
    heights.splice(anchor_idx + 1, heights.length() - anchor_idx - 1, []),
  )
  let max_s_e = heights.total_size() - viewport_h
  scroll = @fenwick.compute_anchor_scroll_adjustment(
    current_scroll_offset=scroll,
    anchor_old_offset=old_off_e,
    anchor_new_offset=heights.offset_of(anchor_idx),
    max_scroll=max_s_e,
  )
  assert_eq(scroll, max_s_e)

  // Scenario F: At top (scroll == 0.0), prepend distinguishes preserve_at_top true vs false.
  let top_h = @fenwick.FenwickHeights::new(10, 40.0)
  let old_top = top_h.offset_of(0)
  assert_true(top_h.splice(0, 0, [60.0, 40.0]))
  let new_top = top_h.offset_of(2)
  let max_s_top = top_h.total_size() - viewport_h
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=0.0,
      anchor_old_offset=old_top,
      anchor_new_offset=new_top,
      max_scroll=max_s_top,
      preserve_at_top=true,
    ),
    100.0,
  )
  assert_eq(
    @fenwick.compute_anchor_scroll_adjustment(
      current_scroll_offset=0.0,
      anchor_old_offset=old_top,
      anchor_new_offset=new_top,
      max_scroll=max_s_top,
      preserve_at_top=false,
    ),
    0.0,
  )
}

///|
test "REQ-2: FenwickHeights catastrophic cancellation and +Infinity overflow recovery" {
  // 1. Catastrophic cancellation: 1.0e18 -> 10.0 via set_size.
  let tree = @fenwick.FenwickHeights::from_sizes([
    10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0,
  ])
  assert_true(tree.set_size(0, 1.0e18))
  assert_true(tree.set_size(0, 10.0))
  assert_matches_naive(tree, [10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0])
  assert_eq(tree.total_size(), 80.0)
  assert_eq(tree.index_at_offset(25.0), 2)
  assert_eq(tree.index_at_offset(55.0), 5)

  // 2. Catastrophic cancellation: 1.0e18 -> 0.0 via set_size.
  assert_true(tree.set_size(0, 1.0e18))
  assert_true(tree.set_size(0, 0.0))
  assert_matches_naive(tree, [0.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0, 10.0])
  assert_eq(tree.total_size(), 70.0)
  assert_eq(tree.index_at_offset(15.0), 2)

  // 3. Catastrophic cancellation via swap (both directions).
  let swap_tree = @fenwick.FenwickHeights::from_sizes([
    1.0e18, 10.0, 20.0, 30.0,
  ])
  assert_true(swap_tree.swap(0, 3))
  assert_eq(swap_tree.offset_of(1), 30.0)
  assert_eq(swap_tree.offset_of(2), 40.0)
  assert_eq(swap_tree.offset_of(3), 60.0)
  assert_eq(swap_tree.index_at_offset(35.0), 1)
  assert_eq(swap_tree.index_at_offset(50.0), 2)
  assert_true(swap_tree.swap(0, 3))
  assert_true(swap_tree.set_size(0, 5.0))
  assert_matches_naive(swap_tree, [5.0, 10.0, 20.0, 30.0])

  // 4. Finite huge accumulation overflowing to +Infinity then recovering:
  //    4a. Partial drop (1e308 -> 5e307, ratio 2 < 1e12) must un-poison +Infinity.
  let inf_tree = @fenwick.FenwickHeights::from_sizes([10.0, 20.0, 30.0, 40.0])
  assert_true(inf_tree.set_size(0, 1.0e308))
  assert_true(inf_tree.set_size(1, 1.0e308))
  assert_true(inf_tree.total_size().is_inf())
  assert_true(inf_tree.set_size(0, 5.0e307))
  assert_false(inf_tree.total_size().is_inf())
  assert_false(inf_tree.total_size().is_nan())
  assert_eq(inf_tree.offset_of(2), 1.5e308)
  assert_true(inf_tree.set_size(0, 10.0))
  assert_true(inf_tree.set_size(1, 20.0))
  assert_matches_naive(inf_tree, [10.0, 20.0, 30.0, 40.0])
  assert_eq(inf_tree.index_at_offset(55.0), 2)

  //    4b. +Infinity recovery via swap with 5.0e307 (ratio 2 < 1e12).
  let inf_swap = @fenwick.FenwickHeights::from_sizes([
    1.0e308, 1.0e308, 5.0e307, 10.0,
  ])
  assert_true(inf_swap.offset_of(2).is_inf())
  assert_true(inf_swap.swap(1, 2))
  assert_false(inf_swap.offset_of(2).is_inf())
  assert_eq(inf_swap.offset_of(2), 1.5e308)
  assert_true(inf_swap.set_size(0, 10.0))
  assert_true(inf_swap.set_size(1, 20.0))
  assert_true(inf_swap.set_size(2, 30.0))
  assert_matches_naive(inf_swap, [10.0, 20.0, 30.0, 10.0])

  // 5. Multi-element 1e16 scale drop and stepped 1e18 -> 1e9 -> 10.0 drop recover exact prefix sums.
  let multi_tree = @fenwick.FenwickHeights::from_sizes([
    6.0e15, 6.0e15, 10.0, 20.0,
  ])
  assert_true(multi_tree.set_size(0, 10.0))
  assert_true(multi_tree.set_size(1, 10.0))
  assert_matches_naive(multi_tree, [10.0, 10.0, 10.0, 20.0])

  let stepped = @fenwick.FenwickHeights::from_sizes([10.0, 10.0, 10.0, 10.0])
  assert_true(stepped.set_size(0, 1.0e18))
  assert_true(stepped.set_size(0, 1.0e9))
  assert_eq(stepped.offset_of(2), 1_000_000_010.0)
  assert_eq(stepped.total_size(), 1_000_000_030.0)
  assert_true(stepped.set_size(0, 10.0))
  assert_matches_naive(stepped, [10.0, 10.0, 10.0, 10.0])
}

///|
fn naive_query_max(
  spans : Array[Double],
  start : Int32,
  end : Int32,
) -> Double {
  let n = spans.length()
  if n == 0 {
    return 0.0
  }
  let l = if start < 0 { 0 } else if start > n { n } else { start }
  let r = if end < 0 { 0 } else if end > n { n } else { end }
  let mut best = 0.0
  for i = l; i < r; i = i + 1 {
    if spans[i] > best {
      best = spans[i]
    }
  }
  best
}

///|
test "REQ-1: SpanMaxTree::query_max boundaries, clamping, exhaustive small sizes, and randomized differential" {
  let int_min : Int32 = -2_147_483_648
  let int_max : Int32 = 2_147_483_647

  // 1. Empty tree returns +0.0 for all ranges including Int32 extremes.
  let empty = @fenwick.SpanMaxTree::new(0, 100.0)
  let empty_ranges : Array[(Int32, Int32)] = [
    (0, 0),
    (0, 1),
    (-5, 5),
    (5, -5),
    (int_min, int_max),
    (int_max, int_min),
  ]
  for i = 0; i < empty_ranges.length(); i = i + 1 {
    let (s, e) = empty_ranges[i]
    let got = empty.query_max(s, e)
    assert_non_neg_finite_no_neg_zero(got)
    assert_eq(got, 0.0)
  }

  // 2. Single-element tree.
  let single = @fenwick.SpanMaxTree::from_spans([75.5])
  assert_eq(single.query_max(0, 1), 75.5)
  assert_eq(single.query_max(-10, 10), 75.5)
  assert_eq(single.query_max(int_min, int_max), 75.5)
  assert_eq(single.query_max(0, 0), 0.0)
  assert_eq(single.query_max(1, 1), 0.0)
  assert_eq(single.query_max(1, 0), 0.0)
  assert_eq(single.query_max(-5, 0), 0.0)
  assert_eq(single.query_max(1, 5), 0.0)
  assert_eq(single.query_max(int_max, int_min), 0.0)

  // 3. Exhaustive all (start, end) pairs for n = 1..17 (spans power-of-two & non-power-of-two capacities).
  let rng_small : Ref[UInt32] = { val: 0x1234_5678U, }
  for n = 1; n <= 17; n = n + 1 {
    let spans : Array[Double] = Array(capacity=n)
    for i = 0; i < n; i = i + 1 {
      let v = if i % 4 == 0 {
        0.0
      } else {
        (bb_rand_int(rng_small, 1_000) + 1).to_double() * 0.25
      }
      spans.push(v)
    }
    let tree = @fenwick.SpanMaxTree::from_spans(spans)
    assert_eq(tree.query_max(0, n), tree.max_span())
    assert_eq(tree.query_max(int_min, int_max), tree.max_span())
    assert_eq(tree.query_max(int_max, int_min), 0.0)
    for s = -2; s <= n + 2; s = s + 1 {
      for e = -2; e <= n + 2; e = e + 1 {
        assert_eq(tree.query_max(s, e), naive_query_max(spans, s, e))
      }
    }
  }

  // 4. Randomized differential test interleaving mutations + random range queries.
  let rng : Ref[UInt32] = { val: 0xA1B2_C3D4U, }
  let naive : Array[Double] = [12.0, 0.0, 250.5, 90.0, 250.5, 18.25, 400.0]
  let tree = @fenwick.SpanMaxTree::from_spans(naive)
  for step = 0; step < 250; step = step + 1 {
    let op = bb_rand_int(rng, 5)
    let n = naive.length()
    if op == 0 && n > 0 {
      let idx = bb_rand_int(rng, n)
      let v = if step % 7 == 0 {
        0.0
      } else {
        (bb_rand_int(rng, 2_000) + 1).to_double() * 0.5
      }
      ignore(tree.set_span(idx, v))
      naive[idx] = v
    } else if op == 1 && n > 0 {
      let a = bb_rand_int(rng, n)
      let b = bb_rand_int(rng, n)
      assert_true(tree.swap(a, b))
      let tmp = naive[a]
      naive[a] = naive[b]
      naive[b] = tmp
    } else if op == 2 {
      let start = if n == 0 { 0 } else { bb_rand_int(rng, n + 1) }
      let max_del = n - start
      let del = if max_del == 0 { 0 } else { bb_rand_int(rng, max_del + 1) }
      let ins_len = if n > 40 { 0 } else { bb_rand_int(rng, 6) }
      let ins : Array[Double] = Array(capacity=ins_len)
      for i = 0; i < ins_len; i = i + 1 {
        ins.push(bb_rand_int(rng, 1_000).to_double() * 0.25)
      }
      assert_true(tree.splice(start, del, ins))
      let next : Array[Double] = Array(capacity=n - del + ins_len)
      for i = 0; i < start; i = i + 1 {
        next.push(naive[i])
      }
      for i = 0; i < ins_len; i = i + 1 {
        next.push(ins[i])
      }
      for i = start + del; i < n; i = i + 1 {
        next.push(naive[i])
      }
      naive.clear()
      for i = 0; i < next.length(); i = i + 1 {
        naive.push(next[i])
      }
    } else if op == 3 && n >= 2 {
      let lim = bb_rand_int(rng, n) + 1
      let max_s = n - lim + 1
      let s = bb_rand_int(rng, max_s)
      let ns = bb_rand_int(rng, max_s)
      let info = @delta.ReorderInfo::from_reposition(s, ns, lim)
      assert_true(tree.apply_reorder(info))
      info.apply_to_array(naive)
    } else if op == 4 && step % 50 == 0 {
      let m = bb_rand_int(rng, 12)
      let fresh : Array[Double] = Array(capacity=m)
      for i = 0; i < m; i = i + 1 {
        fresh.push(bb_rand_int(rng, 500).to_double() * 0.5)
      }
      tree.replace_all(fresh)
      naive.clear()
      for i = 0; i < m; i = i + 1 {
        naive.push(fresh[i])
      }
    }

    let cur_n = naive.length()
    assert_eq(tree.query_max(0, cur_n), tree.max_span())
    for q = 0; q < 20; q = q + 1 {
      let s = bb_rand_int(rng, cur_n + 6) - 3
      let e = bb_rand_int(rng, cur_n + 6) - 3
      assert_eq(tree.query_max(s, e), naive_query_max(naive, s, e))
    }
  }

  // 5. 100k tree targeted sub-range queries around known peaks.
  let big_n : Int32 = 100_000
  let big = @fenwick.SpanMaxTree::new(big_n, 80.0)
  assert_true(big.set_span(7, 9_500.0))
  assert_true(big.set_span(32_768, 7_200.5))
  assert_true(big.set_span(65_535, 6_100.25))
  assert_true(big.set_span(99_999, 4_123.75))
  assert_eq(big.query_max(0, 7), 80.0)
  assert_eq(big.query_max(0, 8), 9_500.0)
  assert_eq(big.query_max(8, 32_768), 80.0)
  assert_eq(big.query_max(8, 32_769), 7_200.5)
  assert_eq(big.query_max(32_769, 65_536), 6_100.25)
  assert_eq(big.query_max(65_536, 99_999), 80.0)
  assert_eq(big.query_max(65_536, 100_000), 4_123.75)
  assert_eq(big.query_max(int_min, int_max), 9_500.0)
}
