///|
/// Fine-grained headless form field tracking `value`, `initial` (supporting
/// `reset()` and post-save `commit_initial()`), `touched`, `dirty`, and derived
/// validation `error` inside an isolated child `OwnerScope`.
pub struct FieldState[T] {
  value : @core.Atom[T]
  initial : @core.Atom[T]
  touched : @core.Atom[Bool]
  dirty : @core.Computed[Bool]
  error : @core.Computed[String?]
  priv own_scope : @core.OwnerScope
}

///|
pub fn[T : Eq] FieldState::new(
  rt : @core.Runtime,
  initial_value : T,
  validate : (T) -> String?,
  tracker? : @diag.HeadlessTracker,
) -> FieldState[T] {
  FieldState::new_with_eq(
    rt,
    initial_value,
    (a, b) => a == b,
    validate,
    tracker?,
  )
}

///|
pub fn[T] FieldState::new_with_eq(
  rt : @core.Runtime,
  initial_value : T,
  eq : (T, T) -> Bool,
  validate : (T) -> String?,
  tracker? : @diag.HeadlessTracker,
) -> FieldState[T] {
  let own_scope = rt.create_scope()
  match tracker {
    Some(t) => {
      t.on_instance_created()
      own_scope.on_cleanup(() => t.on_instance_disposed())
    }
    None => ()
  }
  let (value, initial, touched, dirty, error) = own_scope.with_scope(() => {
    let v = @delta.atom_with_eq(rt, initial_value, eq)
    let init = @delta.atom_with_eq(rt, initial_value, eq)
    let tch = @delta.atom(rt, false)
    let d = @delta.computed(rt, () => !eq(v.get(), init.get()))
    let e = @delta.computed(rt, () => validate(v.get()))
    (v, init, tch, d, e)
  })
  { value, initial, touched, dirty, error, own_scope }
}

///|
/// Reverts `value` back to `initial` and clears `touched`.
pub fn[T] FieldState::reset(self : FieldState[T]) -> Unit {
  if !self.own_scope.is_alive() {
    return
  }
  self.value.set(self.initial.peek())
  self.touched.set(false)
}

///|
/// Re-baselines `initial` to the current `value` (e.g. after saving a form) so
/// `dirty` flips back to `false` without tearing down live UI bindings.
pub fn[T] FieldState::commit_initial(self : FieldState[T]) -> Unit {
  if !self.own_scope.is_alive() {
    return
  }
  self.initial.set(self.value.peek())
  self.touched.set(false)
}

///|
pub fn[T] FieldState::is_alive(self : FieldState[T]) -> Bool {
  self.own_scope.is_alive()
}

///|
pub fn[T] FieldState::dispose(self : FieldState[T]) -> Unit {
  self.own_scope.dispose()
}
