///|
/// Sanitizes a logical size or non-negative offset to a finite non-negative
/// `Double`. `NaN`, `±Infinity`, negative values, and `-0.0` are normalized
/// deterministically to `+0.0`.
pub fn sanitize_size(size : Double) -> Double {
  if size.is_nan() || size.is_inf() || size <= 0.0 {
    0.0
  } else {
    size
  }
}
