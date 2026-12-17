///|
priv struct SafeInterval {
  min : Double
  max : Double
  len : Double
}

///|
priv enum CrossAlign {
  Start
  Center
  End
}

///|
fn cross_align_of(placement : OverlayPlacement) -> CrossAlign {
  match placement {
    TopStart | BottomStart | LeftStart | RightStart => Start
    TopCenter | BottomCenter | LeftCenter | RightCenter => Center
    TopEnd | BottomEnd | LeftEnd | RightEnd => End
  }
}

///|
fn is_positive_main_side(placement : OverlayPlacement) -> Bool {
  match placement {
    BottomStart
    | BottomCenter
    | BottomEnd
    | RightStart
    | RightCenter
    | RightEnd => true
    TopStart | TopCenter | TopEnd | LeftStart | LeftCenter | LeftEnd => false
  }
}

///|
/// Computes the safe interval `[safe_min, safe_max]` inside `[vp_min, vp_max]`
/// after insetting by non-negative `pad_lo` and `pad_hi`.
///
/// Never references origin `0.0`, preserving arbitrary negative multi-monitor
/// coordinates. When `pad_lo + pad_hi > vp_len`, proportionally collapses the
/// safe interval to a zero-length point within `[vp_min, vp_max]`.
fn compute_safe_interval(
  vp_min : Double,
  vp_max : Double,
  vp_len : Double,
  pad_lo : Double,
  pad_hi : Double,
) -> SafeInterval {
  let pad_sum = pad_lo + pad_hi
  if !pad_sum.is_inf() && pad_sum <= vp_len {
    let safe_min = clamp_finite(vp_min + pad_lo, vp_min, vp_max)
    let safe_max = clamp_finite(vp_max - pad_hi, safe_min, vp_max)
    let diff = finite_non_neg_diff(safe_max, safe_min)
    let safe_len = if diff < vp_len { diff } else { vp_len }
    { min: safe_min, max: safe_max, len: sanitize_non_negative(safe_len) }
  } else {
    let ratio = if pad_sum.is_inf() {
      let half_lo = pad_lo * 0.5
      let half_hi = pad_hi * 0.5
      let denom = half_lo + half_hi
      if denom > 0.0 {
        clamp_finite(half_lo / denom, 0.0, 1.0)
      } else {
        0.5
      }
    } else if pad_sum > 0.0 {
      clamp_finite(pad_lo / pad_sum, 0.0, 1.0)
    } else {
      0.0
    }
    let collapsed = clamp_finite(vp_min + vp_len * ratio, vp_min, vp_max)
    { min: collapsed, max: collapsed, len: 0.0 }
  }
}

///|
/// Computes total 1D overflow of `[pos, pos + len]` outside `[lo, hi]`.
/// `pos` may be `±Infinity` (from extreme offset arithmetic); returns a
/// non-negative `Double` (possibly `+Infinity`, never `NaN`).
fn overflow_1d(pos : Double, len : Double, lo : Double, hi : Double) -> Double {
  let left_over = lo - pos
  let l = if left_over > 0.0 { left_over } else { 0.0 }
  let right_over = pos + len - hi
  let r = if right_over > 0.0 { right_over } else { 0.0 }
  l + r
}

///|
/// Selects cross-axis position and optional cross-axis flip for a resolved
/// main axis.
fn solve_cross_axis(
  align : CrossAlign,
  anchor_min : Double,
  anchor_max : Double,
  anchor_len : Double,
  out_len : Double,
  cross_off : Double,
  safe : SafeInterval,
  allows_cross_flip : Bool,
) -> (Double, Bool) {
  match align {
    Center => {
      let pref = anchor_min + (anchor_len - out_len) * 0.5 + cross_off
      (pref, false)
    }
    Start => {
      let pref = anchor_min + cross_off
      let alt = anchor_max - out_len - cross_off
      if allows_cross_flip {
        let over_pref = overflow_1d(pref, out_len, safe.min, safe.max)
        if over_pref > 0.0 &&
          overflow_1d(alt, out_len, safe.min, safe.max) < over_pref {
          (alt, true)
        } else {
          (pref, false)
        }
      } else {
        (pref, false)
      }
    }
    End => {
      let pref = anchor_max - out_len + cross_off
      let alt = anchor_min - cross_off
      if allows_cross_flip {
        let over_pref = overflow_1d(pref, out_len, safe.min, safe.max)
        if over_pref > 0.0 &&
          overflow_1d(alt, out_len, safe.min, safe.max) < over_pref {
          (alt, true)
        } else {
          (pref, false)
        }
      } else {
        (pref, false)
      }
    }
  }
}

///|
/// Computes the indicator arrow's cross-axis local offset relative to the
/// final overlay origin and reports whether the overlay and anchor share a
/// non-empty cross-axis overlap interval.
fn compute_arrow_offset(
  ov_min : Double,
  ov_max : Double,
  out_cross : Double,
  an_min : Double,
  an_max : Double,
  an_center : Double,
  arrow_padding : Double,
) -> (Double, Bool) {
  let pad = sanitize_non_negative(arrow_padding)
  let half = out_cross * 0.5
  let inner_lo = if pad < half { pad } else { half }
  let raw_inner_hi = out_cross - pad
  let inner_hi = if raw_inner_hi > half { raw_inner_hi } else { half }

  let ovl_min = if ov_min > an_min { ov_min } else { an_min }
  let ovl_max = if ov_max < an_max { ov_max } else { an_max }

  if ovl_min <= ovl_max {
    let local_lo = clamp_finite(ovl_min - ov_min, 0.0, out_cross)
    let local_hi = clamp_finite(ovl_max - ov_min, local_lo, out_cross)
    let target = clamp_finite(an_center - ov_min, local_lo, local_hi)
    let eff_lo = if local_lo > inner_lo { local_lo } else { inner_lo }
    let eff_hi = if local_hi < inner_hi { local_hi } else { inner_hi }
    let raw = if eff_lo <= eff_hi {
      clamp_finite(target, eff_lo, eff_hi)
    } else {
      clamp_finite(clamp_finite(target, inner_lo, inner_hi), local_lo, local_hi)
    }
    (clamp_finite(raw, local_lo, local_hi), true)
  } else {
    let raw = clamp_finite(an_center - ov_min, inner_lo, inner_hi)
    (clamp_finite(raw, 0.0, out_cross), false)
  }
}

///|
/// Resolves the output primary-axis size according to `main_axis_fit`.
///
/// - `Shift`: preserves full requested size up to `safe_len` (`min(req_main, safe_len)`).
/// - `ShrinkToAvailable`: clips to single-side space `avail_chosen` (`min(req_main, avail_chosen)`).
fn resolve_main_axis_size(
  req_main : Double,
  avail_chosen : Double,
  safe_len : Double,
  main_axis_fit : MainAxisFitPolicy,
) -> Double {
  let limit = match main_axis_fit {
    MainAxisFitPolicy::Shift => safe_len
    MainAxisFitPolicy::ShrinkToAvailable => avail_chosen
  }
  if req_main < limit {
    req_main
  } else {
    limit
  }
}

///|
/// Computes pure 12-placement anchored overlay geometry with primary/cross-axis
/// collision flipping, best-side max-space selection when both sides overflow,
/// configurable primary-axis fit (`Shift` default vs `ShrinkToAvailable`),
/// asymmetric safe-edge padding, negative multi-monitor viewport clamping, and
/// indicator arrow local offset calculation.
pub fn compute_overlay_layout(
  anchor : OverlayRect,
  overlay_size : OverlaySize,
  viewport : OverlayRect,
  placement~ : OverlayPlacement = OverlayPlacement::BottomStart,
  main_offset~ : Double = 0.0,
  cross_offset~ : Double = 0.0,
  viewport_padding~ : OverlayEdges = OverlayEdges::zero(),
  flip~ : FlipAxisPolicy = FlipAxisPolicy::Both,
  arrow_padding~ : Double = 0.0,
  main_axis_fit~ : MainAxisFitPolicy = MainAxisFitPolicy::Shift,
) -> OverlayLayoutResult {
  let safe_x = compute_safe_interval(
    viewport.min_x(),
    viewport.max_x(),
    viewport.width(),
    viewport_padding.left(),
    viewport_padding.right(),
  )
  let safe_y = compute_safe_interval(
    viewport.min_y(),
    viewport.max_y(),
    viewport.height(),
    viewport_padding.top(),
    viewport_padding.bottom(),
  )

  let main_off = sanitize_finite(main_offset)
  let cross_off = sanitize_finite(cross_offset)
  let req_w = overlay_size.width()
  let req_h = overlay_size.height()

  let mut resolved = placement
  let vertical_main = placement.is_vertical_main()

  let (
    max_size,
    out_w,
    out_h,
    chosen_x,
    chosen_y,
    flipped_main,
    flipped_cross,
  ) = if vertical_main {
    let ay = anchor.min_y()
    let ay_max = anchor.max_y()
    let avail_bottom = clamp_finite(
      safe_y.max - (ay_max + main_off),
      0.0,
      safe_y.len,
    )
    let avail_top = clamp_finite(
      ay - main_off - safe_y.min,
      0.0,
      safe_y.len,
    )
    let prefer_bottom = is_positive_main_side(placement)
    let (avail_pref, avail_opp) = if prefer_bottom {
      (avail_bottom, avail_top)
    } else {
      (avail_top, avail_bottom)
    }

    let did_flip_main = flip.allows_main() &&
      avail_pref < req_h &&
      avail_opp > avail_pref
    let avail_chosen = if did_flip_main {
      resolved = resolved.flip_main()
      avail_opp
    } else {
      avail_pref
    }

    let max_sz = OverlaySize::new(safe_x.len, avail_chosen)
    let w = if req_w < safe_x.len { req_w } else { safe_x.len }
    let h = resolve_main_axis_size(
      req_h, avail_chosen, safe_y.len, main_axis_fit,
    )

    let cy = if is_positive_main_side(resolved) {
      ay_max + main_off
    } else {
      ay - main_off - h
    }

    let (cx, did_flip_cross) = solve_cross_axis(
      cross_align_of(resolved),
      anchor.min_x(),
      anchor.max_x(),
      anchor.width(),
      w,
      cross_off,
      safe_x,
      flip.allows_cross(),
    )
    if did_flip_cross {
      resolved = resolved.flip_cross()
    }
    (max_sz, w, h, cx, cy, did_flip_main, did_flip_cross)
  } else {
    let ax = anchor.min_x()
    let ax_max = anchor.max_x()
    let avail_right = clamp_finite(
      safe_x.max - (ax_max + main_off),
      0.0,
      safe_x.len,
    )
    let avail_left = clamp_finite(
      ax - main_off - safe_x.min,
      0.0,
      safe_x.len,
    )
    let prefer_right = is_positive_main_side(placement)
    let (avail_pref, avail_opp) = if prefer_right {
      (avail_right, avail_left)
    } else {
      (avail_left, avail_right)
    }

    let did_flip_main = flip.allows_main() &&
      avail_pref < req_w &&
      avail_opp > avail_pref
    let avail_chosen = if did_flip_main {
      resolved = resolved.flip_main()
      avail_opp
    } else {
      avail_pref
    }

    let max_sz = OverlaySize::new(avail_chosen, safe_y.len)
    let w = resolve_main_axis_size(
      req_w, avail_chosen, safe_x.len, main_axis_fit,
    )
    let h = if req_h < safe_y.len { req_h } else { safe_y.len }

    let cx = if is_positive_main_side(resolved) {
      ax_max + main_off
    } else {
      ax - main_off - w
    }

    let (cy, did_flip_cross) = solve_cross_axis(
      cross_align_of(resolved),
      anchor.min_y(),
      anchor.max_y(),
      anchor.height(),
      h,
      cross_off,
      safe_y,
      flip.allows_cross(),
    )
    if did_flip_cross {
      resolved = resolved.flip_cross()
    }
    (max_sz, w, h, cx, cy, did_flip_main, did_flip_cross)
  }

  let clamp_hi_x = if out_w >= safe_x.len {
    safe_x.min
  } else {
    let raw_max_x = safe_x.max - out_w
    if raw_max_x > safe_x.min {
      raw_max_x
    } else {
      safe_x.min
    }
  }
  let final_x = clamp_finite(chosen_x, safe_x.min, clamp_hi_x)

  let clamp_hi_y = if out_h >= safe_y.len {
    safe_y.min
  } else {
    let raw_max_y = safe_y.max - out_h
    if raw_max_y > safe_y.min {
      raw_max_y
    } else {
      safe_y.min
    }
  }
  let final_y = clamp_finite(chosen_y, safe_y.min, clamp_hi_y)

  let clamped_x = final_x != chosen_x || out_w != req_w
  let clamped_y = final_y != chosen_y || out_h != req_h

  let rect = OverlayRect::new(final_x, final_y, out_w, out_h)

  let (arrow_offset, arrow_in_overlap) = if vertical_main {
    compute_arrow_offset(
      rect.min_x(),
      rect.max_x(),
      rect.width(),
      anchor.min_x(),
      anchor.max_x(),
      anchor.center_x(),
      arrow_padding,
    )
  } else {
    compute_arrow_offset(
      rect.min_y(),
      rect.max_y(),
      rect.height(),
      anchor.min_y(),
      anchor.max_y(),
      anchor.center_y(),
      arrow_padding,
    )
  }

  {
    resolved_placement: resolved,
    x: rect.x(),
    y: rect.y(),
    rect,
    max_size,
    flipped_main,
    flipped_cross,
    clamped_x,
    clamped_y,
    arrow_offset,
    arrow_in_overlap,
  }
}

///|
/// Convenience wrapper for zero-area point anchors (e.g. context menus) at
/// `(point_x, point_y)`.
pub fn compute_overlay_layout_for_point(
  point_x : Double,
  point_y : Double,
  overlay_size : OverlaySize,
  viewport : OverlayRect,
  placement~ : OverlayPlacement = OverlayPlacement::BottomStart,
  main_offset~ : Double = 0.0,
  cross_offset~ : Double = 0.0,
  viewport_padding~ : OverlayEdges = OverlayEdges::zero(),
  flip~ : FlipAxisPolicy = FlipAxisPolicy::Both,
  arrow_padding~ : Double = 0.0,
  main_axis_fit~ : MainAxisFitPolicy = MainAxisFitPolicy::Shift,
) -> OverlayLayoutResult {
  compute_overlay_layout(
    OverlayRect::from_point(point_x, point_y),
    overlay_size,
    viewport,
    placement~,
    main_offset~,
    cross_offset~,
    viewport_padding~,
    flip~,
    arrow_padding~,
    main_axis_fit~,
  )
}
