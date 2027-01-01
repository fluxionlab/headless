///|
priv struct WbRow {
  id : String
  label : String
}

///|
fn wb_row(id : String, label : String) -> WbRow {
  { id, label, }
}

///|
test "M-01.1 [WB / R-02]: batch_seq overflow while diverged preserves touched vs untouched update tracking and cursor buffers clear cleanly" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let source = owner.with_scope(() => {
    @delta.rx_list(rt, [
      wb_row("a", "A0"),
      wb_row("b", "B0"),
      wb_row("c", "C0"),
    ])
  })
  let updates : Array[(String, String, Int32)] = []
  let rec = KeyedReconciler::try_new(
    rt,
    owner~,
    source~,
    key_of=fn(r) { r.id },
    mount=fn(_) { () },
    on_update=fn(k, v, idx) { updates.push((k, v.label, idx)) },
  ).unwrap()

  // Advance batch_seq near Int32::MAX before diverging.
  rec.batch_seq = 2147483646
  // Diverging batch runs at epoch = 2147483647, diverge_base_epoch = 2147483646:
  // updates "a" to A1 and appends duplicate "a". "b" and "c" remain untouched (epoch 0).
  rt.batch(fn() {
    source.set(0, wb_row("a", "A1"))
    source.push(wb_row("a", "A_DUP"))
  })
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.cursor_keys.length(), 4)
  assert_eq(rec.cursor_items.length(), 4)
  assert_eq(rec.cursor_epochs.length(), 4)
  assert_eq(rec.batch_seq, 2147483647)

  // Next batch triggers batch_seq == 2147483647 overflow normalization while diverged!
  // Also test InvalidPatch on the overflowed batch: normalization persists cleanly,
  // cursor is rolled back to [a(A1), b(B0), c(C0), a(A_DUP)], and "a" stays marked touched!
  assert_true(
    rec.apply_patches([
      @delta.ListPatch::SetAt(
        index=99,
        old_value=wb_row("x", "x"),
        new_value=wb_row("y", "y"),
      ),
    ])
    is Err(InvalidPatch(_)),
  )
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.diverge_base_epoch, 0)
  assert_eq(rec.cursor_epochs, [1, 0, 0, 1])

  // Force another overflow right before the healing batch, updating "c" to C1 and popping dup "a".
  rec.batch_seq = 2147483647
  rt.batch(fn() {
    source.set(2, wb_row("c", "C1"))
    ignore(source.pop())
  })
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys(), ["a", "b", "c"])
  // "a" (touched before overflow) and "c" (touched during healing) update; untouched "b" has ZERO spurious update!
  assert_eq(updates, [("a", "A1", 0), ("c", "C1", 2)])
  // Cursor buffers must be completely empty after healing (zero Perceus RC retention).
  assert_eq(rec.cursor_keys.length(), 0)
  assert_eq(rec.cursor_items.length(), 0)
  assert_eq(rec.cursor_epochs.length(), 0)
  assert_eq(rec.diverge_base_epoch, 0)

  // Diverge again and dispose directly: cursor buffers must be emptied on cleanup.
  source.push(wb_row("b", "B_DUP"))
  assert_false(rec.is_cursor_in_sync())
  assert_eq(rec.cursor_keys.length(), 4)
  rec.dispose()
  assert_true(rec.is_cursor_in_sync())
  assert_eq(rec.keys.capacity(), 0)
  assert_eq(rec.items.capacity(), 0)
  assert_eq(rec.slot_epoch.capacity(), 0)
  assert_eq(rec.cursor_keys.length(), 0)
  assert_eq(rec.cursor_keys.capacity(), 0)
  assert_eq(rec.cursor_items.length(), 0)
  assert_eq(rec.cursor_items.capacity(), 0)
  assert_eq(rec.cursor_epochs.length(), 0)
  assert_eq(rec.cursor_epochs.capacity(), 0)
  assert_eq(rec.diverge_base_epoch, 0)
  assert_true(rec.diagnostics().is_clean())

  owner.dispose()
  assert_true(rt.diagnostics().is_clean())
}
