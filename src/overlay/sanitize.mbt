///|
const MAX_FINITE_DOUBLE : Double = 1.7976931348623157e308

///|
fn normalize_zero(value : Double) -> Double {
  if value == 0.0 {
    0.0
  } else {
    value
  }
}

///|
/// Sanitizes a logical coordinate or signed offset to a finite `Double`.
///
/// If `value` is `NaN` or `±Infinity`, returns `fallback` sanitized with the
/// same rule (falling back to `+0.0` if `fallback` is also non-finite).
/// Normalizes `-0.0` to `+0.0`.
pub fn sanitize_finite(value : Double, fallback~ : Double = 0.0) -> Double {
  if value.is_nan() || value.is_inf() {
    if fallback.is_nan() || fallback.is_inf() || fallback == 0.0 {
      0.0
    } else {
      fallback
    }
  } else {
    normalize_zero(value)
  }
}

///|
/// Sanitizes a logical size, padding, or non-negative offset to a finite
/// non-negative `Double`.
///
/// `NaN`, `±Infinity`, negative values, and `-0.0` are normalized
/// deterministically to `+0.0`.
pub fn sanitize_non_negative(value : Double) -> Double {
  if value.is_nan() || value.is_inf() || value <= 0.0 {
    0.0
  } else {
    value
  }
}

///|
/// Clamps a `Double` (which may be finite or `±Infinity`, never `NaN` in
/// valid calls) into `[lo, hi]` where `lo <= hi` are finite.
fn clamp_finite(value : Double, lo : Double, hi : Double) -> Double {
  let upper = if hi < lo { lo } else { hi }
  if value.is_nan() || value <= lo {
    normalize_zero(lo)
  } else if value >= upper {
    normalize_zero(upper)
  } else {
    normalize_zero(value)
  }
}

///|
/// Clamps a non-negative `span` so that `origin + span` remains finite
/// (prevents `+Infinity` when `origin > 0.0` and `origin + span` overflows).
fn clamp_finite_span(origin : Double, span : Double) -> Double {
  if origin > 0.0 && (origin + span).is_inf() {
    let mut w = MAX_FINITE_DOUBLE - origin
    if (origin + w).is_inf() {
      let gap = MAX_FINITE_DOUBLE - w
      w = if gap > 0.0 { w - gap } else { 0.0 }
      if (origin + w).is_inf() || w <= 0.0 {
        w = 0.0
      }
    }
    sanitize_non_negative(w)
  } else {
    span
  }
}

///|
/// Computes a finite saturated sum of two finite non-negative `Double` values.
fn saturating_add_non_negative(a : Double, b : Double) -> Double {
  let sum = a + b
  if sum.is_inf() {
    MAX_FINITE_DOUBLE
  } else {
    sanitize_non_negative(sum)
  }
}

///|
/// Computes `max(0.0, hi - lo)` saturated to `MAX_FINITE_DOUBLE` for finite
/// endpoints `lo` and `hi`.
fn finite_non_neg_diff(hi : Double, lo : Double) -> Double {
  if hi <= lo {
    0.0
  } else {
    let d = hi - lo
    if d.is_inf() {
      MAX_FINITE_DOUBLE
    } else {
      sanitize_non_negative(d)
    }
  }
}
