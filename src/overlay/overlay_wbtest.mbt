///|
fn is_positive_zero(v : Double) -> Bool {
  v == 0.0 && 1.0 / v > 0.0
}

///|
fn is_finite_clean(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && (v != 0.0 || 1.0 / v > 0.0)
}

///|
test "wb: sanitize and clamp_finite_span prevent MAX_FINITE_DOUBLE overflow" {
  assert_true(is_positive_zero(normalize_zero(-0.0)))
  assert_true(is_positive_zero(normalize_zero(0.0)))
  assert_eq(normalize_zero(-42.5), -42.5)

  // 1e308 + 1e308 overflows +Inf; clamp_finite_span keeps origin + span finite
  let w1 = clamp_finite_span(1.0e308, 1.0e308)
  assert_true(is_finite_clean(w1))
  assert_true(is_finite_clean(1.0e308 + w1))
  assert_true(w1 > 0.0)

  // Origin at MAX_FINITE_DOUBLE leaves 0.0 finite span
  let w2 = clamp_finite_span(MAX_FINITE_DOUBLE, 1.0e308)
  assert_true(is_positive_zero(w2))
  assert_true(is_finite_clean(MAX_FINITE_DOUBLE + w2))

  // Negative origin + MAX_FINITE_DOUBLE never overflows
  let w3 = clamp_finite_span(-1.0e308, MAX_FINITE_DOUBLE)
  assert_eq(w3, MAX_FINITE_DOUBLE)
  assert_true(is_finite_clean(-1.0e308 + w3))

  // Boundary around 1.5 * ULP(MAX_FINITE_DOUBLE) (2^971 * 1.5)
  let tricky_origin = 1.5 * 1.9958403095347198e292
  let w4 = clamp_finite_span(tricky_origin, MAX_FINITE_DOUBLE)
  assert_true(is_finite_clean(w4))
  assert_true(is_finite_clean(tricky_origin + w4))
}

///|
test "wb: compute_safe_interval handles negative, excessive, overflow, and large-coord ULP" {
  // Negative multi-monitor viewport
  let s1 = compute_safe_interval(-1920.0, 0.0, 1920.0, 12.0, 20.0)
  assert_eq(s1.min, -1908.0)
  assert_eq(s1.max, -20.0)
  assert_eq(s1.len, 1888.0)

  // Excessive finite padding collapses proportionally inside negative viewport
  let s2 = compute_safe_interval(-1920.0, -1820.0, 100.0, 90.0, 30.0)
  assert_eq(s2.min, -1845.0)
  assert_eq(s2.max, -1845.0)
  assert_true(is_positive_zero(s2.len))

  // Overflowing padding sum (1e308 + 1e308) uses half-scaled ratio without NaN/Inf
  let s3 = compute_safe_interval(-500.0, 500.0, 1000.0, 1.0e308, 1.0e308)
  assert_true(is_positive_zero(s3.min))
  assert_true(is_positive_zero(s3.max))
  assert_true(is_positive_zero(s3.len))

  // Large coordinate viewport where vp_min + pad and vp_max - pad may suffer ULP rounding
  let s4 = compute_safe_interval(1.0e16, 1.0e16 + 10.0, 10.0, 5.0, 5.0)
  assert_true(is_finite_clean(s4.min))
  assert_true(is_finite_clean(s4.max))
  assert_true(is_finite_clean(s4.len))
  assert_true(s4.min <= s4.max)
  assert_true(s4.min >= 1.0e16)
  assert_true(s4.max <= 1.0e16 + 10.0)
  assert_true(s4.len >= 0.0)

  // Extreme ±1e308 viewport
  let s5 = compute_safe_interval(-1.0e308, 5.0e307, 1.5e308, 1.0e307, 2.0e307)
  assert_true(is_finite_clean(s5.min))
  assert_true(is_finite_clean(s5.max))
  assert_true(is_finite_clean(s5.len))
  assert_true(s5.min <= s5.max)
}

///|
test "wb: overflow_1d handles finite and infinite positions without NaN" {
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  assert_eq(overflow_1d(10.0, 50.0, 0.0, 100.0), 0.0)
  assert_eq(overflow_1d(-10.0, 50.0, 0.0, 100.0), 10.0)
  assert_eq(overflow_1d(70.0, 50.0, 0.0, 100.0), 20.0)
  assert_eq(overflow_1d(-10.0, 130.0, 0.0, 100.0), 30.0)
  assert_true(overflow_1d(pos_inf, 50.0, -1920.0, 0.0).is_inf())
  assert_true(overflow_1d(neg_inf, 50.0, -1920.0, 0.0).is_inf())
  assert_false(overflow_1d(pos_inf, 50.0, -1920.0, 0.0).is_nan())
  assert_false(overflow_1d(neg_inf, 50.0, -1920.0, 0.0).is_nan())
}

///|
test "wb: compute_arrow_offset enforces exact overlap interval bounds" {
  // Overlap [0, 15] on [0, 100] with arrow_padding = 20 > overlap width
  let (off1, in1) = compute_arrow_offset(0.0, 100.0, 100.0, 0.0, 15.0, 7.5, 20.0)
  assert_true(in1)
  assert_eq(off1, 15.0)

  // Point anchor at negative coordinate -1900 inside overlay [-1920, -1800]
  let (off2, in2) = compute_arrow_offset(
    -1920.0, -1800.0, 120.0, -1900.0, -1900.0, -1900.0, 30.0,
  )
  assert_true(in2)
  assert_eq(off2, 20.0)

  // Disjoint anchor to the right of overlay
  let (off3, in3) = compute_arrow_offset(
    0.0, 100.0, 100.0, 150.0, 200.0, 175.0, 12.0,
  )
  assert_false(in3)
  assert_eq(off3, 88.0)

  // Zero-width overlay
  let (off4, in4) = compute_arrow_offset(50.0, 50.0, 0.0, 40.0, 60.0, 50.0, 10.0)
  assert_true(in4)
  assert_true(is_positive_zero(off4))
}
