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
/// Scoped, re-entrancy-safe undo/redo stack exposing read-only `can_undo` and
/// `can_redo` `@core.Computed[Bool]` signals and automatically releasing all
/// retained command closures on `OwnerScope` disposal.
pub struct HistoryStack {
  priv rt : @core.Runtime
  priv own_scope : @core.OwnerScope
  priv tracker : @diag.HeadlessTracker?
  priv max_entries : Int32
  priv past : Array[UndoCommand]
  priv future : Array[UndoCommand]
  priv mut is_applying : Bool
  priv mut alive : Bool
  priv can_undo_atom : @core.Atom[Bool]
  priv can_redo_atom : @core.Atom[Bool]
  priv can_undo_view : @core.Computed[Bool]
  priv can_redo_view : @core.Computed[Bool]
}

///|
pub fn HistoryStack::new(
  rt : @core.Runtime,
  max_entries? : Int32 = 1000,
  tracker? : @diag.HeadlessTracker,
) -> HistoryStack {
  let own_scope = rt.create_scope()
  let safe_max = if max_entries <= 0 { 1 } else { max_entries }
  let (u_atom, r_atom, u_view, r_view) = own_scope.with_scope(() => {
    let ua = @delta.atom(rt, false)
    let ra = @delta.atom(rt, false)
    let uv = @delta.computed(rt, () => ua.get())
    let rv = @delta.computed(rt, () => ra.get())
    (ua, ra, uv, rv)
  })
  let stack : HistoryStack = {
    rt,
    own_scope,
    tracker,
    max_entries: safe_max,
    past: [],
    future: [],
    is_applying: false,
    alive: true,
    can_undo_atom: u_atom,
    can_redo_atom: r_atom,
    can_undo_view: u_view,
    can_redo_view: r_view,
  }
  match tracker {
    Some(t) => t.on_instance_created()
    None => ()
  }
  own_scope.on_cleanup(() => {
    if stack.alive {
      let retained = stack.past.length() + stack.future.length()
      stack.past.clear()
      stack.future.clear()
      stack.alive = false
      match stack.tracker {
        Some(t) => {
          if retained > 0 {
            t.adjust_history_commands(-retained)
          }
          t.on_instance_disposed()
        }
        None => ()
      }
    }
  })
  stack
}

///|
pub fn HistoryStack::is_alive(self : HistoryStack) -> Bool {
  self.alive && self.own_scope.is_alive()
}

///|
pub fn HistoryStack::is_replaying(self : HistoryStack) -> Bool {
  self.is_applying
}

///|
fn HistoryStack::sync_flags(self : HistoryStack) -> Unit {
  if !self.is_alive() {
    return
  }
  @delta.batch(self.rt, () => {
    self.can_undo_atom.set(!self.past.is_empty())
    self.can_redo_atom.set(!self.future.is_empty())
  })
}

///|
fn HistoryStack::adjust_tracker_commands(
  self : HistoryStack,
  delta : Int32,
) -> Unit {
  if delta != 0 {
    match self.tracker {
      Some(t) => t.adjust_history_commands(delta)
      None => ()
    }
  }
}

///|
/// Records a reversible command onto `past` and clears `future`.
/// No-op if the stack is disposed or currently replaying an `undo`/`redo`
/// transaction (preventing auto-recording listeners from wiping `future`).
pub fn HistoryStack::record(self : HistoryStack, cmd : UndoCommand) -> Unit {
  if !self.is_alive() || self.is_applying {
    return
  }
  let before = self.past.length() + self.future.length()
  if self.past.length() >= self.max_entries {
    ignore(self.past.remove(0))
  }
  self.past.push(cmd)
  self.future.clear()
  let after = self.past.length() + self.future.length()
  self.adjust_tracker_commands(after - before)
  self.sync_flags()
}

///|
pub fn HistoryStack::undo(self : HistoryStack) -> Bool {
  if !self.is_alive() || self.is_applying {
    return false
  }
  match self.past.pop() {
    Some(cmd) => {
      self.is_applying = true
      @delta.batch(self.rt, () => (cmd.undo_fn)())
      self.is_applying = false
      if self.is_alive() {
        self.future.push(cmd)
        self.sync_flags()
      } else {
        self.adjust_tracker_commands(-1)
      }
      true
    }
    None => false
  }
}

///|
pub fn HistoryStack::redo(self : HistoryStack) -> Bool {
  if !self.is_alive() || self.is_applying {
    return false
  }
  match self.future.pop() {
    Some(cmd) => {
      self.is_applying = true
      @delta.batch(self.rt, () => (cmd.redo_fn)())
      self.is_applying = false
      if self.is_alive() {
        self.past.push(cmd)
        self.sync_flags()
      } else {
        self.adjust_tracker_commands(-1)
      }
      true
    }
    None => false
  }
}

///|
pub fn HistoryStack::can_undo(self : HistoryStack) -> @core.Computed[Bool] {
  self.can_undo_view
}

///|
pub fn HistoryStack::can_redo(self : HistoryStack) -> @core.Computed[Bool] {
  self.can_redo_view
}

///|
pub fn HistoryStack::clear(self : HistoryStack) -> Unit {
  if !self.is_alive() {
    return
  }
  let dropped = self.past.length() + self.future.length()
  self.past.clear()
  self.future.clear()
  self.adjust_tracker_commands(-dropped)
  self.sync_flags()
}

///|
pub fn HistoryStack::dispose(self : HistoryStack) -> Unit {
  self.own_scope.dispose()
}
