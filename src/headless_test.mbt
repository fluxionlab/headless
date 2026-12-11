///|
test "virtualizer extreme-value hardening: million rows, NaN, Infinity, Int32::MAX overscan, and overscroll" {
  // 1. 1,000,000 rows * 40px = 40,000,000px (> f32 24-bit mantissa precision limit)
  let range = @headless.compute_fixed_virtual_range(
    1_000_000,
    40.0,
    36_000_000.0,
    400.0,
    overscan=1,
  )
  assert_eq(range.start_index, 899_999)
  assert_eq(range.end_index, 900_011)
  assert_eq(range.total_size_px, 40_000_000.0)

  // 2. Overscan = Int32::MAX or +Infinity viewport MUST clamp to [0, item_count) without signed wrap-around!
  let inf = 1.0 / 0.0
  let nan = 0.0 / 0.0
  let full_inf = @headless.compute_fixed_virtual_range(100, 32.0, 64.0, inf)
  assert_eq(full_inf.start_index, 0)
  assert_eq(full_inf.end_index, 100)
  let full_overscan = @headless.compute_fixed_virtual_range(
    100,
    32.0,
    64.0,
    128.0,
    overscan=2147483647,
  )
  assert_eq(full_overscan.start_index, 0)
  assert_eq(full_overscan.end_index, 100)

  // 3. NaN inputs must never poison indices or return NaN offsets
  let nan_item = @headless.compute_fixed_virtual_range(100, nan, 64.0, 128.0)
  assert_eq(nan_item.start_index, 0)
  assert_eq(nan_item.end_index, 0)
  assert_false(nan_item.offset_px.is_nan())
  let nan_scroll = @headless.compute_fixed_virtual_range(
    100,
    32.0,
    nan,
    128.0,
    overscan=0,
  )
  assert_eq(nan_scroll.start_index, 0)
  assert_eq(nan_scroll.end_index, 4)

  // 4. Rubber-band overscroll past bottom (`scroll == total_size`) keeps bottom viewport mounted
  let bottom = @headless.compute_fixed_virtual_range(
    100,
    32.0,
    3200.0,
    128.0,
    overscan=0,
  )
  assert_eq(bottom.start_index, 96)
  assert_eq(bottom.end_index, 100)

  // 5. Fractional item size `0.1 * 3` must not over-count by 1 row due to IEEE-754 jitter
  let frac = @headless.compute_fixed_virtual_range(
    10,
    0.1,
    0.0,
    0.3,
    overscan=0,
  )
  assert_eq(frac.start_index, 0)
  assert_eq(frac.end_index, 3)
}

///|
test "scoped HistoryStack re-entrancy guard, FieldState commit_initial, ColumnSpec pin, and dual RetainedDiagnostics" {
  let rt = @delta.Runtime::new()
  let tracker = @headless.new_tracker()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let count = @delta.atom(rt, 10)
    let history = @headless.new_history(rt, tracker~)
    // Auto-recorder listening to `count` changes: MUST be suppressed during `undo()`/`redo()`!
    let _sub = @delta.on_change(rt, count, (old_v, new_v) => {
      if !history.is_replaying() {
        history.record(
          @headless.new_undo_command(undo=() => count.set(old_v), redo=() => {
            count.set(new_v)
          }),
        )
      }
    })
    count.set(25)
    assert_true(history.can_undo().peek())
    assert_eq(tracker.diagnostics().retained_history_commands, 1)
    assert_true(history.undo())
    assert_eq(count.peek(), 10)
    // `future` must NOT have been wiped during `undo()`!
    assert_true(history.can_redo().peek())
    assert_true(history.redo())
    assert_eq(count.peek(), 25)

    let field = @headless.new_field(
      rt,
      "",
      s => if s.is_empty() { Some("required") } else { None },
      tracker~,
    )
    assert_false(field.dirty.peek())
    field.value.set("moonbit")
    assert_true(field.dirty.peek())
    // Re-baseline after form save without tearing down bindings
    field.commit_initial()
    assert_false(field.dirty.peek())
    field.value.set("draft")
    assert_true(field.dirty.peek())
    field.reset()
    assert_eq(field.value.peek(), "moonbit")
    assert_false(field.dirty.peek())

    let col = @headless.new_column(rt, "price", 120.0, tracker~)
    assert_eq(col.pin.peek(), Unpinned)
    col.pin.set(PinLeft)
    assert_eq(col.pin.peek(), PinLeft)
    assert_eq(tracker.diagnostics().active_instances, 3)
  })
  scope.dispose()
  assert_true(tracker.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
