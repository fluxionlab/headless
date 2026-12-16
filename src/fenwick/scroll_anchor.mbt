///|
/// Clamps a scroll offset to `[0.0, max_s]` (where `max_s >= 0.0` is finite),
/// normalizing `NaN`, `-Infinity`, negatives, and `-0.0` to `+0.0`, and
/// `+Infinity` or values above `max_s` to `max_s`.
fn clamp_scroll_offset(value : Double, max_s : Double) -> Double {
  if value.is_nan() || value <= 0.0 {
    0.0
  } else if value >= max_s {
    max_s
  } else {
    value
  }
}

///|
/// Computes the adjusted scroll offset needed to keep an anchored item at the
/// same visual viewport position after insertions, deletions, or size changes
/// above the anchor.
///
/// Guarantees:
/// - Returns a finite non-negative `Double` in `[0.0, sanitize_size(max_scroll)]`
///   (never `NaN`, `±Infinity`, or `-0.0`).
/// - Returns `0.0` whenever `sanitize_size(max_scroll) <= 0.0`.
/// - If `anchor_old_offset` or `anchor_new_offset` is non-finite (`NaN` or
///   `±Infinity`), applies no delta and returns `current_scroll_offset`
///   sanitized and clamped to `[0.0, max_s]`.
/// - If `sanitize_size(current_scroll_offset) <= 0.0 && !preserve_at_top`,
///   stays pinned at `0.0`.
/// - Otherwise returns `clamp(cur + (max(0.0, new_off) - max(0.0, old_off)), 0.0, max_s)`.
pub fn compute_anchor_scroll_adjustment(
  current_scroll_offset~ : Double,
  anchor_old_offset~ : Double,
  anchor_new_offset~ : Double,
  max_scroll~ : Double,
  preserve_at_top~ : Bool = true,
) -> Double {
  let max_s = sanitize_size(max_scroll)
  if max_s <= 0.0 {
    return 0.0
  }
  let cur = sanitize_size(current_scroll_offset)
  if anchor_old_offset.is_nan() ||
    anchor_old_offset.is_inf() ||
    anchor_new_offset.is_nan() ||
    anchor_new_offset.is_inf() {
    return clamp_scroll_offset(cur, max_s)
  }
  if cur <= 0.0 && !preserve_at_top {
    return 0.0
  }
  let old_off = if anchor_old_offset <= 0.0 { 0.0 } else { anchor_old_offset }
  let new_off = if anchor_new_offset <= 0.0 { 0.0 } else { anchor_new_offset }
  let adjusted = cur + (new_off - old_off)
  clamp_scroll_offset(adjusted, max_s)
}
