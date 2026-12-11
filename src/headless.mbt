///|
pub type RetainedDiagnostics = @diag.RetainedDiagnostics

///|
pub type HeadlessTracker = @diag.HeadlessTracker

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
pub fn new_tracker() -> HeadlessTracker {
  @diag.HeadlessTracker::new()
}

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
pub fn new_undo_command(undo~ : () -> Unit, redo~ : () -> Unit) -> UndoCommand {
  @history.UndoCommand::new(undo~, redo~)
}

///|
pub fn new_history(
  rt : @core.Runtime,
  max_entries~ : Int32 = 1000,
  tracker? : HeadlessTracker,
) -> HistoryStack {
  @history.HistoryStack::new(rt, max_entries~, tracker?)
}

///|
pub fn[K] new_column(
  rt : @core.Runtime,
  key : K,
  initial_width_px : Double,
  pin~ : ColumnPin = Unpinned,
  initial_visible~ : Bool = true,
  tracker? : HeadlessTracker,
) -> ColumnSpec[K] {
  @table.ColumnSpec::new(
    rt,
    key,
    initial_width_px,
    pin~,
    initial_visible~,
    tracker?,
  )
}

///|
pub fn[T : Eq] new_field(
  rt : @core.Runtime,
  initial : T,
  validate : (T) -> String?,
  tracker? : HeadlessTracker,
) -> FieldState[T] {
  @form.FieldState::new(rt, initial, validate, tracker?)
}

///|
pub fn version() -> String {
  "0.1.0"
}
