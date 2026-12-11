///|
/// Visible `[start_index, end_index)` slice and `Double` logical-pixel metrics
/// for a virtualized scroll container (`Double` prevents million-row `f32`
/// rounding jitter).
#derive(Eq, Debug)
pub(all) struct VirtualRange {
  start_index : Int32
  end_index : Int32
  offset_px : Double
  total_size_px : Double
}

///|
/// Visible virtualized slot whose shifting coordinates (`index`, `start_px`,
/// `size_px`) are exposed as read-only `@core.Computed` signals so height
/// changes above the viewport update `start_px` in `O(1)` without emitting
/// destructive `ListPatch::SetAt` row re-mounts in Run-Once L3 hosts.
pub struct VirtualItem[T] {
  item : T
  index : @core.Computed[Int32]
  start_px : @core.Computed[Double]
  size_px : @core.Computed[Double]
}

///|
pub fn[T] VirtualItem::new(
  rt : @core.Runtime,
  item : T,
  index_atom : @core.Atom[Int32],
  start_px_atom : @core.Atom[Double],
  size_px_atom : @core.Atom[Double],
) -> VirtualItem[T] {
  {
    item,
    index: @delta.computed(rt, () => index_atom.get()),
    start_px: @delta.computed(rt, () => start_px_atom.get()),
    size_px: @delta.computed(rt, () => size_px_atom.get()),
  }
}

///|
fn clamp_double_to_index(val : Double, max_val : Int32) -> Int32 {
  if !(val > 0.0) {
    0
  } else if val >= max_val.to_double() {
    max_val
  } else {
    val.to_int()
  }
}

///|
/// Computes the `O(1)` visible index window for `item_count` uniform items of
/// `item_size_px` height/width with `overscan` items on both sides.
/// Hardened against `NaN`, `±Infinity`, `overscan = Int32::MAX` overflow,
/// rubber-band overscroll at bottom, and IEEE-754 boundary division jitter.
pub fn compute_fixed_virtual_range(
  item_count : Int32,
  item_size_px : Double,
  scroll_offset_px : Double,
  viewport_size_px : Double,
  overscan? : Int32 = 2,
) -> VirtualRange {
  if item_count <= 0 || !(item_size_px > 0.0) || item_size_px.is_inf() {
    return {
      start_index: 0,
      end_index: 0,
      offset_px: 0.0,
      total_size_px: 0.0,
    }
  }
  let total_size_px = item_count.to_double() * item_size_px
  let safe_viewport = if !(viewport_size_px > 0.0) {
    0.0
  } else if viewport_size_px > total_size_px {
    total_size_px
  } else {
    viewport_size_px
  }
  let max_scroll = if total_size_px > safe_viewport {
    total_size_px - safe_viewport
  } else {
    0.0
  }
  let clamped_scroll = if !(scroll_offset_px > 0.0) {
    0.0
  } else if scroll_offset_px > max_scroll {
    max_scroll
  } else {
    scroll_offset_px
  }
  let eps = 1.0e-9
  let raw_start = clamp_double_to_index(
    ((clamped_scroll + eps * item_size_px) / item_size_px).floor(),
    item_count,
  )
  let raw_end = if !(safe_viewport > 0.0) {
    raw_start
  } else {
    let end_f = ((clamped_scroll + safe_viewport - eps * item_size_px) /
    item_size_px).ceil()
    let clamped = clamp_double_to_index(end_f, item_count)
    if clamped < raw_start {
      raw_start
    } else {
      clamped
    }
  }
  let clamped_overscan = if overscan <= 0 {
    0
  } else if overscan > item_count {
    item_count
  } else {
    overscan
  }
  let start_index = if raw_start > clamped_overscan {
    raw_start - clamped_overscan
  } else {
    0
  }
  let end_index = if item_count - raw_end > clamped_overscan {
    raw_end + clamped_overscan
  } else {
    item_count
  }
  {
    start_index,
    end_index,
    offset_px: start_index.to_double() * item_size_px,
    total_size_px,
  }
}
