///|
/// Algebraic reversible transaction unit applying forward or inverse patches
/// without cloning full application snapshots.
pub struct UndoCommand {
  priv undo_fn : () -> Unit
  priv redo_fn : () -> Unit
}

///|
pub fn UndoCommand::new(
  undo~ : () -> Unit,
  redo~ : () -> Unit,
) -> UndoCommand {
  { undo_fn: undo, redo_fn: redo }
}

///|
/// Reactive undo/redo stack exposing `can_undo` and `can_redo` signals.
pub struct HistoryStack {
  priv rt : @core.Runtime
  priv past : Array[UndoCommand]
  priv future : Array[UndoCommand]
  priv can_undo_atom : @core.Atom[Bool]
  priv can_redo_atom : @core.Atom[Bool]
}

///|
pub fn HistoryStack::new(rt : @core.Runtime) -> HistoryStack {
  {
    rt,
    past: [],
    future: [],
    can_undo_atom: @delta.atom(rt, false),
    can_redo_atom: @delta.atom(rt, false),
  }
}

///|
fn HistoryStack::sync_flags(self : HistoryStack) -> Unit {
  @delta.batch(self.rt, () => {
    self.can_undo_atom.set(!self.past.is_empty())
    self.can_redo_atom.set(!self.future.is_empty())
  })
}

///|
pub fn HistoryStack::record(self : HistoryStack, cmd : UndoCommand) -> Unit {
  self.past.push(cmd)
  self.future.clear()
  self.sync_flags()
}

///|
pub fn HistoryStack::undo(self : HistoryStack) -> Bool {
  match self.past.pop() {
    Some(cmd) => {
      @delta.batch(self.rt, () => (cmd.undo_fn)())
      self.future.push(cmd)
      self.sync_flags()
      true
    }
    None => false
  }
}

///|
pub fn HistoryStack::redo(self : HistoryStack) -> Bool {
  match self.future.pop() {
    Some(cmd) => {
      @delta.batch(self.rt, () => (cmd.redo_fn)())
      self.past.push(cmd)
      self.sync_flags()
      true
    }
    None => false
  }
}

///|
pub fn HistoryStack::can_undo(self : HistoryStack) -> @core.Atom[Bool] {
  self.can_undo_atom
}

///|
pub fn HistoryStack::can_redo(self : HistoryStack) -> @core.Atom[Bool] {
  self.can_redo_atom
}

///|
pub fn HistoryStack::clear(self : HistoryStack) -> Unit {
  self.past.clear()
  self.future.clear()
  self.sync_flags()
}
