///|
/// Retained-memory diagnostics for `fluxionlab/headless`, fulfilling Seam
/// Contract §3.5 alongside `@delta.Runtime::diagnostics()`.
#derive(Eq, Debug)
pub struct RetainedDiagnostics {
  active_instances : Int32
  retained_history_commands : Int32
  created_instances : Int32
}

///|
pub fn RetainedDiagnostics::is_clean(self : RetainedDiagnostics) -> Bool {
  self.active_instances == 0 && self.retained_history_commands == 0
}

///|
/// Lifecycle and retained-closure counter shared across headless projections,
/// history stacks, and form models in a session.
pub struct HeadlessTracker {
  priv mut active_instances : Int32
  priv mut retained_history_commands : Int32
  priv mut created_instances : Int32
}

///|
pub fn HeadlessTracker::new() -> HeadlessTracker {
  {
    active_instances: 0,
    retained_history_commands: 0,
    created_instances: 0,
  }
}

///|
pub fn HeadlessTracker::on_instance_created(self : HeadlessTracker) -> Unit {
  self.active_instances += 1
  self.created_instances += 1
}

///|
pub fn HeadlessTracker::on_instance_disposed(self : HeadlessTracker) -> Unit {
  if self.active_instances > 0 {
    self.active_instances -= 1
  }
}

///|
pub fn HeadlessTracker::adjust_history_commands(
  self : HeadlessTracker,
  delta : Int32,
) -> Unit {
  let next = self.retained_history_commands + delta
  self.retained_history_commands = if next < 0 { 0 } else { next }
}

///|
pub fn HeadlessTracker::diagnostics(
  self : HeadlessTracker,
) -> RetainedDiagnostics {
  {
    active_instances: self.active_instances,
    retained_history_commands: self.retained_history_commands,
    created_instances: self.created_instances,
  }
}
