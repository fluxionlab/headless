///|
/// Visible `[start_index, end_index)` slice and `Double` logical-pixel metrics
/// for a virtualized scroll container (`Double` prevents million-row `f32`
/// rounding jitter).
#derive(Eq, Debug)
pub struct VirtualRange {
  start_index : Int32
  end_index : Int32
  offset_px : Double
  total_size_px : Double
}

///|
#derive(Eq, Debug)
pub struct VirtualItem[T] {
  index : Int32
  start_px : Double
  size_px : Double
  item : T
}

///|
pub fn[T] VirtualItem::new(
  index : Int32,
  start_px : Double,
  size_px : Double,
  item : T,
) -> VirtualItem[T] {
  { index, start_px, size_px, item }
}

///|
/// Computes the `O(1)` visible index window for `item_count` uniform items of
/// `item_size_px` height/width with `overscan` items on both sides.
pub fn compute_fixed_virtual_range(
  item_count : Int32,
  item_size_px : Double,
  scroll_offset_px : Double,
  viewport_size_px : Double,
  overscan? : Int32 = 2,
) -> VirtualRange {
  if item_count <= 0 || item_size_px <= 0.0 {
    return {
      start_index: 0,
      end_index: 0,
      offset_px: 0.0,
      total_size_px: 0.0,
    }
  }
  let total_size_px = item_count.to_double() * item_size_px
  let clamped_scroll = if scroll_offset_px < 0.0 {
    0.0
  } else if scroll_offset_px > total_size_px {
    total_size_px
  } else {
    scroll_offset_px
  }
  let raw_start = (clamped_scroll / item_size_px).floor().to_int()
  let visible_span = if viewport_size_px <= 0.0 {
    0
  } else {
    ((clamped_scroll + viewport_size_px) / item_size_px).ceil().to_int() -
    raw_start
  }
  let safe_overscan = if overscan < 0 { 0 } else { overscan }
  let start_unclamped = raw_start - safe_overscan
  let start_index = if start_unclamped < 0 {
    0
  } else if start_unclamped > item_count {
    item_count
  } else {
    start_unclamped
  }
  let end_unclamped = raw_start + visible_span + safe_overscan
  let end_index = if end_unclamped < start_index {
    start_index
  } else if end_unclamped > item_count {
    item_count
  } else {
    end_unclamped
  }
  {
    start_index,
    end_index,
    offset_px: start_index.to_double() * item_size_px,
    total_size_px,
  }
}
