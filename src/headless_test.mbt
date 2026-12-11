///|
test "million-row Double virtualizer, undo history, form state, and zero-leak cleanup" {
  // 1,000,000 rows * 40px = 40,000,000px (> f32 24-bit mantissa precision limit 16,777,216px)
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
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let count = @delta.atom(rt, 10)
    let history = @headless.new_history(rt)
    count.set(25)
    history.record(
      @history.UndoCommand::new(undo=() => count.set(10), redo=() => {
        count.set(25)
      }),
    )
    assert_true(history.can_undo().peek())
    assert_true(history.undo())
    assert_eq(count.peek(), 10)
    assert_true(history.redo())
    assert_eq(count.peek(), 25)
    let field = @headless.new_field(rt, "", s => {
      if s.is_empty() {
        Some("required")
      } else {
        None
      }
    })
    assert_false(field.dirty.peek())
    assert_eq(field.error.peek(), Some("required"))
    field.value.set("moonbit")
    assert_true(field.dirty.peek())
    assert_eq(field.error.peek(), None)
  })
  scope.dispose()
  assert_true(rt.diagnostics().is_clean())
}
