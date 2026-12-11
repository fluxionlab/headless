///|
/// Fine-grained headless form field tracking `value`, `touched`, `dirty`
/// (relative to `initial`), and derived validation `error`.
pub struct FieldState[T] {
  value : @core.Atom[T]
  touched : @core.Atom[Bool]
  dirty : @core.Computed[Bool]
  error : @core.Computed[String?]
}

///|
pub fn[T : Eq] FieldState::new(
  rt : @core.Runtime,
  initial : T,
  validate : (T) -> String?,
) -> FieldState[T] {
  let value = @delta.atom(rt, initial)
  let touched = @delta.atom(rt, false)
  let dirty = @delta.computed(rt, () => value.get() != initial)
  let error = @delta.computed(rt, () => validate(value.get()))
  { value, touched, dirty, error }
}
