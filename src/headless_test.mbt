///|
test "workspace smoke check with @delta runtime" {
  let rt = @delta.Runtime::new()
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let items = @delta.rx_list(rt, [1, 2, 3])
    assert_eq(items.peek_length(), 3)
  })
  scope.dispose()
  assert_eq(@headless.version(), "0.1.0")
  assert_true(rt.diagnostics().is_clean())
}
