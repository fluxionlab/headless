///|
/// Anchor placement across 4 primary sides (`Top`, `Bottom`, `Left`, `Right`)
/// and 3 cross-axis alignments (`Start`, `Center`, `End`).
#derive(Eq, Hash, Debug)
pub(all) enum OverlayPlacement {
  TopStart
  TopCenter
  TopEnd
  BottomStart
  BottomCenter
  BottomEnd
  LeftStart
  LeftCenter
  LeftEnd
  RightStart
  RightCenter
  RightEnd
}

///|
/// Returns all 12 placements in canonical order.
pub fn OverlayPlacement::all() -> Array[OverlayPlacement] {
  [
    TopStart,
    TopCenter,
    TopEnd,
    BottomStart,
    BottomCenter,
    BottomEnd,
    LeftStart,
    LeftCenter,
    LeftEnd,
    RightStart,
    RightCenter,
    RightEnd,
  ]
}

///|
/// Flips the placement across its primary (main) axis while preserving
/// cross-axis alignment.
pub fn OverlayPlacement::flip_main(self : OverlayPlacement) -> OverlayPlacement {
  match self {
    TopStart => BottomStart
    TopCenter => BottomCenter
    TopEnd => BottomEnd
    BottomStart => TopStart
    BottomCenter => TopCenter
    BottomEnd => TopEnd
    LeftStart => RightStart
    LeftCenter => RightCenter
    LeftEnd => RightEnd
    RightStart => LeftStart
    RightCenter => LeftCenter
    RightEnd => LeftEnd
  }
}

///|
/// Flips the placement across its cross axis (`Start` <-> `End`); `Center`
/// placements remain unchanged.
pub fn OverlayPlacement::flip_cross(self : OverlayPlacement) -> OverlayPlacement {
  match self {
    TopStart => TopEnd
    TopCenter => TopCenter
    TopEnd => TopStart
    BottomStart => BottomEnd
    BottomCenter => BottomCenter
    BottomEnd => BottomStart
    LeftStart => LeftEnd
    LeftCenter => LeftCenter
    LeftEnd => LeftStart
    RightStart => RightEnd
    RightCenter => RightCenter
    RightEnd => RightStart
  }
}

///|
/// Returns `true` for vertical primary placements (`Top*` and `Bottom*`).
pub fn OverlayPlacement::is_vertical_main(self : OverlayPlacement) -> Bool {
  match self {
    TopStart
    | TopCenter
    | TopEnd
    | BottomStart
    | BottomCenter
    | BottomEnd => true
    LeftStart
    | LeftCenter
    | LeftEnd
    | RightStart
    | RightCenter
    | RightEnd => false
  }
}

///|
/// Returns `true` for horizontal primary placements (`Left*` and `Right*`).
pub fn OverlayPlacement::is_horizontal_main(self : OverlayPlacement) -> Bool {
  !self.is_vertical_main()
}

///|
/// Controls which axes are permitted to flip when an overlay overflows the
/// safe viewport bounds.
#derive(Eq, Hash, Debug)
pub(all) enum FlipAxisPolicy {
  None
  MainOnly
  CrossOnly
  Both
}

///|
/// Returns `true` when primary-axis flipping is enabled by this policy.
pub fn FlipAxisPolicy::allows_main(self : FlipAxisPolicy) -> Bool {
  match self {
    FlipAxisPolicy::MainOnly | FlipAxisPolicy::Both => true
    FlipAxisPolicy::None | FlipAxisPolicy::CrossOnly => false
  }
}

///|
/// Returns `true` when cross-axis flipping is enabled by this policy.
pub fn FlipAxisPolicy::allows_cross(self : FlipAxisPolicy) -> Bool {
  match self {
    FlipAxisPolicy::CrossOnly | FlipAxisPolicy::Both => true
    FlipAxisPolicy::None | FlipAxisPolicy::MainOnly => false
  }
}

///|
/// Controls how an overlay's primary-axis size is fitted when the chosen
/// single-side space (`avail_chosen`) is smaller than the requested size.
///
/// - `Shift` (default): preserves the full requested primary-axis size whenever
///   it fits within the safe viewport (`min(req_main, safe_main.len)`) and
///   shifts the overlay inside the safe viewport bounds while `max_size` still
///   reports `avail_chosen`.
/// - `ShrinkToAvailable`: shrinks the primary-axis size to fit strictly within
///   the chosen single side (`min(req_main, avail_chosen)`).
#derive(Eq, Hash, Debug)
pub(all) enum MainAxisFitPolicy {
  Shift
  ShrinkToAvailable
}

///|
/// Finite non-negative 2D size in logical pixels (`NaN`-free by construction).
#derive(Eq, Debug)
pub struct OverlaySize {
  priv width : Double
  priv height : Double
}

///|
/// Constructs a sanitized `OverlaySize`. Non-finite, negative, or `-0.0`
/// components are normalized to `+0.0`.
pub fn OverlaySize::new(width : Double, height : Double) -> OverlaySize {
  {
    width: sanitize_non_negative(width),
    height: sanitize_non_negative(height),
  }
}

///|
/// Returns a zero size `(0.0, 0.0)`.
pub fn OverlaySize::zero() -> OverlaySize {
  { width: 0.0, height: 0.0 }
}

///|
/// Returns the sanitized width.
pub fn OverlaySize::width(self : OverlaySize) -> Double {
  self.width
}

///|
/// Returns the sanitized height.
pub fn OverlaySize::height(self : OverlaySize) -> Double {
  self.height
}

///|
/// Returns `true` when width or height is `0.0`.
pub fn OverlaySize::is_empty(self : OverlaySize) -> Bool {
  self.width <= 0.0 || self.height <= 0.0
}

///|
/// Finite non-negative asymmetric edge insets (`top`, `right`, `bottom`,
/// `left`) in logical pixels (`NaN`-free by construction).
#derive(Eq, Debug)
pub struct OverlayEdges {
  priv top : Double
  priv right : Double
  priv bottom : Double
  priv left : Double
}

///|
/// Constructs sanitized asymmetric edge insets.
pub fn OverlayEdges::new(
  top~ : Double = 0.0,
  right~ : Double = 0.0,
  bottom~ : Double = 0.0,
  left~ : Double = 0.0,
) -> OverlayEdges {
  {
    top: sanitize_non_negative(top),
    right: sanitize_non_negative(right),
    bottom: sanitize_non_negative(bottom),
    left: sanitize_non_negative(left),
  }
}

///|
/// Constructs uniform edge insets on all four sides.
pub fn OverlayEdges::all(value : Double) -> OverlayEdges {
  let v = sanitize_non_negative(value)
  { top: v, right: v, bottom: v, left: v }
}

///|
/// Constructs symmetric horizontal (`left`/`right`) and vertical
/// (`top`/`bottom`) edge insets.
pub fn OverlayEdges::symmetric(
  horizontal~ : Double = 0.0,
  vertical~ : Double = 0.0,
) -> OverlayEdges {
  let h = sanitize_non_negative(horizontal)
  let v = sanitize_non_negative(vertical)
  { top: v, right: h, bottom: v, left: h }
}

///|
/// Returns zero edge insets on all sides.
pub fn OverlayEdges::zero() -> OverlayEdges {
  { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0 }
}

///|
/// Returns the top inset.
pub fn OverlayEdges::top(self : OverlayEdges) -> Double {
  self.top
}

///|
/// Returns the right inset.
pub fn OverlayEdges::right(self : OverlayEdges) -> Double {
  self.right
}

///|
/// Returns the bottom inset.
pub fn OverlayEdges::bottom(self : OverlayEdges) -> Double {
  self.bottom
}

///|
/// Returns the left inset.
pub fn OverlayEdges::left(self : OverlayEdges) -> Double {
  self.left
}

///|
/// Returns `left + right`, saturated to `MAX_FINITE_DOUBLE` on overflow.
pub fn OverlayEdges::horizontal(self : OverlayEdges) -> Double {
  saturating_add_non_negative(self.left, self.right)
}

///|
/// Returns `top + bottom`, saturated to `MAX_FINITE_DOUBLE` on overflow.
pub fn OverlayEdges::vertical(self : OverlayEdges) -> Double {
  saturating_add_non_negative(self.top, self.bottom)
}

///|
/// Finite axis-aligned rectangle in top-left origin logical pixel coordinates
/// (`+X` right, `+Y` down; `NaN`-free and finite-extent by construction).
#derive(Eq, Debug)
pub struct OverlayRect {
  priv x : Double
  priv y : Double
  priv width : Double
  priv height : Double
}

///|
/// Constructs a sanitized `OverlayRect`. Non-finite `x`/`y` normalize to
/// `+0.0`; non-finite or negative `width`/`height` normalize to `+0.0`;
/// extents are clamped so `x + width` and `y + height` remain finite.
pub fn OverlayRect::new(
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> OverlayRect {
  let sx = sanitize_finite(x)
  let sy = sanitize_finite(y)
  let sw = clamp_finite_span(sx, sanitize_non_negative(width))
  let sh = clamp_finite_span(sy, sanitize_non_negative(height))
  { x: sx, y: sy, width: sw, height: sh }
}

///|
/// Constructs a zero-area point rectangle at `(x, y)`.
pub fn OverlayRect::from_point(x : Double, y : Double) -> OverlayRect {
  { x: sanitize_finite(x), y: sanitize_finite(y), width: 0.0, height: 0.0 }
}

///|
/// Constructs a rectangle from an origin `(x, y)` and a sanitized `OverlaySize`.
pub fn OverlayRect::from_origin_size(
  x : Double,
  y : Double,
  size : OverlaySize,
) -> OverlayRect {
  OverlayRect::new(x, y, size.width, size.height)
}

///|
/// Returns a zero rectangle `(0.0, 0.0, 0.0, 0.0)`.
pub fn OverlayRect::zero() -> OverlayRect {
  { x: 0.0, y: 0.0, width: 0.0, height: 0.0 }
}

///|
/// Returns the left edge coordinate `x`.
pub fn OverlayRect::x(self : OverlayRect) -> Double {
  self.x
}

///|
/// Returns the top edge coordinate `y`.
pub fn OverlayRect::y(self : OverlayRect) -> Double {
  self.y
}

///|
/// Returns the width.
pub fn OverlayRect::width(self : OverlayRect) -> Double {
  self.width
}

///|
/// Returns the height.
pub fn OverlayRect::height(self : OverlayRect) -> Double {
  self.height
}

///|
/// Returns the size `(width, height)`.
pub fn OverlayRect::size(self : OverlayRect) -> OverlaySize {
  { width: self.width, height: self.height }
}

///|
/// Returns the minimum X coordinate (`x`).
pub fn OverlayRect::min_x(self : OverlayRect) -> Double {
  self.x
}

///|
/// Returns the minimum Y coordinate (`y`).
pub fn OverlayRect::min_y(self : OverlayRect) -> Double {
  self.y
}

///|
/// Returns the maximum X coordinate (`x + width`), guaranteed finite.
pub fn OverlayRect::max_x(self : OverlayRect) -> Double {
  normalize_zero(self.x + self.width)
}

///|
/// Returns the maximum Y coordinate (`y + height`), guaranteed finite.
pub fn OverlayRect::max_y(self : OverlayRect) -> Double {
  normalize_zero(self.y + self.height)
}

///|
/// Returns the horizontal center `x + width * 0.5`, guaranteed finite.
pub fn OverlayRect::center_x(self : OverlayRect) -> Double {
  normalize_zero(self.x + self.width * 0.5)
}

///|
/// Returns the vertical center `y + height * 0.5`, guaranteed finite.
pub fn OverlayRect::center_y(self : OverlayRect) -> Double {
  normalize_zero(self.y + self.height * 0.5)
}

///|
/// Returns `true` when width or height is `0.0`.
pub fn OverlayRect::is_empty(self : OverlayRect) -> Bool {
  self.width <= 0.0 || self.height <= 0.0
}

///|
/// Result of pure overlay layout computation.
///
/// All numeric fields are guaranteed finite and free of `NaN`/`-0.0`.
#derive(Eq, Debug)
pub struct OverlayLayoutResult {
  resolved_placement : OverlayPlacement
  x : Double
  y : Double
  rect : OverlayRect
  max_size : OverlaySize
  flipped_main : Bool
  flipped_cross : Bool
  clamped_x : Bool
  clamped_y : Bool
  arrow_offset : Double
  arrow_in_overlap : Bool
}
