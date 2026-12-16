///|
fn is_pos_zero(v : Double) -> Bool {
  v == 0.0 && 1.0 / v > 0.0
}

///|
fn is_clean_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && (v != 0.0 || 1.0 / v > 0.0)
}

///|
fn assert_result_clean(res : @overlay.OverlayLayoutResult) -> Unit raise {
  assert_eq(res, res)
  assert_true(is_clean_finite(res.x))
  assert_true(is_clean_finite(res.y))
  assert_true(is_clean_finite(res.rect.x()))
  assert_true(is_clean_finite(res.rect.y()))
  assert_true(is_clean_finite(res.rect.width()))
  assert_true(is_clean_finite(res.rect.height()))
  assert_true(is_clean_finite(res.rect.max_x()))
  assert_true(is_clean_finite(res.rect.max_y()))
  assert_true(is_clean_finite(res.max_size.width()))
  assert_true(is_clean_finite(res.max_size.height()))
  assert_true(is_clean_finite(res.arrow_offset))
  assert_eq(res.x, res.rect.x())
  assert_eq(res.y, res.rect.y())
  assert_true(res.rect.width() >= 0.0)
  assert_true(res.rect.height() >= 0.0)
  assert_true(res.max_size.width() >= 0.0)
  assert_true(res.max_size.height() >= 0.0)
  assert_true(res.rect.width() <= res.max_size.width())
  assert_true(res.rect.height() <= res.max_size.height())
}

///|
fn assert_arrow_invariant(
  anchor : @overlay.OverlayRect,
  res : @overlay.OverlayLayoutResult,
) -> Unit raise {
  let (ov_min, ov_max, out_cross, an_min, an_max) = if res.resolved_placement.is_vertical_main() {
    (
      res.rect.min_x(),
      res.rect.max_x(),
      res.rect.width(),
      anchor.min_x(),
      anchor.max_x(),
    )
  } else {
    (
      res.rect.min_y(),
      res.rect.max_y(),
      res.rect.height(),
      anchor.min_y(),
      anchor.max_y(),
    )
  }
  assert_true(is_clean_finite(res.arrow_offset))
  assert_true(res.arrow_offset >= 0.0)
  assert_true(res.arrow_offset <= out_cross)

  let ovl_min = if ov_min > an_min { ov_min } else { an_min }
  let ovl_max = if ov_max < an_max { ov_max } else { an_max }
  if ovl_min <= ovl_max {
    assert_true(res.arrow_in_overlap)
    let raw_lo = ovl_min - ov_min
    let local_lo = if raw_lo <= 0.0 {
      0.0
    } else if raw_lo >= out_cross {
      out_cross
    } else {
      raw_lo
    }
    let raw_hi = ovl_max - ov_min
    let local_hi = if raw_hi <= local_lo {
      local_lo
    } else if raw_hi >= out_cross {
      out_cross
    } else {
      raw_hi
    }
    assert_true(res.arrow_offset >= local_lo)
    assert_true(res.arrow_offset <= local_hi)
  } else {
    assert_false(res.arrow_in_overlap)
  }
}

///|
test "REQ-01: sanitize functions and value types reject NaN, Inf, negatives, and -0.0" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // sanitize_finite
  assert_true(is_pos_zero(@overlay.sanitize_finite(nan)))
  assert_true(is_pos_zero(@overlay.sanitize_finite(pos_inf)))
  assert_true(is_pos_zero(@overlay.sanitize_finite(neg_inf)))
  assert_true(is_pos_zero(@overlay.sanitize_finite(-0.0)))
  assert_eq(@overlay.sanitize_finite(nan, fallback=-12.5), -12.5)
  assert_true(is_pos_zero(@overlay.sanitize_finite(nan, fallback=pos_inf)))
  assert_true(is_pos_zero(@overlay.sanitize_finite(nan, fallback=-0.0)))
  assert_eq(@overlay.sanitize_finite(-1920.0), -1920.0)

  // sanitize_non_negative
  assert_true(is_pos_zero(@overlay.sanitize_non_negative(nan)))
  assert_true(is_pos_zero(@overlay.sanitize_non_negative(pos_inf)))
  assert_true(is_pos_zero(@overlay.sanitize_non_negative(neg_inf)))
  assert_true(is_pos_zero(@overlay.sanitize_non_negative(-5.0)))
  assert_true(is_pos_zero(@overlay.sanitize_non_negative(-0.0)))
  assert_eq(@overlay.sanitize_non_negative(24.5), 24.5)

  // OverlaySize
  let s_bad = @overlay.OverlaySize::new(nan, -10.0)
  assert_eq(s_bad, @overlay.OverlaySize::zero())
  assert_eq(s_bad, s_bad)
  assert_true(s_bad.is_empty())
  assert_true(is_pos_zero(s_bad.width()))
  assert_true(is_pos_zero(s_bad.height()))

  let s_inf = @overlay.OverlaySize::new(pos_inf, -0.0)
  assert_eq(s_inf, @overlay.OverlaySize::zero())
  let s_ok = @overlay.OverlaySize::new(120.0, 80.0)
  assert_false(s_ok.is_empty())
  assert_eq(s_ok.width(), 120.0)
  assert_eq(s_ok.height(), 80.0)

  // OverlayEdges
  let e_bad = @overlay.OverlayEdges::new(
    top=nan,
    right=pos_inf,
    bottom=-3.0,
    left=-0.0,
  )
  assert_eq(e_bad, @overlay.OverlayEdges::zero())
  assert_eq(e_bad, e_bad)
  assert_true(is_pos_zero(e_bad.horizontal()))
  assert_true(is_pos_zero(e_bad.vertical()))

  let e_all = @overlay.OverlayEdges::all(8.0)
  assert_eq(e_all.horizontal(), 16.0)
  assert_eq(e_all.vertical(), 16.0)

  let e_sym = @overlay.OverlayEdges::symmetric(horizontal=12.0, vertical=6.0)
  assert_eq(e_sym.left(), 12.0)
  assert_eq(e_sym.right(), 12.0)
  assert_eq(e_sym.top(), 6.0)
  assert_eq(e_sym.bottom(), 6.0)

  let e_huge = @overlay.OverlayEdges::new(
    top=1.0e308,
    right=1.0e308,
    bottom=1.0e308,
    left=1.0e308,
  )
  assert_true(is_clean_finite(e_huge.horizontal()))
  assert_true(is_clean_finite(e_huge.vertical()))

  // OverlayRect
  let r_bad = @overlay.OverlayRect::new(nan, neg_inf, pos_inf, -20.0)
  assert_eq(r_bad, @overlay.OverlayRect::zero())
  assert_eq(r_bad, r_bad)
  assert_true(r_bad.is_empty())

  let r_overflow = @overlay.OverlayRect::new(1.0e308, 1.0e308, 1.0e308, 1.0e308)
  assert_eq(r_overflow, r_overflow)
  assert_true(is_clean_finite(r_overflow.max_x()))
  assert_true(is_clean_finite(r_overflow.max_y()))
  assert_true(is_clean_finite(r_overflow.center_x()))
  assert_true(is_clean_finite(r_overflow.center_y()))

  let r_pt = @overlay.OverlayRect::from_point(-1920.0, -1080.0)
  assert_true(r_pt.is_empty())
  assert_eq(r_pt.min_x(), -1920.0)
  assert_eq(r_pt.max_x(), -1920.0)
  assert_eq(r_pt.center_x(), -1920.0)
  assert_eq(r_pt.center_y(), -1080.0)

  let r_os = @overlay.OverlayRect::from_origin_size(-100.0, -50.0, s_ok)
  assert_eq(r_os.size(), s_ok)
  assert_eq(r_os.max_x(), 20.0)
  assert_eq(r_os.max_y(), 30.0)
  assert_eq(r_os.center_x(), -40.0)
  assert_eq(r_os.center_y(), -10.0)
}

///|
test "REQ-01: OverlayPlacement 12 variants and FlipAxisPolicy 4 variants" {
  let all = @overlay.OverlayPlacement::all()
  assert_eq(all.length(), 12)
  let mut vertical_count = 0
  let mut horizontal_count = 0
  for p in all {
    assert_eq(p, p)
    assert_eq(p.flip_main().flip_main(), p)
    assert_eq(p.flip_cross().flip_cross(), p)
    assert_true(p.is_vertical_main() != p.is_horizontal_main())
    if p.is_vertical_main() {
      vertical_count += 1
    } else {
      horizontal_count += 1
    }
  }
  assert_eq(vertical_count, 6)
  assert_eq(horizontal_count, 6)

  assert_false(@overlay.FlipAxisPolicy::None.allows_main())
  assert_false(@overlay.FlipAxisPolicy::None.allows_cross())
  assert_true(@overlay.FlipAxisPolicy::MainOnly.allows_main())
  assert_false(@overlay.FlipAxisPolicy::MainOnly.allows_cross())
  assert_false(@overlay.FlipAxisPolicy::CrossOnly.allows_main())
  assert_true(@overlay.FlipAxisPolicy::CrossOnly.allows_cross())
  assert_true(@overlay.FlipAxisPolicy::Both.allows_main())
  assert_true(@overlay.FlipAxisPolicy::Both.allows_cross())
}

///|
test "REQ-02: all 12 placements in open viewport with offsets and arrow centering" {
  let viewport = @overlay.OverlayRect::new(0.0, 0.0, 1000.0, 800.0)
  let anchor = @overlay.OverlayRect::new(400.0, 350.0, 100.0, 40.0)
  let overlay = @overlay.OverlaySize::new(200.0, 100.0)

  // BottomStart
  let bs = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_offset=8.0,
  )
  assert_result_clean(bs)
  assert_eq(bs.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_eq(bs.rect, @overlay.OverlayRect::new(400.0, 398.0, 200.0, 100.0))
  assert_false(bs.flipped_main)
  assert_false(bs.flipped_cross)
  assert_false(bs.clamped_x)
  assert_false(bs.clamped_y)
  assert_eq(bs.arrow_offset, 50.0)
  assert_arrow_invariant(anchor, bs)

  // BottomCenter
  let bc = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomCenter,
    main_offset=8.0,
  )
  assert_eq(bc.rect, @overlay.OverlayRect::new(350.0, 398.0, 200.0, 100.0))
  assert_eq(bc.arrow_offset, 100.0)

  // BottomEnd
  let be = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomEnd,
    main_offset=8.0,
  )
  assert_eq(be.rect, @overlay.OverlayRect::new(300.0, 398.0, 200.0, 100.0))
  assert_eq(be.arrow_offset, 150.0)

  // TopStart / TopCenter / TopEnd
  let ts = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::TopStart,
    main_offset=8.0,
  )
  assert_eq(ts.rect, @overlay.OverlayRect::new(400.0, 242.0, 200.0, 100.0))
  assert_eq(ts.arrow_offset, 50.0)

  let tc = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::TopCenter,
    main_offset=8.0,
  )
  assert_eq(tc.rect, @overlay.OverlayRect::new(350.0, 242.0, 200.0, 100.0))
  assert_eq(tc.arrow_offset, 100.0)

  let te = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::TopEnd,
    main_offset=8.0,
  )
  assert_eq(te.rect, @overlay.OverlayRect::new(300.0, 242.0, 200.0, 100.0))
  assert_eq(te.arrow_offset, 150.0)

  // LeftStart / LeftCenter / LeftEnd
  let ls = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::LeftStart,
    main_offset=6.0,
  )
  assert_eq(ls.rect, @overlay.OverlayRect::new(194.0, 350.0, 200.0, 100.0))
  assert_eq(ls.arrow_offset, 20.0)
  assert_arrow_invariant(anchor, ls)

  let lc = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::LeftCenter,
    main_offset=6.0,
  )
  assert_eq(lc.rect, @overlay.OverlayRect::new(194.0, 320.0, 200.0, 100.0))
  assert_eq(lc.arrow_offset, 50.0)

  let le = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::LeftEnd,
    main_offset=6.0,
  )
  assert_eq(le.rect, @overlay.OverlayRect::new(194.0, 290.0, 200.0, 100.0))
  assert_eq(le.arrow_offset, 80.0)

  // RightStart / RightCenter / RightEnd
  let rs = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::RightStart,
    main_offset=6.0,
  )
  assert_eq(rs.rect, @overlay.OverlayRect::new(506.0, 350.0, 200.0, 100.0))
  assert_eq(rs.arrow_offset, 20.0)

  let rc = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::RightCenter,
    main_offset=6.0,
  )
  assert_eq(rc.rect, @overlay.OverlayRect::new(506.0, 320.0, 200.0, 100.0))
  assert_eq(rc.arrow_offset, 50.0)

  let re = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::RightEnd,
    main_offset=6.0,
  )
  assert_eq(re.rect, @overlay.OverlayRect::new(506.0, 290.0, 200.0, 100.0))
  assert_eq(re.arrow_offset, 80.0)
}

///|
test "REQ-02: main-axis flip, FlipAxisPolicy matrix, best-side max-space selection, and tie-breaking" {
  let viewport = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  // Near bottom-right corner: bottom avail = 60, top avail = 500; right start overflows right edge
  let corner_anchor = @overlay.OverlayRect::new(700.0, 500.0, 80.0, 40.0)
  let overlay = @overlay.OverlaySize::new(200.0, 150.0)

  let res_both = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::Both,
  )
  assert_eq(res_both.resolved_placement, @overlay.OverlayPlacement::TopEnd)
  assert_true(res_both.flipped_main)
  assert_true(res_both.flipped_cross)
  assert_eq(res_both.rect, @overlay.OverlayRect::new(580.0, 350.0, 200.0, 150.0))
  assert_eq(res_both.max_size, @overlay.OverlaySize::new(800.0, 500.0))

  let res_main = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::MainOnly,
  )
  assert_eq(res_main.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(res_main.flipped_main)
  assert_false(res_main.flipped_cross)
  assert_true(res_main.clamped_x)
  assert_eq(res_main.rect, @overlay.OverlayRect::new(600.0, 350.0, 200.0, 150.0))

  let res_cross = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::CrossOnly,
  )
  assert_eq(res_cross.resolved_placement, @overlay.OverlayPlacement::BottomEnd)
  assert_false(res_cross.flipped_main)
  assert_true(res_cross.flipped_cross)
  assert_true(res_cross.clamped_y)
  assert_eq(res_cross.max_size, @overlay.OverlaySize::new(800.0, 60.0))
  assert_eq(res_cross.rect, @overlay.OverlayRect::new(580.0, 540.0, 200.0, 60.0))

  let res_none = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::None,
  )
  assert_eq(res_none.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_false(res_none.flipped_main)
  assert_false(res_none.flipped_cross)
  assert_true(res_none.clamped_x)
  assert_true(res_none.clamped_y)
  assert_eq(res_none.max_size, @overlay.OverlaySize::new(800.0, 60.0))
  assert_eq(res_none.rect, @overlay.OverlayRect::new(600.0, 540.0, 200.0, 60.0))

  // Both sides insufficient: bottom = 160, top = 400, requested height = 500 -> picks Top (400)
  let mid_low = @overlay.OverlayRect::new(100.0, 400.0, 80.0, 40.0)
  let tall = @overlay.OverlaySize::new(200.0, 500.0)
  let best = @overlay.compute_overlay_layout(
    mid_low,
    tall,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
  )
  assert_eq(best.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(best.flipped_main)
  assert_eq(best.max_size, @overlay.OverlaySize::new(800.0, 400.0))
  assert_eq(best.rect, @overlay.OverlayRect::new(100.0, 0.0, 200.0, 400.0))
  assert_true(best.clamped_y)

  // Exact tie when both sides insufficient: top = 280, bottom = 280, req = 500 -> keeps preferred Bottom
  let centered = @overlay.OverlayRect::new(100.0, 280.0, 80.0, 40.0)
  let tie = @overlay.compute_overlay_layout(
    centered,
    tall,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
  )
  assert_eq(tie.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_false(tie.flipped_main)
  assert_eq(tie.max_size, @overlay.OverlaySize::new(800.0, 280.0))
  assert_eq(tie.rect, @overlay.OverlayRect::new(100.0, 320.0, 200.0, 280.0))

  // Horizontal both-sides overflow: left = 220, right = 500, req_w = 600 -> flips Left -> Right
  let h_anchor = @overlay.OverlayRect::new(220.0, 200.0, 80.0, 40.0)
  let wide = @overlay.OverlaySize::new(600.0, 120.0)
  let h_best = @overlay.compute_overlay_layout(
    h_anchor,
    wide,
    viewport,
    placement=@overlay.OverlayPlacement::LeftStart,
  )
  assert_eq(h_best.resolved_placement, @overlay.OverlayPlacement::RightStart)
  assert_true(h_best.flipped_main)
  assert_eq(h_best.max_size, @overlay.OverlaySize::new(500.0, 600.0))
  assert_eq(h_best.rect, @overlay.OverlayRect::new(300.0, 200.0, 500.0, 120.0))
}

///|
test "REQ-03 / R-01: negative multi-monitor viewport, cross-zero viewport, asymmetric & excessive padding, and extreme floats" {
  // Left-of-primary negative monitor: [-1920, 0] x [-1080, 0]
  let neg_vp = @overlay.OverlayRect::new(-1920.0, -1080.0, 1920.0, 1080.0)
  let asym_pad = @overlay.OverlayEdges::new(
    top=44.0,
    right=16.0,
    bottom=34.0,
    left=12.0,
  )
  // Safe region: X in [-1908, -16], Y in [-1036, -34]
  let anchor_neg = @overlay.OverlayRect::new(-1900.0, -80.0, 60.0, 30.0)
  let overlay = @overlay.OverlaySize::new(240.0, 160.0)
  let res_neg = @overlay.compute_overlay_layout(
    anchor_neg,
    overlay,
    neg_vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    main_offset=8.0,
    viewport_padding=asym_pad,
  )
  assert_result_clean(res_neg)
  // Bottom avail = -34 - (-50 + 8) = 8 < 160; Top avail = (-80 - 8) - (-1036) = 948 -> flips to Top
  // Cross End pref = -1840 - 240 = -2080 (overflows -1908); Start alt = -1900 (fits) -> flips to TopStart
  assert_eq(res_neg.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(res_neg.flipped_main)
  assert_true(res_neg.flipped_cross)
  assert_eq(res_neg.x, -1900.0)
  assert_eq(res_neg.y, -248.0)
  assert_true(res_neg.rect.min_x() >= -1908.0)
  assert_true(res_neg.rect.max_x() <= -16.0)
  assert_true(res_neg.rect.min_y() >= -1036.0)
  assert_true(res_neg.rect.max_y() <= -34.0)
  assert_arrow_invariant(anchor_neg, res_neg)

  // Cross-zero viewport: [-960, 960] x [-540, 540]
  let cross_vp = @overlay.OverlayRect::new(-960.0, -540.0, 1920.0, 1080.0)
  let anchor_near_zero = @overlay.OverlayRect::new(-950.0, -530.0, 40.0, 20.0)
  let res_cross = @overlay.compute_overlay_layout(
    anchor_near_zero,
    @overlay.OverlaySize::new(200.0, 100.0),
    cross_vp,
    placement=@overlay.OverlayPlacement::TopEnd,
    viewport_padding=@overlay.OverlayEdges::all(10.0),
  )
  assert_result_clean(res_cross)
  assert_eq(res_cross.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_eq(res_cross.x, -950.0)
  assert_eq(res_cross.y, -510.0)
  assert_true(res_cross.x < 0.0)
  assert_true(res_cross.y < 0.0)

  // Excessive padding (left+right > vp.width, top+bottom > vp.height) collapses safely inside negative viewport
  let tiny_neg_vp = @overlay.OverlayRect::new(-500.0, -400.0, 100.0, 80.0)
  let huge_pad = @overlay.OverlayEdges::new(
    top=100.0,
    right=30.0,
    bottom=60.0,
    left=90.0,
  )
  let res_excess = @overlay.compute_overlay_layout(
    @overlay.OverlayRect::new(-450.0, -360.0, 20.0, 20.0),
    @overlay.OverlaySize::new(150.0, 120.0),
    tiny_neg_vp,
    viewport_padding=huge_pad,
  )
  assert_result_clean(res_excess)
  assert_eq(res_excess.x, -425.0)
  assert_eq(res_excess.y, -350.0)
  assert_eq(res_excess.rect.width(), 0.0)
  assert_eq(res_excess.rect.height(), 0.0)
  assert_eq(res_excess.max_size, @overlay.OverlaySize::zero())
  assert_true(res_excess.clamped_x)
  assert_true(res_excess.clamped_y)

  // Extreme ±1e308, subnormals, NaN/Inf offsets and padding -> zero NaN, zero Inf, zero -0.0
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  let subnormal = 5.0e-324
  let ext_vp = @overlay.OverlayRect::new(-1.0e308, -1.0e308, 1.5e308, 1.5e308)
  let ext_anchor = @overlay.OverlayRect::new(
    1.0e308, -1.0e308, 1.0e308, 1.0e308,
  )
  let res_ext = @overlay.compute_overlay_layout(
    ext_anchor,
    @overlay.OverlaySize::new(1.0e308, 1.0e308),
    ext_vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_offset=1.0e308,
    cross_offset=-1.0e308,
    viewport_padding=@overlay.OverlayEdges::new(
      top=1.0e308,
      right=1.0e308,
      bottom=1.0e308,
      left=1.0e308,
    ),
    arrow_padding=1.0e308,
  )
  assert_result_clean(res_ext)
  assert_arrow_invariant(ext_anchor, res_ext)

  let res_sub = @overlay.compute_overlay_layout(
    @overlay.OverlayRect::new(-subnormal, subnormal, subnormal, subnormal),
    @overlay.OverlaySize::new(subnormal, subnormal),
    @overlay.OverlayRect::new(-1.0, -1.0, 2.0, 2.0),
    main_offset=nan,
    cross_offset=pos_inf,
    arrow_padding=neg_inf,
  )
  assert_result_clean(res_sub)
}

///|
test "REQ-04 / R-02: arrow_offset overlap interval, arrow_padding > overlap, point anchor, wide anchor, and no-overlap" {
  let viewport = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)

  // 1. arrow_padding > overlap_width: arrow stays strictly inside local overlap [0, 15]
  let narrow_edge_anchor = @overlay.OverlayRect::new(0.0, 200.0, 15.0, 30.0)
  let res_pad_gt = @overlay.compute_overlay_layout(
    narrow_edge_anchor,
    @overlay.OverlaySize::new(200.0, 80.0),
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    arrow_padding=25.0,
  )
  assert_result_clean(res_pad_gt)
  assert_true(res_pad_gt.arrow_in_overlap)
  assert_eq(res_pad_gt.arrow_offset, 15.0)
  assert_arrow_invariant(narrow_edge_anchor, res_pad_gt)

  // 2. Zero-area point anchor (context menu) on negative monitor with large arrow_padding
  let neg_vp = @overlay.OverlayRect::new(-1920.0, -1080.0, 1920.0, 1080.0)
  let res_pt = @overlay.compute_overlay_layout_for_point(
    -1900.0,
    -500.0,
    @overlay.OverlaySize::new(160.0, 120.0),
    neg_vp,
    placement=@overlay.OverlayPlacement::BottomCenter,
    arrow_padding=30.0,
  )
  assert_result_clean(res_pt)
  assert_true(res_pt.arrow_in_overlap)
  // Overlay clamped to x = -1920, point is at -1900 -> local overlap is [20, 20]
  assert_eq(res_pt.x, -1920.0)
  assert_eq(res_pt.arrow_offset, 20.0)
  assert_arrow_invariant(
    @overlay.OverlayRect::from_point(-1900.0, -500.0),
    res_pt,
  )

  // 3a. Wide anchor partially overlapping overlay on horizontal main axis (Y cross-axis, cross-flipped)
  let tall_anchor = @overlay.OverlayRect::new(100.0, -50.0, 40.0, 400.0)
  let res_horiz_flip = @overlay.compute_overlay_layout(
    tall_anchor,
    @overlay.OverlaySize::new(120.0, 200.0),
    viewport,
    placement=@overlay.OverlayPlacement::RightStart,
    arrow_padding=16.0,
  )
  assert_result_clean(res_horiz_flip)
  assert_eq(
    res_horiz_flip.resolved_placement,
    @overlay.OverlayPlacement::RightEnd,
  )
  assert_true(res_horiz_flip.flipped_cross)
  assert_true(res_horiz_flip.arrow_in_overlap)
  // Flipped to RightEnd: overlay y = 150..350; anchor center = 150 -> local 0, padded to 16 inside overlap [0, 200]
  assert_eq(res_horiz_flip.y, 150.0)
  assert_eq(res_horiz_flip.arrow_offset, 16.0)
  assert_arrow_invariant(tall_anchor, res_horiz_flip)

  // 3b. Same anchor with FlipAxisPolicy::None: overlay clamped to y = 0..200, anchor center = 150 -> arrow_offset = 150
  let res_horiz_clamp = @overlay.compute_overlay_layout(
    tall_anchor,
    @overlay.OverlaySize::new(120.0, 200.0),
    viewport,
    placement=@overlay.OverlayPlacement::RightStart,
    flip=@overlay.FlipAxisPolicy::None,
    arrow_padding=16.0,
  )
  assert_result_clean(res_horiz_clamp)
  assert_false(res_horiz_clamp.flipped_cross)
  assert_true(res_horiz_clamp.clamped_y)
  assert_true(res_horiz_clamp.arrow_in_overlap)
  assert_eq(res_horiz_clamp.y, 0.0)
  assert_eq(res_horiz_clamp.arrow_offset, 150.0)
  assert_arrow_invariant(tall_anchor, res_horiz_clamp)

  // 3c. Fractional negative coordinates stress for floating-point rounding bounds (no -1e-16 escape)
  let frac_anchor = @overlay.OverlayRect::new(-1920.1, -500.3, 0.3, 0.7)
  let res_frac = @overlay.compute_overlay_layout(
    frac_anchor,
    @overlay.OverlaySize::new(120.3, 80.7),
    @overlay.OverlayRect::new(-1920.1, -1080.3, 1920.2, 1080.6),
    placement=@overlay.OverlayPlacement::BottomStart,
    arrow_padding=12.3,
  )
  assert_result_clean(res_frac)
  assert_true(res_frac.arrow_in_overlap)
  assert_arrow_invariant(frac_anchor, res_frac)

  // 4. Disjoint anchor completely outside viewport -> arrow_in_overlap == false, finite & clamped
  let offscreen_anchor = @overlay.OverlayRect::new(1200.0, 200.0, 40.0, 30.0)
  let res_disjoint = @overlay.compute_overlay_layout(
    offscreen_anchor,
    @overlay.OverlaySize::new(180.0, 90.0),
    viewport,
    placement=@overlay.OverlayPlacement::BottomCenter,
    arrow_padding=12.0,
  )
  assert_result_clean(res_disjoint)
  assert_false(res_disjoint.arrow_in_overlap)
  assert_eq(res_disjoint.arrow_offset, 168.0)
  assert_arrow_invariant(offscreen_anchor, res_disjoint)
}

///|
test "REQ-02 / REQ-03: cross_offset symmetry, horizontal corner flips, and zero-size degeneracies" {
  let viewport = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  let anchor = @overlay.OverlayRect::new(300.0, 250.0, 80.0, 40.0)
  let overlay = @overlay.OverlaySize::new(160.0, 100.0)

  // Signed cross_offset in open space
  let r_off = @overlay.compute_overlay_layout(
    anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_offset=4.0,
    cross_offset=12.0,
  )
  assert_result_clean(r_off)
  assert_eq(r_off.x, 312.0)
  assert_eq(r_off.y, 294.0)
  assert_arrow_invariant(anchor, r_off)

  // cross_offset negates on cross-axis flip (Start -> End uses anchor_max - out_w - cross_off)
  let near_right = @overlay.OverlayRect::new(700.0, 250.0, 80.0, 40.0)
  let r_flip_off = @overlay.compute_overlay_layout(
    near_right,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    cross_offset=10.0,
  )
  assert_result_clean(r_flip_off)
  assert_eq(r_flip_off.resolved_placement, @overlay.OverlayPlacement::BottomEnd)
  assert_true(r_flip_off.flipped_cross)
  assert_eq(r_flip_off.x, 610.0)
  assert_arrow_invariant(near_right, r_flip_off)

  // Horizontal corner flip: RightStart near bottom-right flips to LeftEnd
  let br_anchor = @overlay.OverlayRect::new(720.0, 520.0, 60.0, 50.0)
  let r_hcorner = @overlay.compute_overlay_layout(
    br_anchor,
    @overlay.OverlaySize::new(140.0, 120.0),
    viewport,
    placement=@overlay.OverlayPlacement::RightStart,
  )
  assert_result_clean(r_hcorner)
  assert_eq(r_hcorner.resolved_placement, @overlay.OverlayPlacement::LeftEnd)
  assert_true(r_hcorner.flipped_main)
  assert_true(r_hcorner.flipped_cross)
  assert_eq(r_hcorner.rect, @overlay.OverlayRect::new(580.0, 450.0, 140.0, 120.0))
  assert_arrow_invariant(br_anchor, r_hcorner)

  // Zero-size overlay & zero-size negative viewport
  let r_zero_ov = @overlay.compute_overlay_layout(
    anchor,
    @overlay.OverlaySize::zero(),
    viewport,
    placement=@overlay.OverlayPlacement::TopCenter,
  )
  assert_result_clean(r_zero_ov)
  assert_true(r_zero_ov.rect.is_empty())
  assert_true(is_pos_zero(r_zero_ov.arrow_offset))

  let r_zero_vp = @overlay.compute_overlay_layout(
    @overlay.OverlayRect::new(-100.0, -50.0, 20.0, 20.0),
    overlay,
    @overlay.OverlayRect::from_point(-300.0, -200.0),
    viewport_padding=@overlay.OverlayEdges::all(8.0),
  )
  assert_result_clean(r_zero_vp)
  assert_eq(r_zero_vp.x, -300.0)
  assert_eq(r_zero_vp.y, -200.0)
  assert_true(r_zero_vp.rect.is_empty())
}
