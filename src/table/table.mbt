///|
#derive(Eq, Debug)
pub(all) enum ColumnPin {
  Unpinned
  PinLeft
  PinRight
}

///|
/// Headless table column model with fine-grained `Double` logical width,
/// pinning (`ColumnPin`), and visibility signals owned by an isolated child
/// `OwnerScope`.
pub struct ColumnSpec[K] {
  key : K
  pin : @core.Atom[ColumnPin]
  width : @core.Atom[Double]
  visible : @core.Atom[Bool]
  priv own_scope : @core.OwnerScope
}

///|
pub fn[K] ColumnSpec::new(
  rt : @core.Runtime,
  key : K,
  initial_width_px : Double,
  pin? : ColumnPin = Unpinned,
  initial_visible? : Bool = true,
  tracker? : @diag.HeadlessTracker,
) -> ColumnSpec[K] {
  let safe_w = if !(initial_width_px > 0.0) || initial_width_px.is_inf() {
    0.0
  } else {
    initial_width_px
  }
  let own_scope = rt.create_scope()
  match tracker {
    Some(t) => {
      t.on_instance_created()
      own_scope.on_cleanup(() => t.on_instance_disposed())
    }
    None => ()
  }
  let (pin_atom, width_atom, vis_atom) = own_scope.with_scope(() => (
    @delta.atom(rt, pin),
    @delta.atom(rt, safe_w),
    @delta.atom(rt, initial_visible),
  ))
  { key, pin: pin_atom, width: width_atom, visible: vis_atom, own_scope }
}

///|
pub fn[K] ColumnSpec::is_alive(self : ColumnSpec[K]) -> Bool {
  self.own_scope.is_alive()
}

///|
pub fn[K] ColumnSpec::dispose(self : ColumnSpec[K]) -> Unit {
  self.own_scope.dispose()
}
