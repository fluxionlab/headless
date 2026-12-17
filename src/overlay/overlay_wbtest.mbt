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
  let (off1, in1) = compute_arrow_offset(
    0.0, 100.0, 100.0, 0.0, 15.0, 7.5, 20.0,
  )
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
  let (off4, in4) = compute_arrow_offset(
    50.0, 50.0, 0.0, 40.0, 60.0, 50.0, 10.0,
  )
  assert_true(in4)
  assert_true(is_positive_zero(off4))
}

///|
test "wb: sanitize helpers, saturating arithmetic, and ULP span boundaries" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  let subnormal = 5.0e-324
  let ulp_max = 1.9958403095347198e292

  // saturating_add_non_negative
  assert_eq(
    saturating_add_non_negative(MAX_FINITE_DOUBLE, MAX_FINITE_DOUBLE),
    MAX_FINITE_DOUBLE,
  )
  assert_eq(saturating_add_non_negative(1.0e308, 1.0e308), MAX_FINITE_DOUBLE)
  assert_true(is_positive_zero(saturating_add_non_negative(-0.0, -0.0)))
  assert_eq(saturating_add_non_negative(subnormal, subnormal), 1.0e-323)

  // finite_non_neg_diff
  assert_eq(finite_non_neg_diff(1.0e308, -1.0e308), MAX_FINITE_DOUBLE)
  assert_true(is_positive_zero(finite_non_neg_diff(-5.0, -5.0)))
  assert_true(is_positive_zero(finite_non_neg_diff(-10.0, -5.0)))
  assert_eq(finite_non_neg_diff(-100.0, -1920.0), 1820.0)

  // clamp_finite with NaN, Inf, inverted hi < lo, -0.0, subnormals
  assert_true(is_positive_zero(clamp_finite(nan, -0.0, 10.0)))
  assert_eq(clamp_finite(pos_inf, -1920.0, -10.0), -10.0)
  assert_eq(clamp_finite(neg_inf, -1920.0, -10.0), -1920.0)
  assert_eq(clamp_finite(5.0, 20.0, 10.0), 20.0)
  assert_true(is_positive_zero(clamp_finite(-0.0, -10.0, 10.0)))
  assert_eq(clamp_finite(subnormal, 0.0, 1.0), subnormal)

  // clamp_finite_span around 0.5, 1.0, 1.5, 2.0 * ULP(MAX_FINITE_DOUBLE)
  let origins = [
    0.5 * ulp_max,
    1.0 * ulp_max,
    1.5 * ulp_max,
    2.0 * ulp_max,
    1.0e308,
    MAX_FINITE_DOUBLE,
    subnormal,
    -1.0e308,
    -MAX_FINITE_DOUBLE,
  ]
  let spans = [0.0, subnormal, 1.0e16, 1.0e308, MAX_FINITE_DOUBLE]
  for origin in origins {
    for span in spans {
      let clamped = clamp_finite_span(origin, span)
      assert_true(is_finite_clean(clamped))
      assert_true(clamped >= 0.0)
      assert_true(is_finite_clean(normalize_zero(origin + clamped)))
    }
  }
}

///|
test "wb: compute_safe_interval exact fit, single-side excessive, asymmetric overflow, and ULP regimes" {
  // Exact fit: pad_lo + pad_hi == vp_len collapses to vp_min + pad_lo with len 0
  let s_exact = compute_safe_interval(-1920.0, -1720.0, 200.0, 120.0, 80.0)
  assert_eq(s_exact.min, -1800.0)
  assert_eq(s_exact.max, -1800.0)
  assert_true(is_positive_zero(s_exact.len))

  // Single-side excessive left -> ratio 1.0 -> collapses to vp_max
  let s_left = compute_safe_interval(-500.0, -300.0, 200.0, 350.0, 0.0)
  assert_eq(s_left.min, -300.0)
  assert_eq(s_left.max, -300.0)
  assert_true(is_positive_zero(s_left.len))

  // Single-side excessive right -> ratio 0.0 -> collapses to vp_min
  let s_right = compute_safe_interval(-500.0, -300.0, 200.0, 0.0, 350.0)
  assert_eq(s_right.min, -500.0)
  assert_eq(s_right.max, -500.0)
  assert_true(is_positive_zero(s_right.len))

  // Asymmetric overflowing padding sum: 1.5e308 vs 0.5e308 -> ratio 0.75
  let s_ovf = compute_safe_interval(-500.0, -300.0, 200.0, 1.5e308, 0.5e308)
  assert_eq(s_ovf.min, -350.0)
  assert_eq(s_ovf.max, -350.0)
  assert_true(is_positive_zero(s_ovf.len))

  // Zero-length viewport at negative origin
  let s_zero = compute_safe_interval(-1920.0, -1920.0, 0.0, 16.0, 16.0)
  assert_eq(s_zero.min, -1920.0)
  assert_eq(s_zero.max, -1920.0)
  assert_true(is_positive_zero(s_zero.len))

  // Negative large-coordinate ULP regime (-1e16) and subnormal padding
  let s_neg_ulp = compute_safe_interval(-1.0e16, -1.0e16 + 10.0, 10.0, 5.0, 5.0)
  assert_true(is_finite_clean(s_neg_ulp.min))
  assert_true(is_finite_clean(s_neg_ulp.max))
  assert_true(is_finite_clean(s_neg_ulp.len))
  assert_true(s_neg_ulp.min <= s_neg_ulp.max)
  assert_true(s_neg_ulp.min >= -1.0e16)
  assert_true(s_neg_ulp.max <= -1.0e16 + 10.0)

  let s_sub = compute_safe_interval(-1.0, 1.0, 2.0, 5.0e-324, 5.0e-324)
  assert_true(is_finite_clean(s_sub.min))
  assert_true(is_finite_clean(s_sub.max))
  assert_true(is_finite_clean(s_sub.len))
  assert_true(s_sub.min <= s_sub.max)
}

///|
test "wb: solve_cross_axis handles alignments, strict tie-breaking, and extreme cross_offset" {
  let safe : SafeInterval = { min: 0.0, max: 100.0, len: 100.0, }

  // Center never flips even when overflowing
  let (pos_c, flip_c) = solve_cross_axis(
    Center,
    0.0,
    20.0,
    20.0,
    80.0,
    0.0,
    safe,
    true,
  )
  assert_eq(pos_c, -30.0)
  assert_false(flip_c)

  // Start overflow tie: anchor [40, 60], overlay 120 -> pref = 40 (over=60), alt = -60 (over=60) -> keeps pref
  let (pos_tie, flip_tie) = solve_cross_axis(
    Start,
    40.0,
    60.0,
    20.0,
    120.0,
    0.0,
    safe,
    true,
  )
  assert_eq(pos_tie, 40.0)
  assert_false(flip_tie)

  // End flips to Start when End overflows left and Start fits
  let (pos_end, flip_end) = solve_cross_axis(
    End,
    10.0,
    30.0,
    20.0,
    80.0,
    4.0,
    safe,
    true,
  )
  assert_true(flip_end)
  assert_eq(pos_end, 6.0)

  // Policy disallowed keeps End even when overflowing
  let (pos_end_no, flip_end_no) = solve_cross_axis(
    End,
    10.0,
    30.0,
    20.0,
    80.0,
    4.0,
    safe,
    false,
  )
  assert_false(flip_end_no)
  assert_eq(pos_end_no, -46.0)

  // Extreme cross_offset causing ±Infinity in pref/alt does not produce NaN
  let (pos_ext, _) = solve_cross_axis(
    Start,
    -1.0e308,
    -0.5e308,
    0.5e308,
    100.0,
    -1.0e308,
    safe,
    true,
  )
  assert_false(pos_ext.is_nan())
}

///|
test "wb: compute_arrow_offset covers right-side narrow overlap, exact edge points, and extremes" {
  // Overlap [85, 100] on [0, 100] with arrow_padding = 30 > overlap -> clamps to local_lo = 85
  let (off_r, in_r) = compute_arrow_offset(
    0.0, 100.0, 100.0, 85.0, 140.0, 112.5, 30.0,
  )
  assert_true(in_r)
  assert_eq(off_r, 85.0)

  // Exact left-edge point overlap (ov_min == an_min == an_max)
  let (off_le, in_le) = compute_arrow_offset(
    -1920.0, -1800.0, 120.0, -1920.0, -1920.0, -1920.0, 24.0,
  )
  assert_true(in_le)
  assert_true(is_positive_zero(off_le))

  // Exact right-edge point overlap (ov_max == an_min == an_max)
  let (off_re, in_re) = compute_arrow_offset(
    -1920.0, -1800.0, 120.0, -1800.0, -1800.0, -1800.0, 24.0,
  )
  assert_true(in_re)
  assert_eq(off_re, 120.0)

  // Disjoint anchor to the left of overlay
  let (off_dl, in_dl) = compute_arrow_offset(
    0.0, 100.0, 100.0, -80.0, -20.0, -50.0, 14.0,
  )
  assert_false(in_dl)
  assert_eq(off_dl, 14.0)

  // arrow_padding > half collapses inner_lo == inner_hi == half
  let (off_half, in_half) = compute_arrow_offset(
    0.0, 100.0, 100.0, -50.0, -10.0, -30.0, 80.0,
  )
  assert_false(in_half)
  assert_eq(off_half, 50.0)

  // Extreme ±1e308 separation never produces NaN
  let (off_ext, in_ext) = compute_arrow_offset(
    -1.0e308, -0.5e308, 0.5e308, 1.0e308, 1.5e308, 1.25e308, 1.0e308,
  )
  assert_false(in_ext)
  assert_true(is_finite_clean(off_ext))
  assert_true(off_ext >= 0.0)
  assert_true(off_ext <= 0.5e308)
}

///|
test "wb: REQ-4 resolve_main_axis_size and oversized non-dyadic safe_min alignment" {
  // Fits within avail_chosen: both policies preserve req
  assert_eq(resolve_main_axis_size(80.0, 120.0, 600.0, Shift), 80.0)
  assert_eq(resolve_main_axis_size(80.0, 120.0, 600.0, ShrinkToAvailable), 80.0)

  // Exceeds avail_chosen but fits safe_len: Shift preserves req, ShrinkToAvailable clips to avail
  assert_eq(resolve_main_axis_size(150.0, 0.0, 600.0, Shift), 150.0)
  assert_eq(resolve_main_axis_size(150.0, 0.0, 600.0, ShrinkToAvailable), 0.0)
  assert_eq(resolve_main_axis_size(240.0, 60.0, 500.0, Shift), 240.0)
  assert_eq(
    resolve_main_axis_size(240.0, 60.0, 500.0, ShrinkToAvailable),
    60.0,
  )

  // Exceeds safe_len: Shift clips to safe_len, ShrinkToAvailable clips to avail
  assert_eq(resolve_main_axis_size(900.0, 180.0, 500.0, Shift), 500.0)
  assert_eq(
    resolve_main_axis_size(900.0, 180.0, 500.0, ShrinkToAvailable),
    180.0,
  )

  // Zero safe_len collapses both policies to +0.0
  assert_true(is_positive_zero(resolve_main_axis_size(120.0, 0.0, 0.0, Shift)))
  assert_true(
    is_positive_zero(resolve_main_axis_size(120.0, 0.0, 0.0, ShrinkToAvailable)),
  )

  // Oversized overlay on non-dyadic decimal viewport [0.1, 100.3] aligns exactly to safe_min
  let non_dyadic_vp = OverlayRect::new(0.1, 0.1, 100.2, 100.2)
  let r_over = compute_overlay_layout(
    OverlayRect::new(80.0, 80.0, 10.0, 10.0),
    OverlaySize::new(500.0, 500.0),
    non_dyadic_vp,
    placement=OverlayPlacement::BottomStart,
    flip=FlipAxisPolicy::None,
  )
  assert_eq(r_over.x, 0.1)
  assert_eq(r_over.y, 0.1)
  assert_eq(r_over.rect.width(), non_dyadic_vp.width())
  assert_eq(r_over.rect.height(), non_dyadic_vp.height())
  assert_true(r_over.clamped_x)
  assert_true(r_over.clamped_y)
}
