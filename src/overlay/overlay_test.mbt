///|
fn is_pos_zero(v : Double) -> Bool {
  v == 0.0 && 1.0 / v > 0.0
}

///|
fn is_clean_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && (v != 0.0 || 1.0 / v > 0.0)
}

///|
fn assert_result_clean(
  res : @overlay.OverlayLayoutResult,
  fit~ : @overlay.MainAxisFitPolicy = @overlay.MainAxisFitPolicy::Shift,
) -> Unit raise {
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
  // Cross axis max_size always equals safe_cross.len, so rect <= max_size on cross axis
  // under both policies; under ShrinkToAvailable it also holds on the main axis.
  if res.resolved_placement.is_vertical_main() {
    assert_true(res.rect.width() <= res.max_size.width())
  } else {
    assert_true(res.rect.height() <= res.max_size.height())
  }
  match fit {
    @overlay.MainAxisFitPolicy::ShrinkToAvailable => {
      assert_true(res.rect.width() <= res.max_size.width())
      assert_true(res.rect.height() <= res.max_size.height())
    }
    @overlay.MainAxisFitPolicy::Shift => ()
  }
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

  // MainAxisFitPolicy Eq / Hash / Debug
  let shift = @overlay.MainAxisFitPolicy::Shift
  let shrink = @overlay.MainAxisFitPolicy::ShrinkToAvailable
  assert_eq(shift, @overlay.MainAxisFitPolicy::Shift)
  assert_eq(shrink, @overlay.MainAxisFitPolicy::ShrinkToAvailable)
  assert_not_eq(shift, shrink)
  let fit_map : Map[@overlay.MainAxisFitPolicy, Int] = Map([])
  fit_map.set(shift, 1)
  fit_map.set(shrink, 2)
  assert_eq(fit_map.get(shift), Some(1))
  assert_eq(fit_map.get(shrink), Some(2))
  debug_inspect(shift, content="Shift")
  debug_inspect(shrink, content="ShrinkToAvailable")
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
  assert_eq(
    res_both.rect,
    @overlay.OverlayRect::new(580.0, 350.0, 200.0, 150.0),
  )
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
  assert_eq(
    res_main.rect,
    @overlay.OverlayRect::new(600.0, 350.0, 200.0, 150.0),
  )

  // Default Shift: preserves full height 150 and shifts inside safe viewport while max_size reports avail_chosen (60)
  let res_cross = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::CrossOnly,
  )
  assert_result_clean(res_cross)
  assert_eq(res_cross.resolved_placement, @overlay.OverlayPlacement::BottomEnd)
  assert_false(res_cross.flipped_main)
  assert_true(res_cross.flipped_cross)
  assert_true(res_cross.clamped_y)
  assert_eq(res_cross.max_size, @overlay.OverlaySize::new(800.0, 60.0))
  assert_eq(
    res_cross.rect,
    @overlay.OverlayRect::new(580.0, 450.0, 200.0, 150.0),
  )

  let res_cross_shrink = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::CrossOnly,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    res_cross_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(
    res_cross_shrink.resolved_placement,
    @overlay.OverlayPlacement::BottomEnd,
  )
  assert_eq(res_cross_shrink.max_size, @overlay.OverlaySize::new(800.0, 60.0))
  assert_eq(
    res_cross_shrink.rect,
    @overlay.OverlayRect::new(580.0, 540.0, 200.0, 60.0),
  )

  let res_none = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::None,
  )
  assert_result_clean(res_none)
  assert_eq(res_none.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_false(res_none.flipped_main)
  assert_false(res_none.flipped_cross)
  assert_true(res_none.clamped_x)
  assert_true(res_none.clamped_y)
  assert_eq(res_none.max_size, @overlay.OverlaySize::new(800.0, 60.0))
  assert_eq(
    res_none.rect,
    @overlay.OverlayRect::new(600.0, 450.0, 200.0, 150.0),
  )

  let res_none_shrink = @overlay.compute_overlay_layout(
    corner_anchor,
    overlay,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    res_none_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(res_none_shrink.max_size, @overlay.OverlaySize::new(800.0, 60.0))
  assert_eq(
    res_none_shrink.rect,
    @overlay.OverlayRect::new(600.0, 540.0, 200.0, 60.0),
  )

  // Both sides insufficient: bottom = 160, top = 400, requested height = 500 -> picks Top (400)
  // Default Shift preserves height 500 (y=0..500); ShrinkToAvailable clips to 400 (y=0..400)
  let mid_low = @overlay.OverlayRect::new(100.0, 400.0, 80.0, 40.0)
  let tall = @overlay.OverlaySize::new(200.0, 500.0)
  let best = @overlay.compute_overlay_layout(
    mid_low,
    tall,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
  )
  assert_result_clean(best)
  assert_eq(best.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(best.flipped_main)
  assert_eq(best.max_size, @overlay.OverlaySize::new(800.0, 400.0))
  assert_eq(best.rect, @overlay.OverlayRect::new(100.0, 0.0, 200.0, 500.0))
  assert_true(best.clamped_y)

  let best_shrink = @overlay.compute_overlay_layout(
    mid_low,
    tall,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    best_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(best_shrink.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(best_shrink.flipped_main)
  assert_eq(best_shrink.max_size, @overlay.OverlaySize::new(800.0, 400.0))
  assert_eq(
    best_shrink.rect,
    @overlay.OverlayRect::new(100.0, 0.0, 200.0, 400.0),
  )
  assert_true(best_shrink.clamped_y)

  // Exact tie when both sides insufficient: top = 280, bottom = 280, req = 500 -> keeps preferred Bottom
  let centered = @overlay.OverlayRect::new(100.0, 280.0, 80.0, 40.0)
  let tie = @overlay.compute_overlay_layout(
    centered,
    tall,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
  )
  assert_result_clean(tie)
  assert_eq(tie.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_false(tie.flipped_main)
  assert_eq(tie.max_size, @overlay.OverlaySize::new(800.0, 280.0))
  assert_eq(tie.rect, @overlay.OverlayRect::new(100.0, 100.0, 200.0, 500.0))
  assert_true(tie.clamped_y)

  let tie_shrink = @overlay.compute_overlay_layout(
    centered,
    tall,
    viewport,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    tie_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(tie_shrink.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_false(tie_shrink.flipped_main)
  assert_eq(tie_shrink.max_size, @overlay.OverlaySize::new(800.0, 280.0))
  assert_eq(
    tie_shrink.rect,
    @overlay.OverlayRect::new(100.0, 320.0, 200.0, 280.0),
  )

  // Horizontal both-sides overflow: left = 220, right = 500, req_w = 600 -> flips Left -> Right
  let h_anchor = @overlay.OverlayRect::new(220.0, 200.0, 80.0, 40.0)
  let wide = @overlay.OverlaySize::new(600.0, 120.0)
  let h_best = @overlay.compute_overlay_layout(
    h_anchor,
    wide,
    viewport,
    placement=@overlay.OverlayPlacement::LeftStart,
  )
  assert_result_clean(h_best)
  assert_eq(h_best.resolved_placement, @overlay.OverlayPlacement::RightStart)
  assert_true(h_best.flipped_main)
  assert_eq(h_best.max_size, @overlay.OverlaySize::new(500.0, 600.0))
  assert_eq(h_best.rect, @overlay.OverlayRect::new(200.0, 200.0, 600.0, 120.0))
  assert_true(h_best.clamped_x)

  let h_best_shrink = @overlay.compute_overlay_layout(
    h_anchor,
    wide,
    viewport,
    placement=@overlay.OverlayPlacement::LeftStart,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    h_best_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(
    h_best_shrink.resolved_placement,
    @overlay.OverlayPlacement::RightStart,
  )
  assert_true(h_best_shrink.flipped_main)
  assert_eq(h_best_shrink.max_size, @overlay.OverlaySize::new(500.0, 600.0))
  assert_eq(
    h_best_shrink.rect,
    @overlay.OverlayRect::new(300.0, 200.0, 500.0, 120.0),
  )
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
  assert_eq(
    res_cross.resolved_placement,
    @overlay.OverlayPlacement::BottomStart,
  )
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
  assert_eq(
    r_hcorner.rect,
    @overlay.OverlayRect::new(580.0, 450.0, 140.0, 120.0),
  )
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

///|
priv struct SplitMix64 {
  mut state : UInt64
}

///|
fn SplitMix64::new(seed : UInt64) -> SplitMix64 {
  { state: seed, }
}

///|
fn SplitMix64::next_u64(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9E3779B97F4A7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
fn SplitMix64::next_int(self : SplitMix64, bound : Int32) -> Int32 {
  (self.next_u64() % bound.to_uint64()).to_int()
}

///|
fn SplitMix64::next_range_int(
  self : SplitMix64,
  lo : Int32,
  hi : Int32,
) -> Int32 {
  lo + self.next_int(hi - lo + 1)
}

///|
fn min_double(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_double(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v <= lo {
    lo
  } else if v >= hi {
    hi
  } else {
    v
  }
}

///|
fn is_center_placement(p : @overlay.OverlayPlacement) -> Bool {
  match p {
    @overlay.OverlayPlacement::TopCenter
    | @overlay.OverlayPlacement::BottomCenter
    | @overlay.OverlayPlacement::LeftCenter
    | @overlay.OverlayPlacement::RightCenter => true
    _ => false
  }
}

///|
fn is_positive_side(p : @overlay.OverlayPlacement) -> Bool {
  match p {
    @overlay.OverlayPlacement::BottomStart
    | @overlay.OverlayPlacement::BottomCenter
    | @overlay.OverlayPlacement::BottomEnd
    | @overlay.OverlayPlacement::RightStart
    | @overlay.OverlayPlacement::RightCenter
    | @overlay.OverlayPlacement::RightEnd => true
    _ => false
  }
}

///|
fn expected_safe_bounds_1d(
  vp_min : Double,
  vp_max : Double,
  vp_len : Double,
  pad_lo : Double,
  pad_hi : Double,
) -> (Double, Double, Double) {
  let sum = pad_lo + pad_hi
  if !sum.is_inf() && sum <= vp_len {
    let smin = clamp_double(vp_min + pad_lo, vp_min, vp_max)
    let smax = clamp_double(vp_max - pad_hi, smin, vp_max)
    let slen = min_double(max_double(0.0, smax - smin), vp_len)
    (smin, smax, slen)
  } else {
    let ratio = if sum.is_inf() {
      let hl = pad_lo * 0.5
      let hh = pad_hi * 0.5
      let denom = hl + hh
      if denom > 0.0 {
        clamp_double(hl / denom, 0.0, 1.0)
      } else {
        0.5
      }
    } else if sum > 0.0 {
      clamp_double(pad_lo / sum, 0.0, 1.0)
    } else {
      0.0
    }
    let pt = clamp_double(vp_min + vp_len * ratio, vp_min, vp_max)
    (pt, pt, 0.0)
  }
}

///|
fn assert_placement_and_policy_invariants(
  placement : @overlay.OverlayPlacement,
  flip : @overlay.FlipAxisPolicy,
  res : @overlay.OverlayLayoutResult,
) -> Unit raise {
  if !flip.allows_main() {
    assert_false(res.flipped_main)
  }
  if !flip.allows_cross() || is_center_placement(placement) {
    assert_false(res.flipped_cross)
  }
  let mut expected = placement
  if res.flipped_main {
    expected = expected.flip_main()
  }
  if res.flipped_cross {
    expected = expected.flip_cross()
  }
  assert_eq(res.resolved_placement, expected)
  assert_eq(
    res.resolved_placement.is_vertical_main(),
    placement.is_vertical_main(),
  )
}

///|
fn assert_non_occluding_on_main_axis(
  anchor : @overlay.OverlayRect,
  res : @overlay.OverlayLayoutResult,
  main_offset : Double,
) -> Unit raise {
  match res.resolved_placement {
    @overlay.OverlayPlacement::TopStart
    | @overlay.OverlayPlacement::TopCenter
    | @overlay.OverlayPlacement::TopEnd =>
      assert_eq(res.rect.max_y(), anchor.min_y() - main_offset)
    @overlay.OverlayPlacement::BottomStart
    | @overlay.OverlayPlacement::BottomCenter
    | @overlay.OverlayPlacement::BottomEnd =>
      assert_eq(res.rect.min_y(), anchor.max_y() + main_offset)
    @overlay.OverlayPlacement::LeftStart
    | @overlay.OverlayPlacement::LeftCenter
    | @overlay.OverlayPlacement::LeftEnd =>
      assert_eq(res.rect.max_x(), anchor.min_x() - main_offset)
    @overlay.OverlayPlacement::RightStart
    | @overlay.OverlayPlacement::RightCenter
    | @overlay.OverlayPlacement::RightEnd =>
      assert_eq(res.rect.min_x(), anchor.max_x() + main_offset)
  }
}

///|
test "REQ-05: exhaustive 12 placements x 4 corners x 4 edges x center (positive & negative multi-monitor)" {
  let pad = @overlay.OverlayEdges::new(
    top=20.0,
    right=16.0,
    bottom=24.0,
    left=12.0,
  )
  let pos_vp = @overlay.OverlayRect::new(0.0, 0.0, 1000.0, 800.0)
  // Safe bounds for pos_vp: X in [12, 984], Y in [20, 776]
  let shift_x = -1920.0
  let shift_y = -1080.0
  let neg_vp = @overlay.OverlayRect::new(shift_x, shift_y, 1000.0, 800.0)
  let overlay = @overlay.OverlaySize::new(160.0, 100.0)
  let main_off = 8.0
  let arrow_pad = 12.0

  // (anchor_x, anchor_y, near_top, near_bottom, near_left, near_right)
  let positions : Array[(Double, Double, Bool, Bool, Bool, Bool)] = [
    (480.0, 385.0, false, false, false, false), // center open
    (480.0, 30.0, true, false, false, false), // top edge
    (480.0, 736.0, false, true, false, false), // bottom edge
    (22.0, 385.0, false, false, true, false), // left edge
    (934.0, 385.0, false, false, false, true), // right edge
    (22.0, 30.0, true, false, true, false), // top-left corner
    (934.0, 30.0, true, false, false, true), // top-right corner
    (22.0, 736.0, false, true, true, false), // bottom-left corner
    (934.0, 736.0, false, true, false, true), // bottom-right corner
  ]

  let mut checked = 0
  for pos in positions {
    let (ax, ay, near_top, near_bottom, near_left, near_right) = pos
    let pos_anchor = @overlay.OverlayRect::new(ax, ay, 40.0, 30.0)
    let neg_anchor = @overlay.OverlayRect::new(
      ax + shift_x,
      ay + shift_y,
      40.0,
      30.0,
    )

    for placement in @overlay.OverlayPlacement::all() {
      let expect_flip_main = match placement {
        @overlay.OverlayPlacement::TopStart
        | @overlay.OverlayPlacement::TopCenter
        | @overlay.OverlayPlacement::TopEnd => near_top
        @overlay.OverlayPlacement::BottomStart
        | @overlay.OverlayPlacement::BottomCenter
        | @overlay.OverlayPlacement::BottomEnd => near_bottom
        @overlay.OverlayPlacement::LeftStart
        | @overlay.OverlayPlacement::LeftCenter
        | @overlay.OverlayPlacement::LeftEnd => near_left
        @overlay.OverlayPlacement::RightStart
        | @overlay.OverlayPlacement::RightCenter
        | @overlay.OverlayPlacement::RightEnd => near_right
      }
      let expect_flip_cross = match placement {
        @overlay.OverlayPlacement::TopStart
        | @overlay.OverlayPlacement::BottomStart => near_right
        @overlay.OverlayPlacement::TopEnd
        | @overlay.OverlayPlacement::BottomEnd => near_left
        @overlay.OverlayPlacement::LeftStart
        | @overlay.OverlayPlacement::RightStart => near_bottom
        @overlay.OverlayPlacement::LeftEnd
        | @overlay.OverlayPlacement::RightEnd => near_top
        _ => false
      }
      let mut expect_resolved = placement
      if expect_flip_main {
        expect_resolved = expect_resolved.flip_main()
      }
      if expect_flip_cross {
        expect_resolved = expect_resolved.flip_cross()
      }

      let r_pos = @overlay.compute_overlay_layout(
        pos_anchor,
        overlay,
        pos_vp,
        placement~,
        main_offset=main_off,
        viewport_padding=pad,
        flip=@overlay.FlipAxisPolicy::Both,
        arrow_padding=arrow_pad,
      )
      assert_result_clean(r_pos)
      assert_placement_and_policy_invariants(
        placement,
        @overlay.FlipAxisPolicy::Both,
        r_pos,
      )
      assert_eq(r_pos.resolved_placement, expect_resolved)
      assert_eq(r_pos.flipped_main, expect_flip_main)
      assert_eq(r_pos.flipped_cross, expect_flip_cross)
      assert_eq(r_pos.rect.size(), overlay)
      assert_true(r_pos.rect.min_x() >= 12.0)
      assert_true(r_pos.rect.max_x() <= 984.0)
      assert_true(r_pos.rect.min_y() >= 20.0)
      assert_true(r_pos.rect.max_y() <= 776.0)
      assert_non_occluding_on_main_axis(pos_anchor, r_pos, main_off)
      assert_arrow_invariant(pos_anchor, r_pos)

      // Negative multi-monitor viewport must match by exact translation invariance
      let r_neg = @overlay.compute_overlay_layout(
        neg_anchor,
        overlay,
        neg_vp,
        placement~,
        main_offset=main_off,
        viewport_padding=pad,
        flip=@overlay.FlipAxisPolicy::Both,
        arrow_padding=arrow_pad,
      )
      assert_result_clean(r_neg)
      assert_eq(r_neg.resolved_placement, r_pos.resolved_placement)
      assert_eq(r_neg.flipped_main, r_pos.flipped_main)
      assert_eq(r_neg.flipped_cross, r_pos.flipped_cross)
      assert_eq(r_neg.clamped_x, r_pos.clamped_x)
      assert_eq(r_neg.clamped_y, r_pos.clamped_y)
      assert_eq(r_neg.max_size, r_pos.max_size)
      assert_eq(r_neg.rect.size(), r_pos.rect.size())
      assert_eq(r_neg.x, r_pos.x + shift_x)
      assert_eq(r_neg.y, r_pos.y + shift_y)
      assert_eq(r_neg.arrow_offset, r_pos.arrow_offset)
      assert_eq(r_neg.arrow_in_overlap, r_pos.arrow_in_overlap)
      assert_true(r_neg.rect.min_x() >= shift_x + 12.0)
      assert_true(r_neg.rect.max_x() <= shift_x + 984.0)
      assert_true(r_neg.rect.min_y() >= shift_y + 20.0)
      assert_true(r_neg.rect.max_y() <= shift_y + 776.0)
      assert_non_occluding_on_main_axis(neg_anchor, r_neg, main_off)
      assert_arrow_invariant(neg_anchor, r_neg)

      checked += 2
    }
  }
  assert_eq(checked, 216)
}

///|
test "REQ-05: complete FlipAxisPolicy 4-variant matrix across vertical and horizontal overflow regimes" {
  let vp = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  let policies : Array[@overlay.FlipAxisPolicy] = [
    @overlay.FlipAxisPolicy::None,
    @overlay.FlipAxisPolicy::MainOnly,
    @overlay.FlipAxisPolicy::CrossOnly,
    @overlay.FlipAxisPolicy::Both,
  ]

  // Regime 1: Main-only overflow (vertical BottomStart & horizontal RightStart)
  let v_main_anchor = @overlay.OverlayRect::new(300.0, 520.0, 60.0, 30.0)
  let v_ov = @overlay.OverlaySize::new(160.0, 120.0)
  for policy in policies {
    let r = @overlay.compute_overlay_layout(
      v_main_anchor,
      v_ov,
      vp,
      placement=@overlay.OverlayPlacement::BottomStart,
      flip=policy,
    )
    assert_result_clean(r)
    assert_placement_and_policy_invariants(
      @overlay.OverlayPlacement::BottomStart,
      policy,
      r,
    )
    assert_eq(r.flipped_main, policy.allows_main())
    assert_false(r.flipped_cross)
    if policy.allows_main() {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::TopStart)
      assert_eq(r.rect, @overlay.OverlayRect::new(300.0, 400.0, 160.0, 120.0))
      assert_false(r.clamped_y)
    } else {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::BottomStart)
      assert_eq(r.max_size, @overlay.OverlaySize::new(800.0, 50.0))
      // Default Shift preserves height 120 and shifts into [0, 480]
      assert_eq(r.rect, @overlay.OverlayRect::new(300.0, 480.0, 160.0, 120.0))
      assert_true(r.clamped_y)
      let r_shrink = @overlay.compute_overlay_layout(
        v_main_anchor,
        v_ov,
        vp,
        placement=@overlay.OverlayPlacement::BottomStart,
        flip=policy,
        main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
      )
      assert_result_clean(
        r_shrink,
        fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
      )
      assert_eq(r_shrink.max_size, @overlay.OverlaySize::new(800.0, 50.0))
      assert_eq(
        r_shrink.rect,
        @overlay.OverlayRect::new(300.0, 550.0, 160.0, 50.0),
      )
      assert_true(r_shrink.clamped_y)
    }
  }

  let h_main_anchor = @overlay.OverlayRect::new(710.0, 240.0, 40.0, 50.0)
  let h_ov = @overlay.OverlaySize::new(150.0, 120.0)
  for policy in policies {
    let r = @overlay.compute_overlay_layout(
      h_main_anchor,
      h_ov,
      vp,
      placement=@overlay.OverlayPlacement::RightStart,
      flip=policy,
    )
    assert_result_clean(r)
    assert_placement_and_policy_invariants(
      @overlay.OverlayPlacement::RightStart,
      policy,
      r,
    )
    assert_eq(r.flipped_main, policy.allows_main())
    assert_false(r.flipped_cross)
    if policy.allows_main() {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::LeftStart)
      assert_eq(r.rect, @overlay.OverlayRect::new(560.0, 240.0, 150.0, 120.0))
      assert_false(r.clamped_x)
    } else {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::RightStart)
      assert_eq(r.max_size, @overlay.OverlaySize::new(50.0, 600.0))
      // Default Shift preserves width 150 and shifts into [0, 650]
      assert_eq(r.rect, @overlay.OverlayRect::new(650.0, 240.0, 150.0, 120.0))
      assert_true(r.clamped_x)
      let r_shrink = @overlay.compute_overlay_layout(
        h_main_anchor,
        h_ov,
        vp,
        placement=@overlay.OverlayPlacement::RightStart,
        flip=policy,
        main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
      )
      assert_result_clean(
        r_shrink,
        fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
      )
      assert_eq(r_shrink.max_size, @overlay.OverlaySize::new(50.0, 600.0))
      assert_eq(
        r_shrink.rect,
        @overlay.OverlayRect::new(750.0, 240.0, 50.0, 120.0),
      )
      assert_true(r_shrink.clamped_x)
    }
  }

  // Regime 2: Cross-only overflow (vertical TopEnd near left & horizontal LeftEnd near top)
  let v_cross_anchor = @overlay.OverlayRect::new(20.0, 300.0, 40.0, 30.0)
  for policy in policies {
    let r = @overlay.compute_overlay_layout(
      v_cross_anchor,
      v_ov,
      vp,
      placement=@overlay.OverlayPlacement::TopEnd,
      flip=policy,
    )
    assert_result_clean(r)
    assert_false(r.flipped_main)
    assert_eq(r.flipped_cross, policy.allows_cross())
    if policy.allows_cross() {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::TopStart)
      assert_eq(r.rect, @overlay.OverlayRect::new(20.0, 180.0, 160.0, 120.0))
      assert_false(r.clamped_x)
    } else {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::TopEnd)
      assert_eq(r.rect, @overlay.OverlayRect::new(0.0, 180.0, 160.0, 120.0))
      assert_true(r.clamped_x)
    }
  }

  let h_cross_anchor = @overlay.OverlayRect::new(400.0, 20.0, 40.0, 30.0)
  for policy in policies {
    let r = @overlay.compute_overlay_layout(
      h_cross_anchor,
      h_ov,
      vp,
      placement=@overlay.OverlayPlacement::LeftEnd,
      flip=policy,
    )
    assert_result_clean(r)
    assert_false(r.flipped_main)
    assert_eq(r.flipped_cross, policy.allows_cross())
    if policy.allows_cross() {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::LeftStart)
      assert_eq(r.rect, @overlay.OverlayRect::new(250.0, 20.0, 150.0, 120.0))
      assert_false(r.clamped_y)
    } else {
      assert_eq(r.resolved_placement, @overlay.OverlayPlacement::LeftEnd)
      assert_eq(r.rect, @overlay.OverlayRect::new(250.0, 0.0, 150.0, 120.0))
      assert_true(r.clamped_y)
    }
  }

  // Regime 3: Dual-axis overflow (horizontal LeftEnd at top-left & Center never cross-flips)
  let tl_anchor = @overlay.OverlayRect::new(30.0, 20.0, 40.0, 30.0)
  for policy in policies {
    let r_he = @overlay.compute_overlay_layout(
      tl_anchor,
      h_ov,
      vp,
      placement=@overlay.OverlayPlacement::LeftEnd,
      flip=policy,
    )
    assert_result_clean(r_he)
    assert_eq(r_he.flipped_main, policy.allows_main())
    assert_eq(r_he.flipped_cross, policy.allows_cross())
    assert_placement_and_policy_invariants(
      @overlay.OverlayPlacement::LeftEnd,
      policy,
      r_he,
    )

    // TopCenter at top-left: main can flip, cross NEVER flips
    let r_tc = @overlay.compute_overlay_layout(
      tl_anchor,
      v_ov,
      vp,
      placement=@overlay.OverlayPlacement::TopCenter,
      flip=policy,
    )
    assert_result_clean(r_tc)
    assert_eq(r_tc.flipped_main, policy.allows_main())
    assert_false(r_tc.flipped_cross)
    assert_true(r_tc.clamped_x)
  }

  // Regime 4: Both-sides main overflow + cross overflow (bottom=100, top=460, req_h=520)
  let both_ov_anchor = @overlay.OverlayRect::new(720.0, 460.0, 50.0, 40.0)
  let huge_ov = @overlay.OverlaySize::new(180.0, 520.0)
  for policy in policies {
    let r = @overlay.compute_overlay_layout(
      both_ov_anchor,
      huge_ov,
      vp,
      placement=@overlay.OverlayPlacement::BottomStart,
      flip=policy,
    )
    assert_result_clean(r)
    assert_eq(r.flipped_main, policy.allows_main())
    assert_eq(r.flipped_cross, policy.allows_cross())
    if policy.allows_main() {
      assert_eq(r.max_size, @overlay.OverlaySize::new(800.0, 460.0))
      assert_eq(r.rect.height(), 520.0)
      assert_eq(r.y, 0.0)
    } else {
      assert_eq(r.max_size, @overlay.OverlaySize::new(800.0, 100.0))
      assert_eq(r.rect.height(), 520.0)
      assert_eq(r.y, 80.0)
    }
    assert_true(r.clamped_y)
    assert_arrow_invariant(both_ov_anchor, r)

    let r_shrink = @overlay.compute_overlay_layout(
      both_ov_anchor,
      huge_ov,
      vp,
      placement=@overlay.OverlayPlacement::BottomStart,
      flip=policy,
      main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
    )
    assert_result_clean(
      r_shrink,
      fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
    )
    assert_eq(r_shrink.flipped_main, policy.allows_main())
    assert_eq(r_shrink.flipped_cross, policy.allows_cross())
    if policy.allows_main() {
      assert_eq(r_shrink.max_size, @overlay.OverlaySize::new(800.0, 460.0))
      assert_eq(r_shrink.rect.height(), 460.0)
      assert_eq(r_shrink.y, 0.0)
    } else {
      assert_eq(r_shrink.max_size, @overlay.OverlaySize::new(800.0, 100.0))
      assert_eq(r_shrink.rect.height(), 100.0)
      assert_eq(r_shrink.y, 500.0)
    }
    assert_arrow_invariant(both_ov_anchor, r_shrink)
  }
}

///|
test "REQ-05: both-sides main overflow best-space selection, tie-breaking, asymmetric padding, and signed main_offset" {
  let vp = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  // Asymmetric padding: safe X in [30, 790] (len 760), safe Y in [60, 580] (len 520)
  let pad = @overlay.OverlayEdges::new(
    top=60.0,
    right=10.0,
    bottom=20.0,
    left=30.0,
  )

  // --- Vertical main axis with main_offset = 12.0 ---
  // Safe Y = [60, 580]. Anchor height = 40.
  // Case V1: Top larger than Bottom (ay = 340 -> top avail = 340 - 12 - 60 = 268; bottom avail = 580 - 392 = 188)
  let v_top_bigger = @overlay.OverlayRect::new(200.0, 340.0, 80.0, 40.0)
  let tall = @overlay.OverlaySize::new(220.0, 400.0)

  // Preferred Top -> stays Top (avail_pref 268 > avail_opp 188)
  // Default Shift preserves height 400 (y=60..460 <= 580); ShrinkToAvailable clips to 268
  let v1_top = @overlay.compute_overlay_layout(
    v_top_bigger,
    tall,
    vp,
    placement=@overlay.OverlayPlacement::TopCenter,
    main_offset=12.0,
    viewport_padding=pad,
  )
  assert_result_clean(v1_top)
  assert_eq(v1_top.resolved_placement, @overlay.OverlayPlacement::TopCenter)
  assert_false(v1_top.flipped_main)
  assert_eq(v1_top.max_size, @overlay.OverlaySize::new(760.0, 268.0))
  assert_eq(v1_top.rect.height(), 400.0)
  assert_eq(v1_top.y, 60.0)
  assert_true(v1_top.clamped_y)

  let v1_top_shrink = @overlay.compute_overlay_layout(
    v_top_bigger,
    tall,
    vp,
    placement=@overlay.OverlayPlacement::TopCenter,
    main_offset=12.0,
    viewport_padding=pad,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    v1_top_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(v1_top_shrink.max_size, @overlay.OverlaySize::new(760.0, 268.0))
  assert_eq(v1_top_shrink.rect.height(), 268.0)
  assert_eq(v1_top_shrink.y, 60.0)

  // Preferred Bottom -> flips to Top (avail_opp 268 > avail_pref 188)
  let v1_bot = @overlay.compute_overlay_layout(
    v_top_bigger,
    tall,
    vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    main_offset=12.0,
    viewport_padding=pad,
  )
  assert_result_clean(v1_bot)
  assert_eq(v1_bot.resolved_placement, @overlay.OverlayPlacement::TopEnd)
  assert_true(v1_bot.flipped_main)
  assert_eq(v1_bot.max_size, @overlay.OverlaySize::new(760.0, 268.0))
  assert_eq(v1_bot.rect.height(), 400.0)
  assert_eq(v1_bot.y, 60.0)

  let v1_bot_shrink = @overlay.compute_overlay_layout(
    v_top_bigger,
    tall,
    vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    main_offset=12.0,
    viewport_padding=pad,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    v1_bot_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(v1_bot_shrink.rect.height(), 268.0)
  assert_eq(v1_bot_shrink.y, 60.0)

  // Case V2: Exact vertical tie inside asymmetric safe region (ay = 300 -> top = 300 - 12 - 60 = 228; bottom = 580 - 352 = 228)
  let v_tie_anchor = @overlay.OverlayRect::new(200.0, 300.0, 80.0, 40.0)
  for
    p in [
      @overlay.OverlayPlacement::TopStart,
      @overlay.OverlayPlacement::TopCenter,
      @overlay.OverlayPlacement::TopEnd,
      @overlay.OverlayPlacement::BottomStart,
      @overlay.OverlayPlacement::BottomCenter,
      @overlay.OverlayPlacement::BottomEnd,
    ] {
    let r = @overlay.compute_overlay_layout(
      v_tie_anchor,
      tall,
      vp,
      placement=p,
      main_offset=12.0,
      viewport_padding=pad,
    )
    assert_result_clean(r)
    assert_false(r.flipped_main)
    assert_eq(r.resolved_placement, p)
    assert_eq(r.max_size, @overlay.OverlaySize::new(760.0, 228.0))
    assert_eq(r.rect.height(), 400.0)
    assert_true(r.rect.min_y() >= 60.0 && r.rect.max_y() <= 580.0)

    let r_shrink = @overlay.compute_overlay_layout(
      v_tie_anchor,
      tall,
      vp,
      placement=p,
      main_offset=12.0,
      viewport_padding=pad,
      main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
    )
    assert_result_clean(
      r_shrink,
      fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
    )
    assert_false(r_shrink.flipped_main)
    assert_eq(r_shrink.resolved_placement, p)
    assert_eq(r_shrink.max_size, @overlay.OverlaySize::new(760.0, 228.0))
    assert_eq(r_shrink.rect.height(), 228.0)
  }

  // Case V3: Negative main_offset = -10.0 increases available space on both sides
  // ay = 340 -> top = 340 - (-10) - 60 = 290; bottom = 580 - (380 - 10) = 210
  let v_neg_off = @overlay.compute_overlay_layout(
    v_top_bigger,
    tall,
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_offset=-10.0,
    viewport_padding=pad,
  )
  assert_result_clean(v_neg_off)
  assert_eq(v_neg_off.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(v_neg_off.flipped_main)
  assert_eq(v_neg_off.max_size, @overlay.OverlaySize::new(760.0, 290.0))
  assert_eq(v_neg_off.rect.height(), 400.0)
  assert_eq(v_neg_off.y, 60.0)

  let v_neg_off_shrink = @overlay.compute_overlay_layout(
    v_top_bigger,
    tall,
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    main_offset=-10.0,
    viewport_padding=pad,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    v_neg_off_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(v_neg_off_shrink.rect.height(), 290.0)
  assert_eq(v_neg_off_shrink.y, 60.0)

  // --- Horizontal main axis with main_offset = 10.0 ---
  // Safe X = [30, 790]. Anchor width = 60.
  // Case H1: Left larger than Right (ax = 460 -> left = 460 - 10 - 30 = 420; right = 790 - 530 = 260)
  let h_left_bigger = @overlay.OverlayRect::new(460.0, 240.0, 60.0, 50.0)
  let wide = @overlay.OverlaySize::new(500.0, 140.0)

  let h1_left = @overlay.compute_overlay_layout(
    h_left_bigger,
    wide,
    vp,
    placement=@overlay.OverlayPlacement::LeftCenter,
    main_offset=10.0,
    viewport_padding=pad,
  )
  assert_result_clean(h1_left)
  assert_eq(h1_left.resolved_placement, @overlay.OverlayPlacement::LeftCenter)
  assert_false(h1_left.flipped_main)
  assert_eq(h1_left.max_size, @overlay.OverlaySize::new(420.0, 520.0))
  assert_eq(h1_left.rect.width(), 500.0)
  assert_eq(h1_left.x, 30.0)

  let h1_left_shrink = @overlay.compute_overlay_layout(
    h_left_bigger,
    wide,
    vp,
    placement=@overlay.OverlayPlacement::LeftCenter,
    main_offset=10.0,
    viewport_padding=pad,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    h1_left_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(h1_left_shrink.rect.width(), 420.0)
  assert_eq(h1_left_shrink.x, 30.0)

  let h1_right = @overlay.compute_overlay_layout(
    h_left_bigger,
    wide,
    vp,
    placement=@overlay.OverlayPlacement::RightStart,
    main_offset=10.0,
    viewport_padding=pad,
  )
  assert_result_clean(h1_right)
  assert_eq(h1_right.resolved_placement, @overlay.OverlayPlacement::LeftStart)
  assert_true(h1_right.flipped_main)
  assert_eq(h1_right.max_size, @overlay.OverlaySize::new(420.0, 520.0))
  assert_eq(h1_right.rect.width(), 500.0)
  assert_eq(h1_right.x, 30.0)

  let h1_right_shrink = @overlay.compute_overlay_layout(
    h_left_bigger,
    wide,
    vp,
    placement=@overlay.OverlayPlacement::RightStart,
    main_offset=10.0,
    viewport_padding=pad,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    h1_right_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(h1_right_shrink.rect.width(), 420.0)
  assert_eq(h1_right_shrink.x, 30.0)

  // Case H2: Exact horizontal tie inside asymmetric safe region (ax = 380 -> left = 380 - 10 - 30 = 340; right = 790 - 450 = 340)
  let h_tie_anchor = @overlay.OverlayRect::new(380.0, 240.0, 60.0, 50.0)
  for
    p in [
      @overlay.OverlayPlacement::LeftStart,
      @overlay.OverlayPlacement::LeftCenter,
      @overlay.OverlayPlacement::LeftEnd,
      @overlay.OverlayPlacement::RightStart,
      @overlay.OverlayPlacement::RightCenter,
      @overlay.OverlayPlacement::RightEnd,
    ] {
    let r = @overlay.compute_overlay_layout(
      h_tie_anchor,
      wide,
      vp,
      placement=p,
      main_offset=10.0,
      viewport_padding=pad,
    )
    assert_result_clean(r)
    assert_false(r.flipped_main)
    assert_eq(r.resolved_placement, p)
    assert_eq(r.max_size, @overlay.OverlaySize::new(340.0, 520.0))
    assert_eq(r.rect.width(), 500.0)
    assert_true(r.rect.min_x() >= 30.0 && r.rect.max_x() <= 790.0)

    let r_shrink = @overlay.compute_overlay_layout(
      h_tie_anchor,
      wide,
      vp,
      placement=p,
      main_offset=10.0,
      viewport_padding=pad,
      main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
    )
    assert_result_clean(
      r_shrink,
      fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
    )
    assert_false(r_shrink.flipped_main)
    assert_eq(r_shrink.resolved_placement, p)
    assert_eq(r_shrink.max_size, @overlay.OverlaySize::new(340.0, 520.0))
    assert_eq(r_shrink.rect.width(), 340.0)
  }

  // Case H3: Negative main_offset = -15.0 on horizontal axis
  // ax = 460 -> left = 460 + 15 - 30 = 445; right = 790 - (520 - 15) = 285
  let h_neg_off = @overlay.compute_overlay_layout(
    h_left_bigger,
    wide,
    vp,
    placement=@overlay.OverlayPlacement::RightEnd,
    main_offset=-15.0,
    viewport_padding=pad,
  )
  assert_result_clean(h_neg_off)
  assert_eq(h_neg_off.resolved_placement, @overlay.OverlayPlacement::LeftEnd)
  assert_true(h_neg_off.flipped_main)
  assert_eq(h_neg_off.max_size, @overlay.OverlaySize::new(445.0, 520.0))
  assert_eq(h_neg_off.rect.width(), 500.0)
  assert_eq(h_neg_off.x, 30.0)

  let h_neg_off_shrink = @overlay.compute_overlay_layout(
    h_left_bigger,
    wide,
    vp,
    placement=@overlay.OverlayPlacement::RightEnd,
    main_offset=-15.0,
    viewport_padding=pad,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    h_neg_off_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(h_neg_off_shrink.rect.width(), 445.0)
  assert_eq(h_neg_off_shrink.x, 30.0)

  // Cross-axis overflow tie: symmetric anchor [390, 430] inside safe X [30, 790] with overlay width 760 -> wait:
  // If overlay width = 900, clamped out_w = 760: pref Start = 390 (over = 390+760-790 = 360), alt End = 430-760 = -330 (over = 30-(-330) = 360) -> exact tie => no cross flip
  let sym_x_anchor = @overlay.OverlayRect::new(390.0, 100.0, 40.0, 30.0)
  let r_cross_tie = @overlay.compute_overlay_layout(
    sym_x_anchor,
    @overlay.OverlaySize::new(900.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
  )
  assert_result_clean(r_cross_tie)
  assert_false(r_cross_tie.flipped_cross)
  assert_eq(
    r_cross_tie.resolved_placement,
    @overlay.OverlayPlacement::BottomStart,
  )
  assert_true(r_cross_tie.clamped_x)
  assert_eq(r_cross_tie.rect.width(), 760.0)
}

///|
test "REQ-05: negative multi-monitor, cross-zero viewport, asymmetric/excessive padding, point anchors, and signed offsets" {
  // 1. Far-negative dual monitor (-3840, -2160, 1920, 1080) with notch/dock/sidebar padding
  let far_neg_vp = @overlay.OverlayRect::new(-3840.0, -2160.0, 1920.0, 1080.0)
  let mobile_pad = @overlay.OverlayEdges::new(
    top=59.0,
    right=16.0,
    bottom=34.0,
    left=88.0,
  )
  // Safe bounds: X in [-3752, -1936], Y in [-2101, -1114]
  let far_anchor = @overlay.OverlayRect::new(-3740.0, -1160.0, 50.0, 30.0)
  let r_far = @overlay.compute_overlay_layout(
    far_anchor,
    @overlay.OverlaySize::new(260.0, 180.0),
    far_neg_vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    main_offset=6.0,
    viewport_padding=mobile_pad,
  )
  assert_result_clean(r_far)
  assert_eq(r_far.resolved_placement, @overlay.OverlayPlacement::TopStart)
  assert_true(r_far.flipped_main)
  assert_true(r_far.flipped_cross)
  assert_eq(r_far.x, -3740.0)
  assert_eq(r_far.y, -1346.0)
  assert_true(r_far.x < -3000.0)
  assert_true(r_far.y < -1000.0)
  assert_arrow_invariant(far_anchor, r_far)

  // 2. Cross-zero viewport [-960, 960] x [-540, 540] with anchor straddling (0, 0)
  let cross_vp = @overlay.OverlayRect::new(-960.0, -540.0, 1920.0, 1080.0)
  let origin_anchor = @overlay.OverlayRect::new(-20.0, -15.0, 40.0, 30.0)
  for p in @overlay.OverlayPlacement::all() {
    let r = @overlay.compute_overlay_layout(
      origin_anchor,
      @overlay.OverlaySize::new(120.0, 80.0),
      cross_vp,
      placement=p,
      main_offset=5.0,
    )
    assert_result_clean(r)
    assert_false(r.flipped_main)
    assert_false(r.flipped_cross)
    assert_false(r.clamped_x)
    assert_false(r.clamped_y)
    assert_non_occluding_on_main_axis(origin_anchor, r, 5.0)
    assert_arrow_invariant(origin_anchor, r)
  }

  // 3. Excessive padding: single-axis excessive preserves the other axis; overflowing sum stays clean
  let small_neg_vp = @overlay.OverlayRect::new(-500.0, -400.0, 200.0, 300.0)
  let x_excess_only = @overlay.OverlayEdges::new(
    top=20.0,
    right=0.0,
    bottom=20.0,
    left=250.0,
  )
  let r_x_exc = @overlay.compute_overlay_layout(
    @overlay.OverlayRect::new(-400.0, -300.0, 40.0, 30.0),
    @overlay.OverlaySize::new(100.0, 80.0),
    small_neg_vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=x_excess_only,
  )
  assert_result_clean(r_x_exc)
  assert_eq(r_x_exc.x, -300.0) // ratio = 1.0 -> vp_max_x = -300
  assert_eq(r_x_exc.rect.width(), 0.0)
  assert_eq(r_x_exc.rect.height(), 80.0)
  assert_eq(r_x_exc.max_size.width(), 0.0)
  assert_true(r_x_exc.max_size.height() > 0.0)
  assert_true(r_x_exc.clamped_x)
  assert_false(r_x_exc.clamped_y)

  let ovf_pad = @overlay.OverlayEdges::new(
    top=1.5e308,
    right=0.5e308,
    bottom=0.5e308,
    left=1.5e308,
  )
  let r_ovf_pad = @overlay.compute_overlay_layout(
    @overlay.OverlayRect::new(-400.0, -300.0, 40.0, 30.0),
    @overlay.OverlaySize::new(100.0, 80.0),
    small_neg_vp,
    viewport_padding=ovf_pad,
  )
  assert_result_clean(r_ovf_pad)
  assert_eq(r_ovf_pad.x, -350.0) // -500 + 200 * 0.75
  assert_eq(r_ovf_pad.y, -175.0) // -400 + 300 * 0.75
  assert_eq(r_ovf_pad.max_size, @overlay.OverlaySize::zero())

  // 4. Context-menu point anchors (compute_overlay_layout_for_point) on negative monitor corners & equivalence
  let neg_mon = @overlay.OverlayRect::new(-1920.0, -1080.0, 1920.0, 1080.0)
  let ctx_size = @overlay.OverlaySize::new(220.0, 260.0)
  let corner_pts : Array[(Double, Double, @overlay.OverlayPlacement)] = [
    (-1910.0, -1070.0, @overlay.OverlayPlacement::BottomStart),
    (-10.0, -1070.0, @overlay.OverlayPlacement::BottomEnd),
    (-1910.0, -10.0, @overlay.OverlayPlacement::TopStart),
    (-10.0, -10.0, @overlay.OverlayPlacement::TopEnd),
  ]
  for pt in corner_pts {
    let (px, py, expected_p) = pt
    let r_pt = @overlay.compute_overlay_layout_for_point(
      px,
      py,
      ctx_size,
      neg_mon,
      placement=@overlay.OverlayPlacement::BottomStart,
      viewport_padding=@overlay.OverlayEdges::all(8.0),
      arrow_padding=12.0,
    )
    let r_eq = @overlay.compute_overlay_layout(
      @overlay.OverlayRect::from_point(px, py),
      ctx_size,
      neg_mon,
      placement=@overlay.OverlayPlacement::BottomStart,
      viewport_padding=@overlay.OverlayEdges::all(8.0),
      arrow_padding=12.0,
    )
    assert_eq(r_pt, r_eq)
    assert_result_clean(r_pt)
    assert_eq(r_pt.resolved_placement, expected_p)
    assert_true(r_pt.rect.min_x() >= -1912.0)
    assert_true(r_pt.rect.max_x() <= -8.0)
    assert_true(r_pt.rect.min_y() >= -1072.0)
    assert_true(r_pt.rect.max_y() <= -8.0)
    assert_arrow_invariant(@overlay.OverlayRect::from_point(px, py), r_pt)
  }

  // 5. Signed cross_offset symmetry for End -> Start flip and Center
  let open_vp = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  let left_anchor = @overlay.OverlayRect::new(40.0, 200.0, 60.0, 40.0)
  // BottomEnd with cross_offset = -10: pref = 100 - 160 + (-10) = -70 (overflows), alt = 40 - (-10) = 50 (fits!)
  let r_end_flip = @overlay.compute_overlay_layout(
    left_anchor,
    @overlay.OverlaySize::new(160.0, 80.0),
    open_vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    cross_offset=-10.0,
  )
  assert_result_clean(r_end_flip)
  assert_eq(
    r_end_flip.resolved_placement,
    @overlay.OverlayPlacement::BottomStart,
  )
  assert_true(r_end_flip.flipped_cross)
  assert_eq(r_end_flip.x, 50.0)

  let mid_anchor = @overlay.OverlayRect::new(300.0, 200.0, 60.0, 40.0)
  let r_center_neg = @overlay.compute_overlay_layout(
    mid_anchor,
    @overlay.OverlaySize::new(160.0, 80.0),
    open_vp,
    placement=@overlay.OverlayPlacement::BottomCenter,
    cross_offset=-15.0,
  )
  assert_eq(r_center_neg.x, 235.0) // 300 + (60-160)/2 - 15
}

///|
test "REQ-05: arrow_offset exhaustive branches (vertical/horizontal, padding regimes, partial overlap, point, disjoint, zero-size)" {
  let vp = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)

  // 1. All arrow_padding regimes on centered open overlay (vertical & horizontal)
  let center_anchor = @overlay.OverlayRect::new(350.0, 250.0, 100.0, 60.0)
  let ov = @overlay.OverlaySize::new(200.0, 120.0)
  for ap in [0.0, 16.0, 100.0, 250.0] {
    let rv = @overlay.compute_overlay_layout(
      center_anchor,
      ov,
      vp,
      placement=@overlay.OverlayPlacement::BottomCenter,
      arrow_padding=ap,
    )
    assert_result_clean(rv)
    assert_true(rv.arrow_in_overlap)
    assert_eq(rv.arrow_offset, 100.0)
    assert_arrow_invariant(center_anchor, rv)

    let rh = @overlay.compute_overlay_layout(
      center_anchor,
      ov,
      vp,
      placement=@overlay.OverlayPlacement::RightCenter,
      arrow_padding=ap,
    )
    assert_result_clean(rh)
    assert_true(rh.arrow_in_overlap)
    assert_eq(rh.arrow_offset, 60.0)
    assert_arrow_invariant(center_anchor, rh)
  }

  // 2. Partial overlap on END edge (anchor extends beyond overlay max_x) with arrow_padding > overlap width
  // Overlay [600, 800], anchor [790, 840] -> overlap [790, 800], local [190, 200]; arrow_padding=25 -> inner [25, 175]
  // Overlap is disjoint from inner_hi=175 -> must clamp to local_lo = 190.0 (NOT 175.0!)
  let right_partial_anchor = @overlay.OverlayRect::new(790.0, 200.0, 50.0, 30.0)
  let r_end_ovl = @overlay.compute_overlay_layout(
    right_partial_anchor,
    @overlay.OverlaySize::new(200.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    flip=@overlay.FlipAxisPolicy::None,
    arrow_padding=25.0,
  )
  assert_result_clean(r_end_ovl)
  assert_eq(r_end_ovl.x, 600.0)
  assert_true(r_end_ovl.arrow_in_overlap)
  assert_eq(r_end_ovl.arrow_offset, 190.0)
  assert_arrow_invariant(right_partial_anchor, r_end_ovl)

  // 3. Horizontal main axis: partial overlap on top edge & bottom edge with arrow_padding > overlap
  let top_partial = @overlay.OverlayRect::new(200.0, -30.0, 40.0, 42.0) // Y in [-30, 12], overlap with [0, 160] is [0, 12]
  let r_h_top = @overlay.compute_overlay_layout(
    top_partial,
    @overlay.OverlaySize::new(120.0, 160.0),
    vp,
    placement=@overlay.OverlayPlacement::RightStart,
    flip=@overlay.FlipAxisPolicy::None,
    arrow_padding=30.0,
  )
  assert_result_clean(r_h_top)
  assert_true(r_h_top.arrow_in_overlap)
  assert_eq(r_h_top.arrow_offset, 12.0)
  assert_arrow_invariant(top_partial, r_h_top)

  let bot_partial = @overlay.OverlayRect::new(200.0, 588.0, 40.0, 42.0) // Y in [588, 630], overlap with [440, 600] is [588, 600] -> local [148, 160]
  let r_h_bot = @overlay.compute_overlay_layout(
    bot_partial,
    @overlay.OverlaySize::new(120.0, 160.0),
    vp,
    placement=@overlay.OverlayPlacement::RightEnd,
    flip=@overlay.FlipAxisPolicy::None,
    arrow_padding=30.0,
  )
  assert_result_clean(r_h_bot)
  assert_true(r_h_bot.arrow_in_overlap)
  assert_eq(r_h_bot.arrow_offset, 148.0)
  assert_arrow_invariant(bot_partial, r_h_bot)

  // 4. Point anchor at exact left edge (0.0), exact right edge (800.0), and near-edge interior (5.0)
  let r_pt_0 = @overlay.compute_overlay_layout_for_point(
    0.0,
    200.0,
    @overlay.OverlaySize::new(150.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    arrow_padding=40.0,
  )
  assert_true(r_pt_0.arrow_in_overlap)
  assert_true(is_pos_zero(r_pt_0.arrow_offset))
  assert_arrow_invariant(@overlay.OverlayRect::from_point(0.0, 200.0), r_pt_0)

  let r_pt_800 = @overlay.compute_overlay_layout_for_point(
    800.0,
    200.0,
    @overlay.OverlaySize::new(150.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::BottomEnd,
    arrow_padding=40.0,
  )
  assert_true(r_pt_800.arrow_in_overlap)
  assert_eq(r_pt_800.arrow_offset, 150.0)
  assert_arrow_invariant(
    @overlay.OverlayRect::from_point(800.0, 200.0),
    r_pt_800,
  )

  let r_pt_5 = @overlay.compute_overlay_layout_for_point(
    5.0,
    200.0,
    @overlay.OverlaySize::new(150.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::BottomCenter,
    arrow_padding=40.0,
  )
  assert_true(r_pt_5.arrow_in_overlap)
  assert_eq(r_pt_5.arrow_offset, 5.0)
  assert_arrow_invariant(@overlay.OverlayRect::from_point(5.0, 200.0), r_pt_5)

  // 5. Disjoint anchors on all 4 sides outside viewport
  let off_left = @overlay.OverlayRect::new(-200.0, 250.0, 40.0, 30.0)
  let r_ol = @overlay.compute_overlay_layout(
    off_left,
    @overlay.OverlaySize::new(160.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::BottomCenter,
    arrow_padding=15.0,
  )
  assert_false(r_ol.arrow_in_overlap)
  assert_eq(r_ol.arrow_offset, 15.0)
  assert_arrow_invariant(off_left, r_ol)

  let off_right = @overlay.OverlayRect::new(1000.0, 250.0, 40.0, 30.0)
  let r_or = @overlay.compute_overlay_layout(
    off_right,
    @overlay.OverlaySize::new(160.0, 80.0),
    vp,
    placement=@overlay.OverlayPlacement::TopCenter,
    arrow_padding=15.0,
  )
  assert_false(r_or.arrow_in_overlap)
  assert_eq(r_or.arrow_offset, 145.0)
  assert_arrow_invariant(off_right, r_or)

  let off_top = @overlay.OverlayRect::new(300.0, -150.0, 40.0, 30.0)
  let r_ot = @overlay.compute_overlay_layout(
    off_top,
    @overlay.OverlaySize::new(160.0, 100.0),
    vp,
    placement=@overlay.OverlayPlacement::RightCenter,
    arrow_padding=18.0,
  )
  assert_false(r_ot.arrow_in_overlap)
  assert_eq(r_ot.arrow_offset, 18.0)
  assert_arrow_invariant(off_top, r_ot)

  let off_bot = @overlay.OverlayRect::new(300.0, 850.0, 40.0, 30.0)
  let r_ob = @overlay.compute_overlay_layout(
    off_bot,
    @overlay.OverlaySize::new(160.0, 100.0),
    vp,
    placement=@overlay.OverlayPlacement::LeftCenter,
    arrow_padding=18.0,
  )
  assert_false(r_ob.arrow_in_overlap)
  assert_eq(r_ob.arrow_offset, 82.0)
  assert_arrow_invariant(off_bot, r_ob)

  // 6. Zero-width & zero-height overlay degeneracies
  for
    sz in [
      @overlay.OverlaySize::new(0.0, 0.0),
      @overlay.OverlaySize::new(0.0, 100.0),
      @overlay.OverlaySize::new(100.0, 0.0),
    ] {
    for
      p in [
        @overlay.OverlayPlacement::BottomStart,
        @overlay.OverlayPlacement::RightStart,
      ] {
      let r = @overlay.compute_overlay_layout(
        center_anchor,
        sz,
        vp,
        placement=p,
        arrow_padding=12.0,
      )
      assert_result_clean(r)
      assert_arrow_invariant(center_anchor, r)
      let out_cross = if r.resolved_placement.is_vertical_main() {
        r.rect.width()
      } else {
        r.rect.height()
      }
      if out_cross == 0.0 {
        assert_true(is_pos_zero(r.arrow_offset))
      }
    }
  }
}

///|
test "REQ-05: deterministic fixed-seed randomized geometric fuzz invariants (3,000 scenarios, 0 violations)" {
  let rng = SplitMix64::new(0x5EED_0412_CAFE_BABEUL)
  let placements = @overlay.OverlayPlacement::all()
  let policies : Array[@overlay.FlipAxisPolicy] = [
    @overlay.FlipAxisPolicy::None,
    @overlay.FlipAxisPolicy::MainOnly,
    @overlay.FlipAxisPolicy::CrossOnly,
    @overlay.FlipAxisPolicy::Both,
  ]

  // Part A: 2,000 exact-dyadic scenarios (0.25-grid -> exact IEEE-754 arithmetic,
  // enabling strict zero-epsilon containment, exact max_size/flip oracle, and exact
  // multi-monitor negative translation invariance).
  let mut exact_count = 0
  let shift_x = -3840.0
  let shift_y = -2160.0
  while exact_count < 2000 {
    // Viewport origin in positive, negative, or cross-zero regimes
    let vp_mode = exact_count % 5
    let vp_x = match vp_mode {
      0 => rng.next_range_int(0, 800).to_double() * 0.25
      1 => rng.next_range_int(-16000, -4000).to_double() * 0.25
      2 => rng.next_range_int(-4000, 4000).to_double() * 0.25
      3 => -1920.0
      _ => rng.next_range_int(-8000, 8000).to_double() * 0.25
    }
    let vp_y = match vp_mode {
      0 => rng.next_range_int(0, 600).to_double() * 0.25
      1 => rng.next_range_int(-12000, -3000).to_double() * 0.25
      2 => rng.next_range_int(-3000, 3000).to_double() * 0.25
      3 => -1080.0
      _ => rng.next_range_int(-6000, 6000).to_double() * 0.25
    }
    let vp_w = if rng.next_int(25) == 0 {
      0.0
    } else {
      rng.next_range_int(4, 8000).to_double() * 0.25
    }
    let vp_h = if rng.next_int(25) == 0 {
      0.0
    } else {
      rng.next_range_int(4, 6000).to_double() * 0.25
    }
    let vp = @overlay.OverlayRect::new(vp_x, vp_y, vp_w, vp_h)

    // Anchor: in-viewport, corner/edge, offscreen, or zero-area point
    let an_x = vp_x + rng.next_range_int(-1200, 9200).to_double() * 0.25
    let an_y = vp_y + rng.next_range_int(-1200, 7200).to_double() * 0.25
    let an_w = if rng.next_int(8) == 0 {
      0.0
    } else {
      rng.next_range_int(0, 1200).to_double() * 0.25
    }
    let an_h = if rng.next_int(8) == 0 {
      0.0
    } else {
      rng.next_range_int(0, 1000).to_double() * 0.25
    }
    let anchor = @overlay.OverlayRect::new(an_x, an_y, an_w, an_h)

    // Overlay size: 0, normal, or larger than viewport
    let ov_w = if rng.next_int(15) == 0 {
      0.0
    } else {
      rng.next_range_int(0, 10000).to_double() * 0.25
    }
    let ov_h = if rng.next_int(15) == 0 {
      0.0
    } else {
      rng.next_range_int(0, 8000).to_double() * 0.25
    }
    let overlay_size = @overlay.OverlaySize::new(ov_w, ov_h)

    // Asymmetric padding including occasional excessive padding
    let pad_scale = if rng.next_int(10) == 0 { 6000 } else { 400 }
    let pad = @overlay.OverlayEdges::new(
      top=rng.next_range_int(0, pad_scale).to_double() * 0.25,
      right=rng.next_range_int(0, pad_scale).to_double() * 0.25,
      bottom=rng.next_range_int(0, pad_scale).to_double() * 0.25,
      left=rng.next_range_int(0, pad_scale).to_double() * 0.25,
    )

    let main_offset = rng.next_range_int(-200, 400).to_double() * 0.25
    let cross_offset = rng.next_range_int(-400, 400).to_double() * 0.25
    let arrow_padding = rng.next_range_int(0, 600).to_double() * 0.25
    let placement = placements[exact_count % 12]
    let flip = policies[exact_count / 12 % 4]

    let fit_policies : Array[@overlay.MainAxisFitPolicy] = [
      @overlay.MainAxisFitPolicy::Shift,
      @overlay.MainAxisFitPolicy::ShrinkToAvailable,
    ]

    let (sx_min, sx_max, sx_len) = expected_safe_bounds_1d(
      vp.min_x(),
      vp.max_x(),
      vp.width(),
      pad.left(),
      pad.right(),
    )
    let (sy_min, sy_max, sy_len) = expected_safe_bounds_1d(
      vp.min_y(),
      vp.max_y(),
      vp.height(),
      pad.top(),
      pad.bottom(),
    )

    for fit in fit_policies {
      let res = match fit {
        @overlay.MainAxisFitPolicy::Shift =>
          // Verify default parameter equals Shift
          @overlay.compute_overlay_layout(
            anchor,
            overlay_size,
            vp,
            placement~,
            main_offset~,
            cross_offset~,
            viewport_padding=pad,
            flip~,
            arrow_padding~,
          )
        @overlay.MainAxisFitPolicy::ShrinkToAvailable =>
          @overlay.compute_overlay_layout(
            anchor,
            overlay_size,
            vp,
            placement~,
            main_offset~,
            cross_offset~,
            viewport_padding=pad,
            flip~,
            arrow_padding~,
            main_axis_fit=fit,
          )
      }

      // 1. Cleanliness, reflexivity, and policy/placement consistency
      assert_result_clean(res, fit~)
      assert_placement_and_policy_invariants(placement, flip, res)

      // 2. Independent safe-bounds & containment verification (exact!)
      assert_true(res.rect.min_x() >= sx_min)
      assert_true(res.rect.max_x() <= sx_max)
      assert_true(res.rect.min_y() >= sy_min)
      assert_true(res.rect.max_y() <= sy_max)

      // 3. Independent main-axis availability, flip decision, max_size, and rect size oracle
      if placement.is_vertical_main() {
        let avail_bot = clamp_double(
          sy_max - (anchor.max_y() + main_offset),
          0.0,
          sy_len,
        )
        let avail_top = clamp_double(
          anchor.min_y() - main_offset - sy_min,
          0.0,
          sy_len,
        )
        let (avail_pref, avail_opp) = if is_positive_side(placement) {
          (avail_bot, avail_top)
        } else {
          (avail_top, avail_bot)
        }
        let want_flip = flip.allows_main() &&
          avail_pref < ov_h &&
          avail_opp > avail_pref
        assert_eq(res.flipped_main, want_flip)
        let avail_chosen = if want_flip { avail_opp } else { avail_pref }
        assert_eq(res.max_size, @overlay.OverlaySize::new(sx_len, avail_chosen))
        assert_eq(res.rect.width(), min_double(ov_w, sx_len))
        match fit {
          @overlay.MainAxisFitPolicy::Shift => {
            assert_eq(res.rect.height(), min_double(ov_h, sy_len))
            if ov_h > sy_len {
              assert_eq(res.y, sy_min)
            }
          }
          @overlay.MainAxisFitPolicy::ShrinkToAvailable =>
            assert_eq(res.rect.height(), min_double(ov_h, avail_chosen))
        }
      } else {
        let avail_right = clamp_double(
          sx_max - (anchor.max_x() + main_offset),
          0.0,
          sx_len,
        )
        let avail_left = clamp_double(
          anchor.min_x() - main_offset - sx_min,
          0.0,
          sx_len,
        )
        let (avail_pref, avail_opp) = if is_positive_side(placement) {
          (avail_right, avail_left)
        } else {
          (avail_left, avail_right)
        }
        let want_flip = flip.allows_main() &&
          avail_pref < ov_w &&
          avail_opp > avail_pref
        assert_eq(res.flipped_main, want_flip)
        let avail_chosen = if want_flip { avail_opp } else { avail_pref }
        assert_eq(res.max_size, @overlay.OverlaySize::new(avail_chosen, sy_len))
        match fit {
          @overlay.MainAxisFitPolicy::Shift => {
            assert_eq(res.rect.width(), min_double(ov_w, sx_len))
            if ov_w > sx_len {
              assert_eq(res.x, sx_min)
            }
          }
          @overlay.MainAxisFitPolicy::ShrinkToAvailable =>
            assert_eq(res.rect.width(), min_double(ov_w, avail_chosen))
        }
        assert_eq(res.rect.height(), min_double(ov_h, sy_len))
      }

      // 4. Exact zero-epsilon arrow overlap projection invariant (+ inner padding check when disjoint)
      assert_arrow_invariant(anchor, res)
      if !res.arrow_in_overlap {
        let out_cross = if res.resolved_placement.is_vertical_main() {
          res.rect.width()
        } else {
          res.rect.height()
        }
        let half = out_cross * 0.5
        let inner_lo = min_double(arrow_padding, half)
        let inner_hi = max_double(out_cross - arrow_padding, half)
        assert_true(res.arrow_offset >= inner_lo)
        assert_true(res.arrow_offset <= inner_hi)
      }

      // 4b. Clamped flags must reflect clamping/shifting whenever requested size exceeds max_size
      if ov_w > res.max_size.width() {
        assert_true(res.clamped_x)
      }
      if ov_h > res.max_size.height() {
        assert_true(res.clamped_y)
      }

      // 5. Translation invariance into negative monitor space (when non-excessive exact padding)
      if pad.left() + pad.right() <= vp_w && pad.top() + pad.bottom() <= vp_h {
        let shifted_vp = @overlay.OverlayRect::new(
          vp_x + shift_x,
          vp_y + shift_y,
          vp_w,
          vp_h,
        )
        let shifted_anchor = @overlay.OverlayRect::new(
          an_x + shift_x,
          an_y + shift_y,
          an_w,
          an_h,
        )
        let res_shifted = @overlay.compute_overlay_layout(
          shifted_anchor,
          overlay_size,
          shifted_vp,
          placement~,
          main_offset~,
          cross_offset~,
          viewport_padding=pad,
          flip~,
          arrow_padding~,
          main_axis_fit=fit,
        )
        assert_eq(res_shifted.resolved_placement, res.resolved_placement)
        assert_eq(res_shifted.flipped_main, res.flipped_main)
        assert_eq(res_shifted.flipped_cross, res.flipped_cross)
        assert_eq(res_shifted.clamped_x, res.clamped_x)
        assert_eq(res_shifted.clamped_y, res.clamped_y)
        assert_eq(res_shifted.max_size, res.max_size)
        assert_eq(res_shifted.rect.size(), res.rect.size())
        assert_eq(res_shifted.x, res.x + shift_x)
        assert_eq(res_shifted.y, res.y + shift_y)
        assert_eq(res_shifted.arrow_offset, res.arrow_offset)
        assert_eq(res_shifted.arrow_in_overlap, res.arrow_in_overlap)
      }
    }

    exact_count += 1
  }
  assert_eq(exact_count, 2000)

  // Part B: 1,000 non-dyadic fractional scenarios (0.1 / 0.3 / 0.7 decimal coordinates)
  // Stressing IEEE-754 rounding safety on arrow_offset exact bounds and safe clamping.
  let mut frac_count = 0
  while frac_count < 1000 {
    let vp_x = rng.next_range_int(-25000, 15000).to_double() * 0.1
    let vp_y = rng.next_range_int(-20000, 12000).to_double() * 0.1
    let vp_w = rng.next_range_int(0, 20000).to_double() * 0.1
    let vp_h = rng.next_range_int(0, 15000).to_double() * 0.1
    let vp = @overlay.OverlayRect::new(vp_x, vp_y, vp_w, vp_h)

    let an_x = vp_x + rng.next_range_int(-3000, 23000).to_double() * 0.1
    let an_y = vp_y + rng.next_range_int(-3000, 18000).to_double() * 0.1
    let an_w = rng.next_range_int(0, 3000).to_double() * 0.1
    let an_h = rng.next_range_int(0, 2500).to_double() * 0.1
    let anchor = @overlay.OverlayRect::new(an_x, an_y, an_w, an_h)

    let ov_w = rng.next_range_int(0, 18000).to_double() * 0.1
    let ov_h = rng.next_range_int(0, 14000).to_double() * 0.1
    let overlay_size = @overlay.OverlaySize::new(ov_w, ov_h)

    let pad = @overlay.OverlayEdges::new(
      top=rng.next_range_int(0, 2000).to_double() * 0.1,
      right=rng.next_range_int(0, 2000).to_double() * 0.1,
      bottom=rng.next_range_int(0, 2000).to_double() * 0.1,
      left=rng.next_range_int(0, 2000).to_double() * 0.1,
    )
    let main_offset = rng.next_range_int(-500, 800).to_double() * 0.1
    let cross_offset = rng.next_range_int(-800, 800).to_double() * 0.1
    let arrow_padding = rng.next_range_int(0, 1500).to_double() * 0.1
    let placement = placements[rng.next_int(12)]
    let flip = policies[rng.next_int(4)]

    let (sx_min, sx_max, sx_len) = expected_safe_bounds_1d(
      vp.min_x(),
      vp.max_x(),
      vp.width(),
      pad.left(),
      pad.right(),
    )
    let (sy_min, sy_max, sy_len) = expected_safe_bounds_1d(
      vp.min_y(),
      vp.max_y(),
      vp.height(),
      pad.top(),
      pad.bottom(),
    )
    for
      fit in [
        @overlay.MainAxisFitPolicy::Shift,
        @overlay.MainAxisFitPolicy::ShrinkToAvailable,
      ] {
      let res = @overlay.compute_overlay_layout(
        anchor,
        overlay_size,
        vp,
        placement~,
        main_offset~,
        cross_offset~,
        viewport_padding=pad,
        flip~,
        arrow_padding~,
        main_axis_fit=fit,
      )
      assert_result_clean(res, fit~)
      assert_placement_and_policy_invariants(placement, flip, res)
      match fit {
        @overlay.MainAxisFitPolicy::Shift => {
          assert_eq(res.rect.width(), min_double(ov_w, sx_len))
          assert_eq(res.rect.height(), min_double(ov_h, sy_len))
          if ov_w > sx_len {
            assert_eq(res.x, sx_min)
          }
          if ov_h > sy_len {
            assert_eq(res.y, sy_min)
          }
        }
        @overlay.MainAxisFitPolicy::ShrinkToAvailable => {
          assert_eq(res.rect.width(), min_double(ov_w, res.max_size.width()))
          assert_eq(res.rect.height(), min_double(ov_h, res.max_size.height()))
        }
      }

      assert_true(res.rect.min_x() >= sx_min)
      assert_true(res.rect.min_y() >= sy_min)
      assert_true(res.rect.max_x() <= sx_max + 1.0e-9)
      assert_true(res.rect.max_y() <= sy_max + 1.0e-9)

      // Arrow overlap projection invariant remains STRICT (zero epsilon!) even on non-dyadic decimals
      assert_arrow_invariant(anchor, res)
    }

    frac_count += 1
  }
  assert_eq(frac_count, 1000)
}

///|
test "REQ-05: exhaustive adversarial extreme floats across all constructors, accessors, and solvers" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  let sub_pos = 5.0e-324
  let sub_neg = -5.0e-324
  let max_sub = 2.225073858507201e-308
  let max_dbl = 1.7976931348623157e308
  let ulp_max = 1.9958403095347198e292

  let extreme_vals : Array[Double] = [
    nan,
    pos_inf,
    neg_inf,
    -0.0,
    0.0,
    -1.0,
    sub_pos,
    sub_neg,
    max_sub,
    -1.0e16,
    1.0e16,
    0.5 * ulp_max,
    1.0 * ulp_max,
    1.5 * ulp_max,
    -1.0e308,
    1.0e308,
    -max_dbl,
    max_dbl,
  ]

  // 1. Every constructor and accessor on all extreme values
  for v in extreme_vals {
    let sf = @overlay.sanitize_finite(v)
    assert_true(is_clean_finite(sf))
    let sf_fb = @overlay.sanitize_finite(v, fallback=v)
    assert_true(is_clean_finite(sf_fb))
    let sn = @overlay.sanitize_non_negative(v)
    assert_true(is_clean_finite(sn))
    assert_true(sn >= 0.0)

    let sz = @overlay.OverlaySize::new(v, v)
    assert_eq(sz, sz)
    assert_true(is_clean_finite(sz.width()))
    assert_true(is_clean_finite(sz.height()))
    assert_true(sz.width() >= 0.0)
    assert_true(sz.height() >= 0.0)

    let ed_all = @overlay.OverlayEdges::all(v)
    assert_eq(ed_all, ed_all)
    assert_true(is_clean_finite(ed_all.horizontal()))
    assert_true(is_clean_finite(ed_all.vertical()))

    let ed_sym = @overlay.OverlayEdges::symmetric(horizontal=v, vertical=v)
    assert_eq(ed_sym, ed_sym)
    assert_true(is_clean_finite(ed_sym.horizontal()))
    assert_true(is_clean_finite(ed_sym.vertical()))

    let rect = @overlay.OverlayRect::new(v, v, v, v)
    assert_eq(rect, rect)
    assert_true(is_clean_finite(rect.x()))
    assert_true(is_clean_finite(rect.y()))
    assert_true(is_clean_finite(rect.width()))
    assert_true(is_clean_finite(rect.height()))
    assert_true(is_clean_finite(rect.max_x()))
    assert_true(is_clean_finite(rect.max_y()))
    assert_true(is_clean_finite(rect.center_x()))
    assert_true(is_clean_finite(rect.center_y()))

    let pt = @overlay.OverlayRect::from_point(v, v)
    assert_eq(pt, pt)
    assert_true(is_clean_finite(pt.min_x()))
    assert_true(is_clean_finite(pt.max_x()))
    assert_true(is_clean_finite(pt.center_x()))
    assert_true(is_clean_finite(pt.center_y()))

    let os = @overlay.OverlayRect::from_origin_size(v, v, sz)
    assert_eq(os, os)
    assert_true(is_clean_finite(os.max_x()))
    assert_true(is_clean_finite(os.max_y()))
  }

  // 2. Adversarial solver matrix across extreme viewports, anchors, sizes, paddings, offsets, all 12 placements, all 4 policies
  let adv_viewports : Array[@overlay.OverlayRect] = [
    @overlay.OverlayRect::new(-1.0e16, -1.0e16, 2000.0, 1000.0),
    @overlay.OverlayRect::new(1.0e16, 1.0e16, 2000.0, 1000.0),
    @overlay.OverlayRect::new(-1.0e308, -1.0e308, max_dbl, max_dbl),
    @overlay.OverlayRect::new(1.5 * ulp_max, 1.5 * ulp_max, max_dbl, max_dbl),
    @overlay.OverlayRect::new(-sub_pos, -sub_pos, sub_pos, sub_pos),
    @overlay.OverlayRect::new(nan, pos_inf, neg_inf, -100.0),
  ]
  let adv_anchors : Array[@overlay.OverlayRect] = [
    @overlay.OverlayRect::new(-max_dbl, max_dbl, max_dbl, max_dbl),
    @overlay.OverlayRect::new(max_dbl, -max_dbl, max_dbl, max_dbl),
    @overlay.OverlayRect::new(-1.0e16 + 500.0, -1.0e16 + 500.0, 100.0, 50.0),
    @overlay.OverlayRect::from_point(sub_neg, sub_pos),
    @overlay.OverlayRect::new(nan, -0.0, pos_inf, -5.0),
  ]
  let adv_sizes : Array[@overlay.OverlaySize] = [
    @overlay.OverlaySize::new(max_dbl, max_dbl),
    @overlay.OverlaySize::new(sub_pos, sub_pos),
    @overlay.OverlaySize::new(nan, neg_inf),
  ]
  let adv_pads : Array[@overlay.OverlayEdges] = [
    @overlay.OverlayEdges::all(max_dbl),
    @overlay.OverlayEdges::new(
      top=1.0e308,
      right=sub_pos,
      bottom=nan,
      left=pos_inf,
    ),
    @overlay.OverlayEdges::zero(),
  ]
  let adv_offsets : Array[(Double, Double, Double)] = [
    (max_dbl, -max_dbl, max_dbl),
    (-max_dbl, max_dbl, sub_pos),
    (nan, pos_inf, neg_inf),
    (-0.0, -0.0, -0.0),
  ]
  let policies : Array[@overlay.FlipAxisPolicy] = [
    @overlay.FlipAxisPolicy::None,
    @overlay.FlipAxisPolicy::MainOnly,
    @overlay.FlipAxisPolicy::CrossOnly,
    @overlay.FlipAxisPolicy::Both,
  ]

  let mut adv_count = 0
  for vp in adv_viewports {
    for anchor in adv_anchors {
      let sz = adv_sizes[adv_count % adv_sizes.length()]
      let pad = adv_pads[adv_count % adv_pads.length()]
      let (mo, co, ap) = adv_offsets[adv_count % adv_offsets.length()]
      let policy = policies[adv_count % policies.length()]
      for placement in @overlay.OverlayPlacement::all() {
        for
          fit in [
            @overlay.MainAxisFitPolicy::Shift,
            @overlay.MainAxisFitPolicy::ShrinkToAvailable,
          ] {
          let res = @overlay.compute_overlay_layout(
            anchor,
            sz,
            vp,
            placement~,
            main_offset=mo,
            cross_offset=co,
            viewport_padding=pad,
            flip=policy,
            arrow_padding=ap,
            main_axis_fit=fit,
          )
          assert_result_clean(res, fit~)
          assert_placement_and_policy_invariants(placement, policy, res)
          assert_arrow_invariant(anchor, res)
          adv_count += 1
        }
      }
    }
  }
  assert_eq(adv_count, 720)

  // Also test compute_overlay_layout_for_point with NaN / ±Inf / -0.0 / ±max_dbl under both policies
  for v in [nan, pos_inf, neg_inf, -0.0, sub_neg, max_dbl, -max_dbl] {
    for
      fit in [
        @overlay.MainAxisFitPolicy::Shift,
        @overlay.MainAxisFitPolicy::ShrinkToAvailable,
      ] {
      let r_pt = @overlay.compute_overlay_layout_for_point(
        v,
        v,
        @overlay.OverlaySize::new(max_dbl, nan),
        @overlay.OverlayRect::new(-1.0e308, -1.0e308, max_dbl, max_dbl),
        main_offset=v,
        cross_offset=v,
        viewport_padding=@overlay.OverlayEdges::all(v),
        arrow_padding=v,
        main_axis_fit=fit,
      )
      assert_result_clean(r_pt, fit~)
    }
  }
}

///|
test "REQ-4: default Shift preserves full size when flush at all 4 viewport edges vs ShrinkToAvailable clipping" {
  let vp = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  let pad = @overlay.OverlayEdges::new(
    top=20.0,
    right=16.0,
    bottom=24.0,
    left=12.0,
  )
  // Safe bounds: X in [12, 784] (len 772), Y in [20, 576] (len 556)
  let overlay = @overlay.OverlaySize::new(200.0, 150.0)

  // 1. Flush bottom edge: avail_bottom == 0.0
  let bottom_flush = @overlay.OverlayRect::new(300.0, 536.0, 80.0, 40.0)
  let r_bot_default = @overlay.compute_overlay_layout(
    bottom_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
  )
  let r_bot_shift = @overlay.compute_overlay_layout(
    bottom_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::Shift,
  )
  assert_eq(r_bot_default, r_bot_shift)
  assert_result_clean(r_bot_default)
  assert_eq(r_bot_default.max_size, @overlay.OverlaySize::new(772.0, 0.0))
  assert_eq(
    r_bot_default.rect,
    @overlay.OverlayRect::new(300.0, 426.0, 200.0, 150.0),
  )
  assert_true(r_bot_default.clamped_y)
  assert_false(r_bot_default.clamped_x)
  assert_arrow_invariant(bottom_flush, r_bot_default)

  let r_bot_shrink = @overlay.compute_overlay_layout(
    bottom_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    r_bot_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(r_bot_shrink.max_size, @overlay.OverlaySize::new(772.0, 0.0))
  assert_eq(
    r_bot_shrink.rect,
    @overlay.OverlayRect::new(300.0, 576.0, 200.0, 0.0),
  )
  assert_true(r_bot_shrink.clamped_y)

  // 2. Flush top edge: avail_top == 0.0
  let top_flush = @overlay.OverlayRect::new(300.0, 20.0, 80.0, 40.0)
  let r_top_shift = @overlay.compute_overlay_layout(
    top_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::TopCenter,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
  )
  assert_result_clean(r_top_shift)
  assert_eq(r_top_shift.max_size, @overlay.OverlaySize::new(772.0, 0.0))
  assert_eq(
    r_top_shift.rect,
    @overlay.OverlayRect::new(240.0, 20.0, 200.0, 150.0),
  )
  assert_true(r_top_shift.clamped_y)

  let r_top_shrink = @overlay.compute_overlay_layout(
    top_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::TopCenter,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    r_top_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(
    r_top_shrink.rect,
    @overlay.OverlayRect::new(240.0, 20.0, 200.0, 0.0),
  )

  // 3. Flush right edge: avail_right == 0.0
  let right_flush = @overlay.OverlayRect::new(724.0, 250.0, 60.0, 40.0)
  let r_right_shift = @overlay.compute_overlay_layout(
    right_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::RightStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
  )
  assert_result_clean(r_right_shift)
  assert_eq(r_right_shift.max_size, @overlay.OverlaySize::new(0.0, 556.0))
  assert_eq(
    r_right_shift.rect,
    @overlay.OverlayRect::new(584.0, 250.0, 200.0, 150.0),
  )
  assert_true(r_right_shift.clamped_x)

  let r_right_shrink = @overlay.compute_overlay_layout(
    right_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::RightStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    r_right_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(
    r_right_shrink.rect,
    @overlay.OverlayRect::new(784.0, 250.0, 0.0, 150.0),
  )

  // 4. Flush left edge: avail_left == 0.0
  let left_flush = @overlay.OverlayRect::new(12.0, 250.0, 60.0, 40.0)
  let r_left_shift = @overlay.compute_overlay_layout(
    left_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::LeftEnd,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
  )
  assert_result_clean(r_left_shift)
  assert_eq(r_left_shift.max_size, @overlay.OverlaySize::new(0.0, 556.0))
  assert_eq(
    r_left_shift.rect,
    @overlay.OverlayRect::new(12.0, 140.0, 200.0, 150.0),
  )
  assert_true(r_left_shift.clamped_x)

  let r_left_shrink = @overlay.compute_overlay_layout(
    left_flush,
    overlay,
    vp,
    placement=@overlay.OverlayPlacement::LeftEnd,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    r_left_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(
    r_left_shrink.rect,
    @overlay.OverlayRect::new(12.0, 140.0, 0.0, 150.0),
  )

  // 5. Oversized overlay (req > safe_main.len) clamps to safe_main.len and aligns to safe_main.min
  let oversized = @overlay.OverlaySize::new(1200.0, 900.0)
  let mid = @overlay.OverlayRect::new(300.0, 250.0, 80.0, 40.0)
  let r_over_v = @overlay.compute_overlay_layout(
    mid,
    oversized,
    vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
  )
  assert_result_clean(r_over_v)
  assert_eq(r_over_v.rect, @overlay.OverlayRect::new(12.0, 20.0, 772.0, 556.0))
  // bottom avail = 576 - 290 = 286, top avail = 250 - 20 = 230 -> stays BottomStart, max_size.h = 286
  assert_eq(r_over_v.resolved_placement, @overlay.OverlayPlacement::BottomStart)
  assert_eq(r_over_v.max_size, @overlay.OverlaySize::new(772.0, 286.0))
  assert_true(r_over_v.clamped_x)
  assert_true(r_over_v.clamped_y)

  let r_over_h = @overlay.compute_overlay_layout(
    mid,
    oversized,
    vp,
    placement=@overlay.OverlayPlacement::LeftStart,
    viewport_padding=pad,
  )
  assert_result_clean(r_over_h)
  assert_eq(r_over_h.rect, @overlay.OverlayRect::new(12.0, 20.0, 772.0, 556.0))
  // left avail = 300 - 12 = 288, right avail = 784 - 380 = 404 -> flips to RightStart, max_size.w = 404
  assert_eq(r_over_h.resolved_placement, @overlay.OverlayPlacement::RightStart)
  assert_true(r_over_h.flipped_main)
  assert_eq(r_over_h.max_size, @overlay.OverlaySize::new(404.0, 556.0))
  assert_true(r_over_h.clamped_x)
  assert_true(r_over_h.clamped_y)

  // 6. compute_overlay_layout_for_point parity for both Shift (default) and ShrinkToAvailable on negative monitor
  let neg_vp = @overlay.OverlayRect::new(-1920.0, -1080.0, 1920.0, 1080.0)
  // Point flush at bottom-right safe edge of negative monitor: (-16, -24)
  let r_pt_shift = @overlay.compute_overlay_layout_for_point(
    -16.0,
    -24.0,
    overlay,
    neg_vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
  )
  let r_pt_shift_explicit = @overlay.compute_overlay_layout_for_point(
    -16.0,
    -24.0,
    overlay,
    neg_vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::Shift,
  )
  assert_eq(r_pt_shift, r_pt_shift_explicit)
  assert_result_clean(r_pt_shift)
  assert_eq(r_pt_shift.max_size, @overlay.OverlaySize::new(1892.0, 0.0))
  assert_eq(
    r_pt_shift.rect,
    @overlay.OverlayRect::new(-216.0, -174.0, 200.0, 150.0),
  )
  assert_true(r_pt_shift.clamped_x)
  assert_true(r_pt_shift.clamped_y)

  let r_pt_shrink = @overlay.compute_overlay_layout_for_point(
    -16.0,
    -24.0,
    overlay,
    neg_vp,
    placement=@overlay.OverlayPlacement::BottomStart,
    viewport_padding=pad,
    flip=@overlay.FlipAxisPolicy::None,
    main_axis_fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_result_clean(
    r_pt_shrink,
    fit=@overlay.MainAxisFitPolicy::ShrinkToAvailable,
  )
  assert_eq(r_pt_shrink.max_size, @overlay.OverlaySize::new(1892.0, 0.0))
  assert_eq(
    r_pt_shrink.rect,
    @overlay.OverlayRect::new(-216.0, -24.0, 200.0, 0.0),
  )
}

///|
test "REQ-4: exhaustive 12 placements x 4 FlipAxisPolicy x 2 MainAxisFitPolicy matrix across positive & negative multi-monitor viewports" {
  let pad = @overlay.OverlayEdges::new(
    top=24.0,
    right=16.0,
    bottom=32.0,
    left=20.0,
  )
  let pos_vp = @overlay.OverlayRect::new(0.0, 0.0, 800.0, 600.0)
  // Safe pos_vp: X in [20, 784] (len 764), Y in [24, 568] (len 544)
  let shift_x = -2560.0
  let shift_y = -1440.0
  let neg_vp = @overlay.OverlayRect::new(shift_x, shift_y, 800.0, 600.0)
  let flip_policies : Array[@overlay.FlipAxisPolicy] = [
    @overlay.FlipAxisPolicy::None,
    @overlay.FlipAxisPolicy::MainOnly,
    @overlay.FlipAxisPolicy::CrossOnly,
    @overlay.FlipAxisPolicy::Both,
  ]
  let fit_policies : Array[@overlay.MainAxisFitPolicy] = [
    @overlay.MainAxisFitPolicy::Shift,
    @overlay.MainAxisFitPolicy::ShrinkToAvailable,
  ]
  let anchors : Array[(Double, Double, Double, Double)] = [
    (20.0, 24.0, 40.0, 30.0), // flush top-left
    (744.0, 538.0, 40.0, 30.0), // flush bottom-right
    (360.0, 280.0, 80.0, 40.0), // center
    (744.0, 24.0, 40.0, 30.0), // flush top-right
    (20.0, 538.0, 40.0, 30.0), // flush bottom-left
  ]
  let sizes : Array[@overlay.OverlaySize] = [
    @overlay.OverlaySize::new(220.0, 160.0), // fits safe viewport, overflows flush edges
    @overlay.OverlaySize::new(900.0, 700.0), // exceeds safe viewport on both axes
  ]

  let mut total = 0
  for a in anchors {
    let (ax, ay, aw, ah) = a
    let pos_anchor = @overlay.OverlayRect::new(ax, ay, aw, ah)
    let neg_anchor = @overlay.OverlayRect::new(
      ax + shift_x,
      ay + shift_y,
      aw,
      ah,
    )
    for sz in sizes {
      for placement in @overlay.OverlayPlacement::all() {
        for flip in flip_policies {
          let mut prev_max : @overlay.OverlaySize? = None
          let mut prev_resolved : @overlay.OverlayPlacement? = None
          for fit in fit_policies {
            let r_pos = @overlay.compute_overlay_layout(
              pos_anchor,
              sz,
              pos_vp,
              placement~,
              main_offset=6.0,
              viewport_padding=pad,
              flip~,
              arrow_padding=12.0,
              main_axis_fit=fit,
            )
            assert_result_clean(r_pos, fit~)
            assert_placement_and_policy_invariants(placement, flip, r_pos)
            assert_arrow_invariant(pos_anchor, r_pos)
            assert_true(r_pos.rect.min_x() >= 20.0)
            assert_true(r_pos.rect.max_x() <= 784.0)
            assert_true(r_pos.rect.min_y() >= 24.0)
            assert_true(r_pos.rect.max_y() <= 568.0)

            // max_size and resolved_placement must be invariant across Shift vs ShrinkToAvailable
            match prev_max {
              Some(m) => assert_eq(r_pos.max_size, m)
              None => prev_max = Some(r_pos.max_size)
            }
            match prev_resolved {
              Some(p) => assert_eq(r_pos.resolved_placement, p)
              None => prev_resolved = Some(r_pos.resolved_placement)
            }

            match fit {
              @overlay.MainAxisFitPolicy::Shift => {
                assert_eq(r_pos.rect.width(), min_double(sz.width(), 764.0))
                assert_eq(r_pos.rect.height(), min_double(sz.height(), 544.0))
                if sz.width() > 764.0 {
                  assert_eq(r_pos.x, 20.0)
                }
                if sz.height() > 544.0 {
                  assert_eq(r_pos.y, 24.0)
                }
              }
              @overlay.MainAxisFitPolicy::ShrinkToAvailable => {
                assert_eq(
                  r_pos.rect.width(),
                  min_double(sz.width(), r_pos.max_size.width()),
                )
                assert_eq(
                  r_pos.rect.height(),
                  min_double(sz.height(), r_pos.max_size.height()),
                )
              }
            }

            // Exact translation invariance on negative multi-monitor viewport
            let r_neg = @overlay.compute_overlay_layout(
              neg_anchor,
              sz,
              neg_vp,
              placement~,
              main_offset=6.0,
              viewport_padding=pad,
              flip~,
              arrow_padding=12.0,
              main_axis_fit=fit,
            )
            assert_result_clean(r_neg, fit~)
            assert_eq(r_neg.resolved_placement, r_pos.resolved_placement)
            assert_eq(r_neg.flipped_main, r_pos.flipped_main)
            assert_eq(r_neg.flipped_cross, r_pos.flipped_cross)
            assert_eq(r_neg.clamped_x, r_pos.clamped_x)
            assert_eq(r_neg.clamped_y, r_pos.clamped_y)
            assert_eq(r_neg.max_size, r_pos.max_size)
            assert_eq(r_neg.rect.size(), r_pos.rect.size())
            assert_eq(r_neg.x, r_pos.x + shift_x)
            assert_eq(r_neg.y, r_pos.y + shift_y)
            assert_eq(r_neg.arrow_offset, r_pos.arrow_offset)
            assert_eq(r_neg.arrow_in_overlap, r_pos.arrow_in_overlap)
            assert_arrow_invariant(neg_anchor, r_neg)

            total += 2
          }
        }
      }
    }
  }
  // 5 anchors * 2 sizes * 12 placements * 4 flips * 2 fits * 2 monitors = 1920
  assert_eq(total, 1920)
}
