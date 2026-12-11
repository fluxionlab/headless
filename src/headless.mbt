///|
pub type VirtualRange = @virtualizer.VirtualRange

///|
pub type VirtualItem[T] = @virtualizer.VirtualItem[T]

///|
pub type FlatTreeNode[K, T] = @tree_view.FlatTreeNode[K, T]

///|
pub type ColumnPin = @table.ColumnPin

///|
pub type ColumnSpec[K] = @table.ColumnSpec[K]

///|
pub type UndoCommand = @history.UndoCommand

///|
pub type HistoryStack = @history.HistoryStack

///|
pub type FieldState[T] = @form.FieldState[T]

///|
pub fn compute_fixed_virtual_range(
  item_count : Int32,
  item_size_px : Double,
  scroll_offset_px : Double,
  viewport_size_px : Double,
  overscan~ : Int32 = 2,
) -> VirtualRange {
  @virtualizer.compute_fixed_virtual_range(
    item_count,
    item_size_px,
    scroll_offset_px,
    viewport_size_px,
    overscan~,
  )
}

///|
pub fn new_history(rt : @core.Runtime) -> HistoryStack {
  @history.HistoryStack::new(rt)
}

///|
pub fn[T : Eq] new_field(
  rt : @core.Runtime,
  initial : T,
  validate : (T) -> String?,
) -> FieldState[T] {
  @form.FieldState::new(rt, initial, validate)
}

///|
pub fn version() -> String {
  "0.1.0"
}
