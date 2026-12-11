///|
#derive(Eq, Debug)
pub(all) enum ColumnPin {
  Unpinned
  PinLeft
  PinRight
}

///|
/// Headless table column model with fine-grained `Double` logical width and
/// visibility signals.
pub struct ColumnSpec[K] {
  key : K
  pin : ColumnPin
  width : @core.Atom[Double]
  visible : @core.Atom[Bool]
}

///|
pub fn[K] ColumnSpec::new(
  rt : @core.Runtime,
  key : K,
  initial_width_px : Double,
  pin? : ColumnPin = Unpinned,
  initial_visible? : Bool = true,
) -> ColumnSpec[K] {
  {
    key,
    pin,
    width: @delta.atom(rt, initial_width_px),
    visible: @delta.atom(rt, initial_visible),
  }
}
