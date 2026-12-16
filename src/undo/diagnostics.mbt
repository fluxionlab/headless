///|
/// Point-in-time lifecycle and retention snapshot of an `UndoStack`.
///
/// After disposal, `is_clean()` must return `true` alongside
/// `@delta.Runtime::diagnostics().is_clean()`, guaranteeing zero retained
/// entries, closures, or active child scopes.
#derive(Eq, Debug)
pub struct UndoDiagnostics {
  alive : Bool
  active_scope : Bool
  retained_undo_entries : Int32
  retained_redo_entries : Int32
  retained_closures : Int32
  replaying : Bool
  evicted_entries : Int32
  coalesced_entries : Int32
}

///|
/// Returns `true` when the stack is disposed, its child scope is inactive,
/// replay is not active, and all retained entry and closure counts are `0`.
pub fn UndoDiagnostics::is_clean(self : UndoDiagnostics) -> Bool {
  !self.alive &&
  !self.active_scope &&
  self.retained_undo_entries == 0 &&
  self.retained_redo_entries == 0 &&
  self.retained_closures == 0 &&
  !self.replaying
}
