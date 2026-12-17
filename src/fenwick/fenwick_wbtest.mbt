///|
fn FenwickHeights::last_op_steps(self : FenwickHeights) -> Int32 {
  self.last_op_steps
}

///|
/// Deterministic xorshift32 PRNG for reproducible whitebox stress tests.
fn wb_next_u32(state : Ref[UInt32]) -> UInt32 {
  let mut x = state.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state.val = x
  x
}

///|
fn wb_rand_int(state : Ref[UInt32], bound : Int32) -> Int32 {
  (wb_next_u32(state) % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn wb_abs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
test "wb: max_power_of_two edge cases" {
  assert_eq(max_power_of_two(1), 1)
  assert_eq(max_power_of_two(2), 2)
  assert_eq(max_power_of_two(3), 2)
  assert_eq(max_power_of_two(4), 4)
  assert_eq(max_power_of_two(5), 4)
  assert_eq(max_power_of_two(65_535), 32_768)
  assert_eq(max_power_of_two(65_536), 65_536)
  assert_eq(max_power_of_two(65_537), 65_536)
  assert_eq(max_power_of_two(100_000), 65_536)
  assert_eq(max_power_of_two(2_147_483_647), 1_073_741_824)
}

///|
test "wb: 100k rows O(log N) step count bounds on real production loops" {
  let n : Int32 = 100_000
  let tree = FenwickHeights::new(n, 32.0)
  let rng : Ref[UInt32] = { val: 0x1357_9BDFU, }

  // 1. Out-of-bounds and unchanged set_size do zero BIT steps.
  assert_false(tree.set_size(-1, 50.0))
  assert_eq(tree.last_op_steps(), 0)
  assert_false(tree.set_size(n, 50.0))
  assert_eq(tree.last_op_steps(), 0)
  assert_false(tree.set_size(42, 32.0))
  assert_eq(tree.last_op_steps(), 0)

  // 2. 1,000 deterministic random single-point updates + critical indices.
  let mut max_set_steps : Int32 = 0
  let critical : Array[Int32] = [
    0, 1, 2, 32_767, 65_535, 65_536, 99_998, 99_999,
  ]
  for i = 0; i < critical.length(); i = i + 1 {
    let idx = critical[i]
    let next_h = 40.0 + i.to_double() * 3.25
    assert_true(tree.set_size(idx, next_h))
    let steps = tree.last_op_steps()
    assert_true(steps >= 1 && steps <= 18)
    if steps > max_set_steps {
      max_set_steps = steps
    }
  }
  for k = 0; k < 1_000; k = k + 1 {
    let idx = wb_rand_int(rng, n)
    let cur = tree.size_at(idx).unwrap()
    let delta = 1.0 + wb_rand_int(rng, 200).to_double() * 0.1
    let next_h = if k % 3 == 0 { 0.0 } else { cur + delta }
    if next_h != cur {
      assert_true(tree.set_size(idx, next_h))
      let steps = tree.last_op_steps()
      assert_true(steps >= 1 && steps <= 18)
      if steps > max_set_steps {
        max_set_steps = steps
      }
    }
  }
  assert_true(max_set_steps >= 1 && max_set_steps <= 18)

  // 3. offset_of and total_size step bounds (<= 18).
  let total = tree.total_size()
  let total_steps = tree.last_op_steps()
  assert_true(total > 0.0)
  assert_true(total_steps >= 1 && total_steps <= 18)

  let offset_probes : Array[Int32] = [
    1, 7, 1_023, 32_767, 65_535, 65_536, 99_999, 100_000,
  ]
  for i = 0; i < offset_probes.length(); i = i + 1 {
    let _ = tree.offset_of(offset_probes[i])
    let steps = tree.last_op_steps()
    assert_true(steps >= 1 && steps <= 18)
  }

  // 4. index_at_offset step bounds (<= 18) across the full coordinate span.
  for k = 0; k < 200; k = k + 1 {
    let frac = (k + 1).to_double() / 201.0
    let y = total * frac
    let idx = tree.index_at_offset(y)
    let steps = tree.last_op_steps()
    assert_true(idx >= 0 && idx < n)
    assert_true(steps >= 1 && steps <= 18)
  }

  // 5. visible_range aggregated step bounds (<= 54 across at most 3 BIT traversals).
  let vr_offsets : Array[Double] = [
    0.0,
    128.0,
    total * 0.25,
    total * 0.5,
    total * 0.99,
    total + 500.0,
  ]
  for i = 0; i < vr_offsets.length(); i = i + 1 {
    let (s, e) = tree.visible_range(vr_offsets[i], 800.0, overscan=5)
    let steps = tree.last_op_steps()
    assert_true(s >= 0 && s <= e && e <= n)
    assert_true(steps >= 1 && steps <= 54)
    // Mid-list queries traverse total_size + index_at_offset + lower_bound_lt (> 18 steps total).
    if i >= 1 && i <= 4 {
      assert_true(steps > 18 && steps <= 54)
    }
  }

  // 5b. Worst-case popcount below 100,000 (n = 65,535 = 2^16 - 1, 16 bits set).
  let dense_bits = FenwickHeights::new(65_535, 24.0)
  let _ = dense_bits.total_size()
  assert_eq(dense_bits.last_op_steps(), 16)
  let _ = dense_bits.offset_of(65_535)
  assert_eq(dense_bits.last_op_steps(), 16)
  let _ = dense_bits.index_at_offset(500_000.0)
  assert_eq(dense_bits.last_op_steps(), 16)
  let _ = dense_bits.visible_range(500_000.0, 600.0, overscan=3)
  assert_eq(dense_bits.last_op_steps(), 48)
  assert_true(dense_bits.last_op_steps() <= 54)

  // 6. swap step bounds (<= 36 for two BIT updates).
  assert_true(tree.set_size(10, 12.5))
  assert_true(tree.set_size(90_000, 88.25))
  assert_true(tree.swap(10, 90_000))
  let swap_steps = tree.last_op_steps()
  assert_true(swap_steps >= 2 && swap_steps <= 36)
}

///|
test "wb: R-01 100k rows 1e7 px precision & BIT invariant after 2000 non-dyadic updates" {
  let n : Int32 = 100_000
  let initial_h = 100.0
  let tree = FenwickHeights::new(n, initial_h)
  let naive : Array[Double] = Array::make(n, initial_h)
  let rng : Ref[UInt32] = { val: 0x2468_ACE1U, }

  // 2,000 deterministic non-dyadic updates (0.1, 0.3, 0.7, 33.7, 179.9, etc.).
  let non_dyadic : Array[Double] = [
    0.0, 0.1, 0.3, 17.7, 33.33, 44.7, 99.9, 100.1, 142.85, 250.3, 512.7,
  ]
  let updated_indices : Array[Int32] = []
  for k = 0; k < 2_000; k = k + 1 {
    let idx = wb_rand_int(rng, n)
    let next_h = non_dyadic[wb_rand_int(rng, non_dyadic.length())]
    let old_h = naive[idx]
    let changed = tree.set_size(idx, next_h)
    assert_eq(changed, next_h != old_h)
    if changed {
      assert_true(tree.last_op_steps() >= 1 && tree.last_op_steps() <= 18)
    }
    naive[idx] = next_h
    if k < 40 {
      updated_indices.push(idx)
    }
  }

  // Build exact naive prefix sums for all 100,000 rows.
  let prefix : Array[Double] = Array::make(n + 1, 0.0)
  for i = 0; i < n; i = i + 1 {
    prefix[i + 1] = prefix[i] + naive[i]
  }
  assert_true(prefix[n] > 9_000_000.0 && prefix[n] < 12_000_000.0)

  // Verify total_size and sampled prefix offsets are within < 1e-6 px.
  let total_err = wb_abs(tree.total_size() - prefix[n])
  assert_true(total_err < 1.0e-6)
  assert_true(tree.last_op_steps() <= 18)

  for i = 0; i <= n; i = i + 250 {
    let err = wb_abs(tree.offset_of(i) - prefix[i])
    assert_true(err < 1.0e-6)
  }
  for i = 0; i < updated_indices.length(); i = i + 1 {
    let idx = updated_indices[i]
    assert_true(wb_abs(tree.offset_of(idx) - prefix[idx]) < 1.0e-6)
    assert_true(wb_abs(tree.offset_of(idx + 1) - prefix[idx + 1]) < 1.0e-6)
  }

  // Verify index_at_offset at midpoints of positive-height rows across the 1e7 span.
  for i = 0; i < n; i = i + 500 {
    if naive[i] > 1.0e-3 {
      let mid = prefix[i] + naive[i] * 0.5
      let found = tree.index_at_offset(mid)
      assert_eq(found, i)
      assert_true(tree.last_op_steps() <= 18)
    }
  }

  // Verify BIT internal buckets match naive interval sums within < 1e-6 px.
  for i = 1; i <= n; i = i + 1 {
    let lo = i - (i & -i)
    let expected_bucket = prefix[i] - prefix[lo]
    assert_true(wb_abs(tree.bit[i] - expected_bucket) < 1.0e-6)
  }

  // Hot-index repeated non-dyadic updates on row 0 (hits bit[65536] every step)
  // over 2,000 iterations at 1e7 px scale.
  for k = 0; k < 2_000; k = k + 1 {
    let next_h = non_dyadic[k % non_dyadic.length()]
    ignore(tree.set_size(0, next_h))
    naive[0] = next_h
  }
  let mut exact_total = 0.0
  for i = 0; i < n; i = i + 1 {
    exact_total = exact_total + naive[i]
  }
  assert_true(wb_abs(tree.total_size() - exact_total) < 1.0e-6)
  assert_true(
    wb_abs(tree.offset_of(65_536) - (prefix[65_536] - prefix[1] + naive[0])) <
    1.0e-6,
  )
}

///|
fn SpanMaxTree::last_op_steps(self : SpanMaxTree) -> Int32 {
  self.last_op_steps
}

///|
test "wb: next_power_of_two edge cases" {
  assert_eq(next_power_of_two(-5), 0)
  assert_eq(next_power_of_two(0), 0)
  assert_eq(next_power_of_two(1), 1)
  assert_eq(next_power_of_two(2), 2)
  assert_eq(next_power_of_two(3), 4)
  assert_eq(next_power_of_two(4), 4)
  assert_eq(next_power_of_two(5), 8)
  assert_eq(next_power_of_two(65_535), 65_536)
  assert_eq(next_power_of_two(65_536), 65_536)
  assert_eq(next_power_of_two(65_537), 131_072)
  assert_eq(next_power_of_two(100_000), 131_072)
  assert_eq(next_power_of_two(131_072), 131_072)
  assert_eq(next_power_of_two(131_073), 262_144)
}

///|
test "wb: SpanMaxTree 100k O(log N) set_span step bounds and internal invariant" {
  let n : Int32 = 100_000
  let tree = SpanMaxTree::new(n, 100.0)
  assert_eq(tree.length(), n)
  assert_eq(tree.leaf_cap, 131_072)
  assert_eq(tree.max_span(), 100.0)

  // 1. Out-of-bounds and unchanged set_span do zero traversal steps.
  assert_false(tree.set_span(-1, 500.0))
  assert_eq(tree.last_op_steps(), 0)
  assert_false(tree.set_span(n, 500.0))
  assert_eq(tree.last_op_steps(), 0)
  assert_false(tree.set_span(42, 100.0))
  assert_eq(tree.last_op_steps(), 0)

  // 2. Single-element tree has leaf_cap == 1 (root is leaf) -> 0 parent steps.
  let single = SpanMaxTree::new(1, 10.0)
  assert_eq(single.leaf_cap, 1)
  assert_true(single.set_span(0, 75.5))
  assert_eq(single.last_op_steps(), 0)
  assert_eq(single.max_span(), 75.5)

  // 3. Raising a leaf above global max propagates all 17 levels to root.
  let mut max_steps_seen : Int32 = 0
  assert_true(tree.set_span(99_999, 5_000.0))
  assert_eq(tree.last_op_steps(), 17)
  assert_eq(tree.max_span(), 5_000.0)
  max_steps_seen = tree.last_op_steps()

  // Shrinking the unique max also propagates all 17 levels back to root.
  assert_true(tree.set_span(99_999, 120.0))
  assert_eq(tree.last_op_steps(), 17)
  assert_eq(tree.max_span(), 120.0)

  // 4. Critical indices and 2,000 deterministic random updates stay strictly <= 17 steps.
  let rng : Ref[UInt32] = { val: 0x51A7_9C3DU, }
  let critical : Array[Int32] = [
    0, 1, 2, 32_767, 65_535, 65_536, 99_998, 99_999,
  ]
  for i = 0; i < critical.length(); i = i + 1 {
    let idx = critical[i]
    let next_v = 200.0 + i.to_double() * 55.25
    assert_true(tree.set_span(idx, next_v))
    let steps = tree.last_op_steps()
    assert_true(steps >= 1 && steps <= 17)
    if steps > max_steps_seen {
      max_steps_seen = steps
    }
  }
  for k = 0; k < 2_000; k = k + 1 {
    let idx = wb_rand_int(rng, n)
    let cur = tree.span_at(idx).unwrap()
    let raw = match k % 5 {
      0 => 0.0
      1 => 10_000.0 + (k % 17).to_double() * 0.3
      2 => 100.0
      3 => -25.0
      _ => 50.0 + wb_rand_int(rng, 4_000).to_double() * 0.25
    }
    let expected = sanitize_size(raw)
    let changed = tree.set_span(idx, raw)
    assert_eq(changed, expected != cur)
    if changed {
      let steps = tree.last_op_steps()
      assert_true(steps >= 1 && steps <= 17)
      if steps > max_steps_seen {
        max_steps_seen = steps
      }
    } else {
      assert_eq(tree.last_op_steps(), 0)
    }
  }
  assert_eq(max_steps_seen, 17)

  // 5. swap step bounds (<= 34 across two set_span calls).
  assert_true(tree.set_span(3, 12_345.0))
  assert_true(tree.set_span(98_765, 67.5))
  assert_true(tree.swap(3, 98_765))
  let swap_steps = tree.last_op_steps()
  assert_true(swap_steps >= 2 && swap_steps <= 34)

  // 6. Verify every internal segment-tree node invariant and unused trailing slots.
  for i = 1; i < tree.leaf_cap; i = i + 1 {
    let left = tree.tree[i << 1]
    let right = tree.tree[(i << 1) | 1]
    let expected_node = if left >= right { left } else { right }
    assert_eq(tree.tree[i], expected_node)
  }
  for i = n; i < tree.leaf_cap; i = i + 1 {
    assert_eq(tree.tree[tree.leaf_cap + i], 0.0)
  }
}

///|
test "wb: REQ-2 precision rebuild preserves O(log N) on normal drops and repairs extreme drops" {
  let n : Int32 = 100_000
  let tree = FenwickHeights::new(n, 40.0)

  // Normal drops to 0.0 (including up to 1e12) must remain O(log N) without rebuild.
  assert_true(tree.set_size(0, 500_000.0))
  assert_true(tree.last_op_steps() >= 1 && tree.last_op_steps() <= 18)
  assert_true(tree.set_size(0, 0.0))
  assert_true(tree.last_op_steps() >= 1 && tree.last_op_steps() <= 18)
  assert_true(tree.set_size(50_000, 0.0))
  assert_true(tree.last_op_steps() >= 1 && tree.last_op_steps() <= 18)
  assert_true(tree.swap(0, 1))
  assert_true(tree.last_op_steps() >= 2 && tree.last_op_steps() <= 36)

  // Extreme catastrophic drop (1.0e18 -> 40.0) triggers rebuild and restores exact BIT.
  assert_true(tree.set_size(0, 1.0e18))
  assert_true(tree.set_size(0, 40.0))
  assert_eq(tree.last_op_steps(), 0)
  assert_true(tree.set_size(1, 40.0))
  assert_true(tree.set_size(50_000, 40.0))
  assert_eq(tree.total_size(), 4_000_000.0)
  assert_eq(tree.offset_of(65_536), 65_536.0 * 40.0)

  // Overflow to +Infinity then partial recovery to 5.0e307 rebuilds cleanly.
  assert_true(tree.set_size(0, 1.0e308))
  assert_true(tree.set_size(1, 1.0e308))
  assert_true(tree.bit[2].is_inf())
  assert_true(tree.set_size(0, 5.0e307))
  assert_eq(tree.last_op_steps(), 0)
  assert_false(tree.bit[2].is_inf())
  assert_eq(tree.offset_of(2), 1.5e308)
  assert_true(tree.set_size(0, 40.0))
  assert_true(tree.set_size(1, 40.0))
  assert_eq(tree.total_size(), 4_000_000.0)
}

///|
test "wb: REQ-1 SpanMaxTree::query_max 100k O(log N) step bounds and empty/clamped zero steps" {
  let int_min : Int32 = -2_147_483_648
  let int_max : Int32 = 2_147_483_647

  // Empty tree always takes 0 steps.
  let empty = SpanMaxTree::new(0, 10.0)
  assert_eq(empty.query_max(0, 10), 0.0)
  assert_eq(empty.last_op_steps(), 0)

  // Single-element tree: valid query takes 1 step, empty/reversed takes 0.
  let single = SpanMaxTree::from_spans([42.0])
  assert_eq(single.query_max(0, 1), 42.0)
  assert_eq(single.last_op_steps(), 1)
  assert_eq(single.query_max(1, 1), 0.0)
  assert_eq(single.last_op_steps(), 0)

  // 100,000 items -> leaf_cap = 131_072 = 2^17 -> ceil(log2(N)) = 17, bound 2*17+2 = 36 (loop <= 18).
  let n : Int32 = 100_000
  let tree = SpanMaxTree::new(n, 50.0)
  assert_true(tree.set_span(12_345, 900.0))
  assert_true(tree.set_span(65_535, 1_500.0))
  assert_true(tree.set_span(99_999, 2_200.0))

  // Empty / reversed / out-of-range queries take 0 steps.
  let zero_step_queries : Array[(Int32, Int32)] = [
    (0, 0),
    (50_000, 50_000),
    (50_000, 10_000),
    (-100, 0),
    (n, n + 100),
    (int_max, int_min),
  ]
  for i = 0; i < zero_step_queries.length(); i = i + 1 {
    let (s, e) = zero_step_queries[i]
    assert_eq(tree.query_max(s, e), 0.0)
    assert_eq(tree.last_op_steps(), 0)
  }

  // Critical and 1,000 deterministic random valid intervals stay within O(log N) bound.
  let mut max_steps : Int32 = 0
  let critical : Array[(Int32, Int32, Double)] = [
    (0, 1, 50.0),
    (99_999, 100_000, 2_200.0),
    (0, 100_000, 2_200.0),
    (1, 99_999, 1_500.0),
    (12_345, 65_535, 900.0),
    (12_346, 65_536, 1_500.0),
    (int_min, int_max, 2_200.0),
  ]
  for i = 0; i < critical.length(); i = i + 1 {
    let (s, e, expected) = critical[i]
    assert_eq(tree.query_max(s, e), expected)
    let steps = tree.last_op_steps()
    assert_true(steps >= 1 && steps <= 36)
    if steps > max_steps {
      max_steps = steps
    }
  }
  let rng : Ref[UInt32] = { val: 0x7777_8888U, }
  for k = 0; k < 1_000; k = k + 1 {
    let a = wb_rand_int(rng, n)
    let b = wb_rand_int(rng, n)
    let lo = if a < b { a } else { b }
    let hi = (if a < b { b } else { a }) + 1
    let got = tree.query_max(lo, hi)
    assert_true(got >= 50.0)
    let steps = tree.last_op_steps()
    assert_true(steps >= 1 && steps <= 36)
    if steps > max_steps {
      max_steps = steps
    }
  }
  assert_true(max_steps >= 1 && max_steps <= 18)
}
