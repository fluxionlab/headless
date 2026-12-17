///|
fn[Entry] assert_no_retained_slots_before_head(stack : UndoStack[Entry]) -> Unit raise {
  assert_true(stack.undo_head >= 0)
  assert_true(stack.undo_head <= stack.undo.length())
  for i = 0; i < stack.undo_head; i = i + 1 {
    assert_true(stack.undo[i] is None)
  }
  for i = stack.undo_head; i < stack.undo.length(); i = i + 1 {
    assert_true(stack.undo[i] is Some(_))
  }
  for i = 0; i < stack.redo.length(); i = i + 1 {
    assert_true(stack.redo[i] is Some(_))
  }
}

///|
test "wb: evicted slots in 0..<undo_head are cleared to None immediately before compaction" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let released : Array[Int32] = []
  let stack = match
    UndoStack::try_new(
      rt,
      owner~,
      max_entries=4,
      on_release=(x : Int32) => released.push(x),
    ) {
    Some(s) => s
    None => fail("expected UndoStack")
  }
  // Push 4 items (full, undo_head == 0)
  for i = 1; i <= 4; i = i + 1 {
    assert_true(stack.push(i))
  }
  assert_eq(stack.undo_head, 0)
  assert_eq(stack.undo.length(), 4)
  assert_no_retained_slots_before_head(stack)

  // Push 5th item -> evicts 1, undo_head becomes 1 (no compaction yet since 1 < 4 and 1 < 4)
  assert_true(stack.push(5))
  assert_eq(stack.undo_head, 1)
  assert_eq(stack.undo.length(), 5)
  assert_eq(released, [1])
  assert_no_retained_slots_before_head(stack)

  // Push 6th item -> evicts 2, undo_head becomes 2 (still < 4, 2 < 4)
  assert_true(stack.push(6))
  assert_eq(stack.undo_head, 2)
  assert_eq(stack.undo.length(), 6)
  assert_eq(released, [1, 2])
  assert_no_retained_slots_before_head(stack)

  // Push 7th item -> evicts 3, undo_head becomes 3 (still < 4, 3 < 4)
  assert_true(stack.push(7))
  assert_eq(stack.undo_head, 3)
  assert_eq(stack.undo.length(), 7)
  assert_eq(released, [1, 2, 3])
  assert_no_retained_slots_before_head(stack)

  // Push 8th item -> evicts 4, undo_head reaches 4 == max_entries -> compacts!
  assert_true(stack.push(8))
  assert_eq(stack.undo_head, 0)
  assert_eq(stack.undo.length(), 4)
  assert_eq(released, [1, 2, 3, 4])
  assert_no_retained_slots_before_head(stack)

  owner.dispose()
  assert_eq(stack.undo.length(), 0)
  assert_eq(stack.undo_head, 0)
  assert_eq(stack.redo.length(), 0)
  assert_true(stack.coalesce is None)
  assert_true(stack.on_release is None)
  assert_true(stack.scope is None)
  assert_eq(released, [1, 2, 3, 4, 5, 6, 7, 8])
  assert_true(stack.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb: redo eviction clears slot and updates state before invoking on_release (N-03)" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let released : Array[Int32] = []
  let observed_ok = Ref(false)
  let stack_ref : Ref[UndoStack[Int32]?] = Ref(None)
  let stack = match
    UndoStack::try_new(
      rt,
      owner~,
      max_entries=2,
      on_release=(x : Int32) => {
        released.push(x)
        match stack_ref.val {
          Some(s) => {
            // Verify internal state is already updated and 0..<undo_head has no Some slots
            let mut head_clean = true
            for i = 0; i < s.undo_head; i = i + 1 {
              if !(s.undo[i] is None) {
                head_clean = false
              }
            }
            if head_clean && s.undo_len() == 2 && s.is_replaying() {
              observed_ok.val = true
            }
            // Attempt reentrant mutations inside on_release during redo (once, to avoid
            // infinite recursion if reentrancy guard were ever broken)
            if released.length() == 1 {
              s.clear()
              let _ = s.push(999)
            }
          }
          None => ()
        }
      },
    ) {
    Some(s) => s
    None => fail("expected UndoStack")
  }
  stack_ref.val = Some(stack)
  assert_true(stack.push(10))
  assert_true(stack.push(20))
  // Whitebox setup: inject a redo slot while undo is already at max_entries=2
  // to directly exercise redo -> undo max_entries eviction and N-03 ordering.
  stack.redo.push(Some({ entry: 30, timestamp_ms: None, coalesce_key: None }))
  let applied : Array[Int32] = []
  assert_true(stack.redo((e : Int32) => applied.push(e)))
  assert_true(observed_ok.val)
  assert_eq(released, [10])
  assert_eq(applied, [30])
  assert_eq(stack.undo_len(), 2)
  assert_eq(stack.redo_len(), 0)
  assert_eq(stack.diagnostics().evicted_entries, 1)
  assert_no_retained_slots_before_head(stack)

  // Also test on_release calling dispose() during redo eviction (zero double-release)
  let released2 : Array[Int32] = []
  let stack2_ref : Ref[UndoStack[Int32]?] = Ref(None)
  let stack2 = match
    UndoStack::try_new(
      rt,
      owner~,
      max_entries=2,
      on_release=(x : Int32) => {
        released2.push(x)
        match stack2_ref.val {
          Some(s) => s.dispose()
          None => ()
        }
      },
    ) {
    Some(s) => s
    None => fail("expected UndoStack")
  }
  stack2_ref.val = Some(stack2)
  assert_true(stack2.push(1))
  assert_true(stack2.push(2))
  stack2.redo.push(Some({ entry: 3, timestamp_ms: None, coalesce_key: None }))
  let applied2 : Array[Int32] = []
  assert_false(stack2.redo((e : Int32) => applied2.push(e)))
  // Entry 1 was evicted, then dispose released remaining [2, 3] once each; apply skipped
  assert_eq(released2, [1, 2, 3])
  assert_eq(applied2, [])
  assert_false(stack2.is_replaying())
  assert_true(stack2.diagnostics().is_clean())

  stack_ref.val = None
  stack2_ref.val = None
  owner.dispose()
  assert_true(stack.diagnostics().is_clean())
  assert_true(stack2.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb: CoalesceWindow and UndoSlot never store NaN or Infinity (N-01)" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  let s_none : UndoStack[Int32] = match UndoStack::try_new(rt, owner~) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(s_none.coalesce_window is CoalesceWindow::Unbounded)

  let s_valid : UndoStack[Int32] = match
    UndoStack::try_new(rt, owner~, coalesce_window_ms=250.0) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(s_valid.coalesce_window is CoalesceWindow::Bounded(250.0))

  let s_nan : UndoStack[Int32] = match
    UndoStack::try_new(rt, owner~, coalesce_window_ms=nan) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(s_nan.coalesce_window is CoalesceWindow::Disabled)

  let s_pinf : UndoStack[Int32] = match
    UndoStack::try_new(rt, owner~, coalesce_window_ms=pos_inf) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(s_pinf.coalesce_window is CoalesceWindow::Disabled)

  let s_ninf : UndoStack[Int32] = match
    UndoStack::try_new(rt, owner~, coalesce_window_ms=neg_inf) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(s_ninf.coalesce_window is CoalesceWindow::Disabled)

  let s_neg : UndoStack[Int32] = match
    UndoStack::try_new(rt, owner~, coalesce_window_ms=-0.5) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(s_neg.coalesce_window is CoalesceWindow::Disabled)

  // Non-finite timestamps passed to push are normalized to None
  assert_true(s_valid.push(1, timestamp_ms=nan))
  assert_true(s_valid.push(2, timestamp_ms=pos_inf))
  assert_true(s_valid.push(3, timestamp_ms=neg_inf))
  for i = 0; i < s_valid.undo.length(); i = i + 1 {
    match s_valid.undo[i] {
      Some(slot) => assert_true(slot.timestamp_ms is None)
      None => fail("expected Some")
    }
  }

  owner.dispose()
  assert_true(s_none.diagnostics().is_clean())
  assert_true(s_valid.diagnostics().is_clean())
  assert_true(s_nan.diagnostics().is_clean())
  assert_true(s_pinf.diagnostics().is_clean())
  assert_true(s_ninf.diagnostics().is_clean())
  assert_true(s_neg.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb: clear and dispose zero all internal arrays and closure slots" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let released : Array[Int32] = []
  let stack = match
    UndoStack::try_new(
      rt,
      owner~,
      coalesce=(a : Int32, b : Int32) => Some(a + b),
      on_release=(x : Int32) => released.push(x),
    ) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(stack.push(1))
  stack.break_coalescing()
  assert_true(stack.push(2))
  assert_true(stack.undo(_ => ()))
  assert_eq(stack.undo.length(), 1)
  assert_eq(stack.redo.length(), 1)

  stack.clear()
  assert_eq(stack.undo.length(), 0)
  assert_eq(stack.undo_head, 0)
  assert_eq(stack.redo.length(), 0)
  assert_true(stack.coalesce is Some(_))
  assert_true(stack.on_release is Some(_))
  assert_true(stack.scope is Some(_))
  assert_eq(released, [1, 2])

  stack.dispose()
  assert_true(stack.disposed)
  assert_eq(stack.undo.length(), 0)
  assert_eq(stack.redo.length(), 0)
  assert_true(stack.coalesce is None)
  assert_true(stack.on_release is None)
  assert_true(stack.scope is None)
  assert_true(stack.diagnostics().is_clean())

  owner.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb P1-1: break_coalescing is a no-op during cross-sibling DISPOSING window and liveness clears on dispose" {
  let rt = @delta.Runtime::new()
  let parent = rt.create_scope()
  let stack = match UndoStack::try_new(rt, owner=parent) {
    Some(s) => s
    None => fail("expected UndoStack")
  }
  assert_true(stack.push(1))
  assert_true(stack.can_coalesce)

  let sibling = rt.try_create_child_scope(owner=parent).unwrap()
  let mut can_coalesce_after = false
  let mut alive_in_window = true
  sibling.on_cleanup(() => {
    alive_in_window = stack.is_alive()
    stack.break_coalescing()
    can_coalesce_after = stack.can_coalesce
  })
  parent.dispose()

  assert_false(alive_in_window)
  assert_true(can_coalesce_after)
  assert_true(stack.scope is None)
  assert_true(stack.liveness is None)
  assert_true(stack.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb: REQ-3 merge-triggered dispose with retained redo releases every entry exactly once" {
  let rt = @delta.Runtime::new()

  for dispose_via_owner in [false, true] {
    let owner = rt.create_scope()
    let released : Array[Int32] = []
    let stack = match
      UndoStack::try_new(
        rt,
        owner~,
        max_entries=5,
        on_release=(x : Int32) => released.push(x),
      ) {
      Some(s) => s
      None => fail("expected UndoStack")
    }
    assert_true(stack.push(10))
    stack.break_coalescing()
    assert_true(stack.push(20))
    // Whitebox inject a retained redo slot while can_coalesce == true to verify
    // that merge-triggered disposal never drops redo entries' on_release callbacks.
    stack.redo.push(Some({ entry: 30, timestamp_ms: None, coalesce_key: None }))
    assert_true(stack.can_coalesce)

    let mut can_coalesce_after_blocked_break = false
    let mut saw_coalescing_true = false
    let push_ok = stack.push(40, coalesce=(a, b) => {
      saw_coalescing_true = stack.coalescing
      stack.break_coalescing()
      can_coalesce_after_blocked_break = stack.can_coalesce
      if dispose_via_owner {
        owner.dispose()
      } else {
        stack.dispose()
      }
      Some(a + b)
    })

    assert_false(push_ok)
    assert_true(saw_coalescing_true)
    assert_false(stack.coalescing)
    assert_true(can_coalesce_after_blocked_break)
    // Every retained entry [10, 20, 30] must be released exactly once; neither 40 nor 60 resurrected.
    assert_eq(released, [10, 20, 30])
    assert_eq(stack.undo.length(), 0)
    assert_eq(stack.redo.length(), 0)
    assert_true(stack.diagnostics().is_clean())
    if !dispose_via_owner {
      owner.dispose()
    }
  }

  assert_true(rt.diagnostics().is_clean())
}
