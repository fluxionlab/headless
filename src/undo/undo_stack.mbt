///|
priv enum CoalesceWindow {
  Unbounded
  Bounded(Double)
  Disabled
}

///|
priv struct UndoSlot[Entry] {
  entry : Entry
  timestamp_ms : Double?
  coalesce_key : String?
}

///|
/// Bounded, coalescing undo/redo stack bound to a `@delta.OwnerScope`.
///
/// All retained entries, stack-level callbacks, and child scope handles are
/// deterministically cleared to `None` on eviction, truncation, `clear()`,
/// explicit `dispose()`, or parent `OwnerScope::dispose()`, breaking Perceus
/// reference cycles without leaks.
pub struct UndoStack[Entry] {
  priv max_entries : Int32
  priv coalesce_window : CoalesceWindow
  priv mut undo : Array[UndoSlot[Entry]?]
  priv mut undo_head : Int32
  priv mut redo : Array[UndoSlot[Entry]?]
  priv mut can_coalesce : Bool
  priv mut replaying : Bool
  priv mut coalescing : Bool
  priv mut disposed : Bool
  priv mut evicted_entries : Int32
  priv mut coalesced_entries : Int32
  priv mut coalesce : ((Entry, Entry) -> Entry?)?
  priv mut on_release : ((Entry) -> Unit)?
  priv mut scope : @delta.OwnerScope?
  priv mut liveness : @delta.ScopedAction?
}

///|
fn is_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn normalize_timestamp(ts : Double?) -> Double? {
  match ts {
    Some(v) => if is_finite(v) { Some(if v == 0.0 { 0.0 } else { v }) } else { None }
    None => None
  }
}

///|
fn parse_coalesce_window(window_ms : Double?) -> CoalesceWindow {
  match window_ms {
    None => CoalesceWindow::Unbounded
    Some(w) =>
      if is_finite(w) && w >= 0.0 {
        CoalesceWindow::Bounded(if w == 0.0 { 0.0 } else { w })
      } else {
        CoalesceWindow::Disabled
      }
  }
}

///|
/// Attempts to create an `UndoStack` attached to `owner` (or the currently
/// active scope in `rt` when `owner` is omitted) via
/// `rt.try_create_child_scope(owner?)`.
///
/// Returns `None` with zero `Runtime` allocation if the parent scope is
/// missing, already disposed, `DISPOSING`, stale/recycled, or belongs to a
/// different `Runtime`.
///
/// `max_entries` defaults to `100`; values `<= 0` are accepted as zero
/// capacity (no entries retained). If `coalesce_window_ms` is explicitly
/// provided with an invalid value (`NaN`, `±Infinity`, or `< 0.0`), coalescing
/// is disabled rather than falling back to unbounded coalescing.
pub fn[Entry] UndoStack::try_new(
  rt : @delta.Runtime,
  owner? : @delta.OwnerScope,
  max_entries? : Int32 = 100,
  coalesce_window_ms? : Double,
  coalesce? : (Entry, Entry) -> Entry?,
  on_release? : (Entry) -> Unit,
) -> UndoStack[Entry]? {
  let child_scope = match rt.try_create_child_scope(owner?) {
    Some(s) => s
    None => return None
  }
  let limit = if max_entries < 0 { 0 } else { max_entries }
  let liveness = @delta.ScopedAction::empty(rt, owner=child_scope)
  let stack : UndoStack[Entry] = {
    max_entries: limit,
    coalesce_window: parse_coalesce_window(coalesce_window_ms),
    undo: [],
    undo_head: 0,
    redo: [],
    can_coalesce: false,
    replaying: false,
    coalescing: false,
    disposed: false,
    evicted_entries: 0,
    coalesced_entries: 0,
    coalesce,
    on_release,
    scope: Some(child_scope),
    liveness: Some(liveness),
  }
  child_scope.on_cleanup(() => stack.dispose_internal())
  Some(stack)
}

///|
fn[Entry] UndoStack::is_active(self : UndoStack[Entry]) -> Bool {
  if self.disposed {
    return false
  }
  match self.liveness {
    Some(s) => s.is_alive()
    None => false
  }
}

///|
fn[Entry] UndoStack::is_callback_locked(self : UndoStack[Entry]) -> Bool {
  self.replaying || self.coalescing
}

///|
fn[Entry] UndoStack::invoke_coalesce(
  self : UndoStack[Entry],
  merge : (Entry, Entry) -> Entry?,
  prev : Entry,
  next : Entry,
) -> Entry? {
  self.coalescing = true
  defer {
    self.coalescing = false
  }
  merge(prev, next)
}

///|
fn[Entry] UndoStack::drain_redo_entries(
  self : UndoStack[Entry],
) -> Array[Entry] {
  let released : Array[Entry] = []
  let rlen = self.redo.length()
  if rlen == 0 {
    return released
  }
  for i = 0; i < rlen; i = i + 1 {
    match self.redo[i] {
      Some(slot) => {
        self.redo[i] = None
        released.push(slot.entry)
      }
      None => ()
    }
  }
  self.redo = []
  released
}

///|
fn[Entry] UndoStack::drain_all_entries(
  self : UndoStack[Entry],
) -> Array[Entry] {
  let released : Array[Entry] = []
  let ulen = self.undo.length()
  for i = self.undo_head; i < ulen; i = i + 1 {
    match self.undo[i] {
      Some(slot) => {
        self.undo[i] = None
        released.push(slot.entry)
      }
      None => ()
    }
  }
  self.undo = []
  self.undo_head = 0
  let rlen = self.redo.length()
  for i = 0; i < rlen; i = i + 1 {
    match self.redo[i] {
      Some(slot) => {
        self.redo[i] = None
        released.push(slot.entry)
      }
      None => ()
    }
  }
  self.redo = []
  released
}

///|
fn[Entry] UndoStack::notify_released(
  self : UndoStack[Entry],
  released : Array[Entry],
) -> Unit {
  if released.is_empty() {
    return
  }
  match self.on_release {
    Some(cb) =>
      for entry in released {
        cb(entry)
      }
    None => ()
  }
}

///|
fn[Entry] UndoStack::notify_single_released(
  self : UndoStack[Entry],
  entry : Entry,
) -> Unit {
  match self.on_release {
    Some(cb) => cb(entry)
    None => ()
  }
}

///|
fn[Entry] UndoStack::compact_if_needed(self : UndoStack[Entry]) -> Unit {
  if self.undo_head > 0 &&
    (
      self.undo_head >= self.max_entries ||
      self.undo_head >= self.undo.length() - self.undo_head
    ) {
    let compacted : Array[UndoSlot[Entry]?] = []
    let ulen = self.undo.length()
    for i = self.undo_head; i < ulen; i = i + 1 {
      compacted.push(self.undo[i])
      self.undo[i] = None
    }
    self.undo = compacted
    self.undo_head = 0
  }
}

///|
fn[Entry] UndoStack::push_undo_slot(
  self : UndoStack[Entry],
  slot : UndoSlot[Entry],
) -> Entry? {
  if self.max_entries <= 0 {
    return Some(slot.entry)
  }
  self.undo.push(Some(slot))
  if self.undo.length() - self.undo_head > self.max_entries {
    let evicted = match self.undo[self.undo_head] {
      Some(old_slot) => {
        self.undo[self.undo_head] = None
        Some(old_slot.entry)
      }
      None => None
    }
    self.undo_head = self.undo_head + 1
    self.evicted_entries = self.evicted_entries + 1
    self.compact_if_needed()
    evicted
  } else {
    None
  }
}

///|
fn[Entry] UndoStack::pop_undo_slot(
  self : UndoStack[Entry],
) -> UndoSlot[Entry]? {
  if !self.can_undo() {
    return None
  }
  let last_idx = self.undo.length() - 1
  let slot = self.undo[last_idx]
  self.undo[last_idx] = None
  let _ = self.undo.pop()
  if self.undo.length() == self.undo_head {
    self.undo = []
    self.undo_head = 0
  }
  slot
}

///|
fn[Entry] UndoStack::pop_redo_slot(
  self : UndoStack[Entry],
) -> UndoSlot[Entry]? {
  if !self.can_redo() {
    return None
  }
  let last_idx = self.redo.length() - 1
  let slot = self.redo[last_idx]
  self.redo[last_idx] = None
  let _ = self.redo.pop()
  slot
}

///|
fn[Entry] UndoStack::can_coalesce_with(
  self : UndoStack[Entry],
  top : UndoSlot[Entry],
  next_ts : Double?,
  next_key : String?,
) -> Bool {
  if top.coalesce_key != next_key {
    return false
  }
  match self.coalesce_window {
    CoalesceWindow::Disabled => false
    CoalesceWindow::Unbounded => true
    CoalesceWindow::Bounded(window) =>
      match (top.timestamp_ms, next_ts) {
        (Some(prev), Some(next)) => {
          let dt = next - prev
          is_finite(dt) && dt >= 0.0 && dt <= window
        }
        _ => false
      }
  }
}

///|
fn[Entry] UndoStack::dispose_internal(self : UndoStack[Entry]) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  let released = self.drain_all_entries()
  self.can_coalesce = false
  let release_cb = self.on_release
  self.coalesce = None
  self.on_release = None
  self.scope = None
  self.liveness = None
  match release_cb {
    Some(cb) =>
      for entry in released {
        cb(entry)
      }
    None => ()
  }
}

///|
/// Idempotently disposes the stack and its bound child `OwnerScope`, releasing
/// all retained entries and clearing all internal closure slots.
pub fn[Entry] UndoStack::dispose(self : UndoStack[Entry]) -> Unit {
  if self.disposed {
    return
  }
  match self.scope {
    Some(scope) => {
      scope.dispose()
      if !self.disposed {
        self.dispose_internal()
      }
    }
    None => self.dispose_internal()
  }
}

///|
/// Records a new entry onto the undo stack.
///
/// Returns `false` if the stack is disposed/disposing, currently inside a
/// replay (`undo`/`redo`) or `coalesce` callback, or configured with
/// `max_entries <= 0` (which still clears `redo` and breaks coalescing).
/// Any existing `redo` branch is truncated once `coalesce` (if invoked)
/// finishes and the stack remains active.
///
/// When coalescing conditions are met (`can_coalesce`, matching `coalesce_key`,
/// valid time window, and a `coalesce` function returning `Some(merged)`), the
/// top entry is replaced in-place without triggering `on_release` or eviction.
pub fn[Entry] UndoStack::push(
  self : UndoStack[Entry],
  entry : Entry,
  timestamp_ms? : Double,
  coalesce_key? : String,
  coalesce? : (Entry, Entry) -> Entry?,
) -> Bool {
  if !self.is_active() || self.is_callback_locked() {
    return false
  }
  if self.max_entries <= 0 {
    let released = self.drain_redo_entries()
    self.can_coalesce = false
    self.notify_released(released)
    return false
  }
  let norm_ts = normalize_timestamp(timestamp_ms)
  let mut merged_entry : Entry? = None
  let mut merge_top_idx : Int32 = -1
  if self.can_coalesce && self.undo.length() - self.undo_head > 0 {
    let top_idx = self.undo.length() - 1
    match self.undo[top_idx] {
      Some(top) =>
        if self.can_coalesce_with(top, norm_ts, coalesce_key) {
          let merge_fn = match coalesce {
            Some(f) => Some(f)
            None => self.coalesce
          }
          match merge_fn {
            Some(merge) => {
              merged_entry = self.invoke_coalesce(merge, top.entry, entry)
              merge_top_idx = top_idx
            }
            None => ()
          }
        }
      None => ()
    }
  }
  if !self.is_active() {
    return false
  }
  let released = self.drain_redo_entries()
  let mut coalesced = false
  match merged_entry {
    Some(merged) =>
      if merge_top_idx >= self.undo_head && merge_top_idx < self.undo.length() {
        self.undo[merge_top_idx] = Some({
          entry: merged,
          timestamp_ms: norm_ts,
          coalesce_key,
        })
        self.coalesced_entries = self.coalesced_entries + 1
        self.can_coalesce = true
        coalesced = true
      }
    None => ()
  }
  if !coalesced {
    let slot : UndoSlot[Entry] = {
      entry,
      timestamp_ms: norm_ts,
      coalesce_key,
    }
    match self.push_undo_slot(slot) {
      Some(evicted_entry) => released.push(evicted_entry)
      None => ()
    }
    self.can_coalesce = true
  }
  self.notify_released(released)
  true
}

///|
/// Pops the latest undo entry, moves it to the redo stack, and invokes `apply`
/// under the reentrancy guard (`is_replaying() == true`).
///
/// Returns `false` if the stack is disposed/disposing, already inside a
/// replay or `coalesce` callback, or has no undo entries. Reentrant
/// `push`/`undo`/`redo` calls inside `apply` return `false` and
/// `clear()`/`break_coalescing()` are no-ops. Even if `apply` raises an error,
/// `is_replaying()` is deterministically reset to `false`.
pub fn[Entry] UndoStack::undo(
  self : UndoStack[Entry],
  apply : (Entry) -> Unit raise?,
) -> Bool raise? {
  if !self.is_active() || self.is_callback_locked() || !self.can_undo() {
    return false
  }
  self.can_coalesce = false
  match self.pop_undo_slot() {
    Some(slot) => {
      let entry = slot.entry
      self.redo.push(Some(slot))
      self.replaying = true
      defer {
        self.replaying = false
      }
      apply(entry)
      true
    }
    None => false
  }
}

///|
/// Pops the latest redo entry, moves it back to the undo stack (enforcing
/// `max_entries` with immediate slot clearing before `on_release`), and invokes
/// `apply` under the reentrancy guard (`is_replaying() == true`).
///
/// Returns `false` if the stack is disposed/disposing, already inside a
/// replay or `coalesce` callback, or has no redo entries. Even if `apply`
/// raises an error, `is_replaying()` is deterministically reset to `false`.
pub fn[Entry] UndoStack::redo(
  self : UndoStack[Entry],
  apply : (Entry) -> Unit raise?,
) -> Bool raise? {
  if !self.is_active() || self.is_callback_locked() || !self.can_redo() {
    return false
  }
  self.can_coalesce = false
  match self.pop_redo_slot() {
    Some(slot) => {
      let entry = slot.entry
      let evicted = self.push_undo_slot(slot)
      self.replaying = true
      defer {
        self.replaying = false
      }
      match evicted {
        Some(evicted_entry) => self.notify_single_released(evicted_entry)
        None => ()
      }
      if !self.is_active() {
        return false
      }
      apply(entry)
      true
    }
    None => false
  }
}

///|
/// Prevents the next `push` from coalescing with the current top undo entry.
/// Safe no-op if disposed, disposing, or currently inside a replay or
/// `coalesce` callback.
pub fn[Entry] UndoStack::break_coalescing(self : UndoStack[Entry]) -> Unit {
  if self.is_active() && !self.is_callback_locked() {
    self.can_coalesce = false
  }
}

///|
/// Empties both undo and redo stacks, clearing every slot to `None` before
/// invoking `on_release` on each removed entry. Safe no-op if disposed,
/// disposing, or currently inside a replay or `coalesce` callback.
pub fn[Entry] UndoStack::clear(self : UndoStack[Entry]) -> Unit {
  if !self.is_active() || self.is_callback_locked() {
    return
  }
  let released = self.drain_all_entries()
  self.can_coalesce = false
  self.notify_released(released)
}

///|
/// Returns `true` while an `undo` or `redo` replay callback is executing.
pub fn[Entry] UndoStack::is_replaying(self : UndoStack[Entry]) -> Bool {
  self.replaying
}

///|
/// Returns the number of currently retained undo entries, or `0` if disposed
/// or disposing.
pub fn[Entry] UndoStack::undo_len(self : UndoStack[Entry]) -> Int32 {
  if !self.is_active() {
    0
  } else {
    self.undo.length() - self.undo_head
  }
}

///|
/// Returns the number of currently retained redo entries, or `0` if disposed
/// or disposing.
pub fn[Entry] UndoStack::redo_len(self : UndoStack[Entry]) -> Int32 {
  if !self.is_active() {
    0
  } else {
    self.redo.length()
  }
}

///|
/// Returns `true` if the stack is active and has at least one undo entry.
pub fn[Entry] UndoStack::can_undo(self : UndoStack[Entry]) -> Bool {
  self.undo_len() > 0
}

///|
/// Returns `true` if the stack is active and has at least one redo entry.
pub fn[Entry] UndoStack::can_redo(self : UndoStack[Entry]) -> Bool {
  self.redo_len() > 0
}

///|
/// Returns the top undo entry without modifying the stack, or `None` if empty,
/// disposed, or disposing.
pub fn[Entry] UndoStack::peek_undo(self : UndoStack[Entry]) -> Entry? {
  if !self.can_undo() {
    return None
  }
  match self.undo[self.undo.length() - 1] {
    Some(slot) => Some(slot.entry)
    None => None
  }
}

///|
/// Returns the top redo entry without modifying the stack, or `None` if empty,
/// disposed, or disposing.
pub fn[Entry] UndoStack::peek_redo(self : UndoStack[Entry]) -> Entry? {
  if !self.can_redo() {
    return None
  }
  match self.redo[self.redo.length() - 1] {
    Some(slot) => Some(slot.entry)
    None => None
  }
}

///|
/// Returns the configured maximum number of undo entries (`>= 0`).
pub fn[Entry] UndoStack::max_entries(self : UndoStack[Entry]) -> Int32 {
  self.max_entries
}

///|
/// Returns `true` if the stack and its bound scope are active (neither
/// disposed nor currently disposing).
pub fn[Entry] UndoStack::is_alive(self : UndoStack[Entry]) -> Bool {
  self.is_active()
}

///|
/// Returns `true` if the stack has been disposed.
pub fn[Entry] UndoStack::is_disposed(self : UndoStack[Entry]) -> Bool {
  self.disposed
}

///|
/// Captures a point-in-time `UndoDiagnostics` snapshot of this stack.
pub fn[Entry] UndoStack::diagnostics(
  self : UndoStack[Entry],
) -> UndoDiagnostics {
  let retained_undo_entries = if self.disposed {
    0
  } else {
    self.undo.length() - self.undo_head
  }
  let retained_redo_entries = if self.disposed {
    0
  } else {
    self.redo.length()
  }
  let stack_closures = (match self.coalesce {
      Some(_) => 1
      None => 0
    }) +
    (match self.on_release {
      Some(_) => 1
      None => 0
    })
  let active = self.is_active()
  {
    alive: active,
    active_scope: active,
    retained_undo_entries,
    retained_redo_entries,
    retained_closures: retained_undo_entries +
    retained_redo_entries +
    stack_closures,
    replaying: self.replaying,
    evicted_entries: self.evicted_entries,
    coalesced_entries: self.coalesced_entries,
  }
}
