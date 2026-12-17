///|
suberror ReplayTestError {
  Boom(String)
}

///|
#derive(Eq, Debug)
priv struct TextEdit {
  before : String
  after : String
}

///|
priv struct CyclicCommand {
  id : Int32
  undo_fn : () -> Unit
  redo_fn : () -> Unit
}

///|
test "try_new rejects missing, disposed, DISPOSING, cross-runtime, and recycled parent scopes with zero allocation" {
  let rt = @delta.Runtime::new()
  let rt_other = @delta.Runtime::new()

  // 1. Missing active scope (omitted owner)
  let d0 = rt.diagnostics()
  let none_missing : @undo.UndoStack[Int32]? = @undo.UndoStack::try_new(rt)
  assert_true(none_missing is None)
  assert_eq(rt.diagnostics(), d0)

  // 2. Inside without_owner while an outer scope is active
  let outer = rt.create_scope()
  let mut none_without_owner : @undo.UndoStack[Int32]? = None
  let mut d_before_without : @delta.RetainedDiagnostics? = None
  let mut d_after_without : @delta.RetainedDiagnostics? = None
  outer.with_scope(() => {
    rt.without_owner(() => {
      d_before_without = Some(rt.diagnostics())
      none_without_owner = @undo.UndoStack::try_new(rt)
      d_after_without = Some(rt.diagnostics())
    })
  })
  assert_true(none_without_owner is None)
  assert_eq(d_before_without, d_after_without)

  // 3. Cross-runtime foreign owner
  let foreign_owner = rt_other.create_scope()
  let d_rt_before = rt.diagnostics()
  let d_other_before = rt_other.diagnostics()
  let none_foreign : @undo.UndoStack[Int32]? = @undo.UndoStack::try_new(
    rt,
    owner=foreign_owner,
  )
  assert_true(none_foreign is None)
  assert_eq(rt.diagnostics(), d_rt_before)
  assert_eq(rt_other.diagnostics(), d_other_before)
  foreign_owner.dispose()
  assert_true(rt_other.diagnostics().is_clean())

  // 4. Already-disposed parent owner (even while another scope is active!)
  let dead = rt.create_scope()
  dead.dispose()
  let d_dead_before = rt.diagnostics()
  let mut none_dead_in_active : @undo.UndoStack[Int32]? = None
  outer.with_scope(() => {
    none_dead_in_active = @undo.UndoStack::try_new(rt, owner=dead)
  })
  assert_true(none_dead_in_active is None)
  assert_eq(rt.diagnostics(), d_dead_before)

  // 5. Recycled/reallocated parent scope slot (stale generation ABA check)
  let recycled_new = rt.create_scope()
  let d_aba_before = rt.diagnostics()
  let none_stale : @undo.UndoStack[Int32]? = @undo.UndoStack::try_new(
    rt,
    owner=dead,
  )
  assert_true(none_stale is None)
  assert_eq(rt.diagnostics(), d_aba_before)
  recycled_new.dispose()

  // 6. DISPOSING parent scope (attempting try_new inside parent's on_cleanup)
  let disposing_parent = rt.create_scope()
  let mut attempted_disposing = false
  let mut disposing_result_is_none = false
  let mut created_before_disposing : Int32 = -1
  let mut created_after_disposing : Int32 = -1
  disposing_parent.on_cleanup(() => {
    attempted_disposing = true
    created_before_disposing = rt.diagnostics().created_scopes
    let res : @undo.UndoStack[Int32]? = @undo.UndoStack::try_new(
      rt,
      owner=disposing_parent,
    )
    created_after_disposing = rt.diagnostics().created_scopes
    disposing_result_is_none = res is None
  })
  disposing_parent.dispose()
  assert_true(attempted_disposing)
  assert_true(disposing_result_is_none)
  assert_eq(created_before_disposing, created_after_disposing)

  // 7. Implicit active scope succeeds (including during pause_collect_child)
  let mut implicit_stack : @undo.UndoStack[Int32]? = None
  outer.with_scope(() => {
    rt.pause_collect_child()
    implicit_stack = @undo.UndoStack::try_new(rt)
    rt.resume_collect_child()
  })
  let stack = match implicit_stack {
    Some(s) => s
    None => fail("expected UndoStack attached to active scope")
  }
  assert_true(stack.is_alive())
  assert_false(stack.is_disposed())
  assert_eq(stack.max_entries(), 100)
  assert_true(stack.push(42))
  assert_eq(stack.peek_undo(), Some(42))

  // Disposing outer automatically disposes implicit child stack
  outer.dispose()
  assert_false(stack.is_alive())
  assert_true(stack.is_disposed())
  assert_true(stack.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())

  // Post-dispose operations are safely rejected / no-op
  assert_false(stack.push(99))
  assert_false(stack.undo(_ => ()))
  assert_false(stack.redo(_ => ()))
  assert_eq(stack.peek_undo(), None)
  assert_eq(stack.peek_redo(), None)
  assert_eq(stack.undo_len(), 0)
  assert_eq(stack.redo_len(), 0)
  assert_false(stack.can_undo())
  assert_false(stack.can_redo())
  stack.clear()
  stack.break_coalescing()
  stack.dispose()
  // 8. Sibling on_cleanup calling stack.dispose() while parent is DISPOSING (idempotent)
  let sibling_owner = rt.create_scope()
  let rel_sib : Array[Int32] = []
  let sib_stack = match
    @undo.UndoStack::try_new(
      rt,
      owner=sibling_owner,
      on_release=x => rel_sib.push(x),
    ) {
    Some(s) => s
    None => fail("expected sib_stack")
  }
  assert_true(sib_stack.push(7))
  sibling_owner.on_cleanup(() => sib_stack.dispose())
  sibling_owner.dispose()
  assert_eq(rel_sib, [7])
  assert_true(sib_stack.diagnostics().is_clean())

  // 9. Empty undo / redo do not invoke apply and return false
  let empty_owner = rt.create_scope()
  let empty_stack : @undo.UndoStack[Int32] = match
    @undo.UndoStack::try_new(rt, owner=empty_owner) {
    Some(s) => s
    None => fail("expected empty_stack")
  }
  let mut apply_called = false
  assert_false(empty_stack.undo(_ => apply_called = true))
  assert_false(empty_stack.redo(_ => apply_called = true))
  assert_false(apply_called)
  let d_empty = empty_stack.diagnostics()
  assert_eq(d_empty, empty_stack.diagnostics())
  assert_true(d_empty.alive)
  assert_true(d_empty.active_scope)
  assert_eq(d_empty.retained_undo_entries, 0)
  assert_eq(d_empty.retained_redo_entries, 0)
  assert_eq(d_empty.retained_closures, 0)
  assert_false(d_empty.replaying)
  assert_eq(d_empty.evicted_entries, 0)
  assert_eq(d_empty.coalesced_entries, 0)
  debug_inspect(
    d_empty,
    content=(
      #|{
      #|  alive: true,
      #|  active_scope: true,
      #|  retained_undo_entries: 0,
      #|  retained_redo_entries: 0,
      #|  retained_closures: 0,
      #|  replaying: false,
      #|  evicted_entries: 0,
      #|  coalesced_entries: 0,
      #|}
    ),
  )
  empty_owner.dispose()
  assert_true(empty_stack.diagnostics().is_clean())
  assert_not_eq(d_empty, empty_stack.diagnostics())

  assert_true(rt.diagnostics().is_clean())
}

///|
test "coalescing: stack-level vs per-push override, coalesce_key, sliding window, and N-01 invalid windows" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let merge_text = (prev : TextEdit, next : TextEdit) => {
    if prev.after == next.before {
      Some({ before: prev.before, after: next.after })
    } else {
      None
    }
  }

  // A. Unbounded window (coalesce_window_ms = None) + coalesce_key + override
  let released_a : Array[TextEdit] = []
  let stack_a = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      coalesce=merge_text,
      on_release=e => released_a.push(e),
    ) {
    Some(s) => s
    None => fail("expected stack_a")
  }
  assert_true(
    stack_a.push({ before: "", after: "a" }, coalesce_key="typing"),
  )
  // Matching key coalesces in-place (no on_release!)
  assert_true(
    stack_a.push({ before: "a", after: "ab" }, coalesce_key="typing"),
  )
  assert_eq(stack_a.undo_len(), 1)
  assert_eq(stack_a.peek_undo(), Some({ before: "", after: "ab" }))
  assert_eq(stack_a.diagnostics().coalesced_entries, 1)
  assert_eq(released_a.length(), 0)

  // Different key does not coalesce
  assert_true(
    stack_a.push({ before: "ab", after: "abc" }, coalesce_key="paste"),
  )
  assert_eq(stack_a.undo_len(), 2)

  // One key Some, one None does not coalesce
  assert_true(stack_a.push({ before: "abc", after: "abcd" }))
  assert_eq(stack_a.undo_len(), 3)

  // Both None coalesces!
  assert_true(stack_a.push({ before: "abcd", after: "abcde" }))
  assert_eq(stack_a.undo_len(), 3)
  assert_eq(stack_a.peek_undo(), Some({ before: "abc", after: "abcde" }))

  // Per-push coalesce returning None overrides stack-level coalesce (does not fall back)
  assert_true(
    stack_a.push(
      { before: "abcde", after: "abcdef" },
      coalesce=(_, _) => None,
    ),
  )
  assert_eq(stack_a.undo_len(), 4)

  // Per-push coalesce returning Some overrides stack-level coalesce
  assert_true(
    stack_a.push(
      { before: "X", after: "Y" },
      coalesce=(prev, next) => Some({ before: prev.before, after: next.after }),
    ),
  )
  assert_eq(stack_a.undo_len(), 4)
  assert_eq(stack_a.peek_undo(), Some({ before: "abcde", after: "Y" }))

  // break_coalescing prevents next merge
  stack_a.break_coalescing()
  assert_true(stack_a.push({ before: "Y", after: "YZ" }))
  assert_eq(stack_a.undo_len(), 5)

  // undo and redo also break coalescing
  assert_true(stack_a.undo(_ => ()))
  assert_true(stack_a.redo(_ => ()))
  assert_true(stack_a.push({ before: "YZ", after: "YZ!" }))
  assert_eq(stack_a.undo_len(), 6)

  // B. Sliding finite window (500.0 ms)
  let stack_b = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      coalesce_window_ms=500.0,
      coalesce=merge_text,
    ) {
    Some(s) => s
    None => fail("expected stack_b")
  }
  assert_true(stack_b.push({ before: "", after: "h" }, timestamp_ms=100.0))
  // dt == 0.0 -> coalesces
  assert_true(stack_b.push({ before: "h", after: "he" }, timestamp_ms=100.0))
  // dt == 400.0 <= 500.0 -> coalesces & slides top timestamp to 500.0
  assert_true(stack_b.push({ before: "he", after: "hel" }, timestamp_ms=500.0))
  // dt == 500.0 <= 500.0 (exact boundary) -> coalesces & slides top timestamp to 1000.0
  assert_true(
    stack_b.push({ before: "hel", after: "hell" }, timestamp_ms=1000.0),
  )
  assert_eq(stack_b.undo_len(), 1)
  assert_eq(stack_b.peek_undo(), Some({ before: "", after: "hell" }))
  assert_eq(stack_b.diagnostics().coalesced_entries, 3)

  // dt == 500.1 > 500.0 -> does NOT coalesce
  assert_true(
    stack_b.push({ before: "hell", after: "hello" }, timestamp_ms=1500.1),
  )
  assert_eq(stack_b.undo_len(), 2)

  // dt < 0.0 (backwards timestamp) -> does NOT coalesce
  assert_true(
    stack_b.push({ before: "hello", after: "hello!" }, timestamp_ms=1400.0),
  )
  assert_eq(stack_b.undo_len(), 3)

  // Missing or NaN/+Inf/-Inf timestamp -> does NOT coalesce
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  assert_true(stack_b.push({ before: "hello!", after: "a" }))
  assert_eq(stack_b.undo_len(), 4)
  assert_true(stack_b.push({ before: "a", after: "b" }, timestamp_ms=nan))
  assert_eq(stack_b.undo_len(), 5)
  assert_true(stack_b.push({ before: "b", after: "c" }, timestamp_ms=pos_inf))
  assert_eq(stack_b.undo_len(), 6)
  assert_true(stack_b.push({ before: "c", after: "d" }, timestamp_ms=neg_inf))
  assert_eq(stack_b.undo_len(), 7)

  // C. Zero window (0.0 ms): only exact dt == 0.0 coalesces
  let stack_zero = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      coalesce_window_ms=0.0,
      coalesce=merge_text,
    ) {
    Some(s) => s
    None => fail("expected stack_zero")
  }
  assert_true(stack_zero.push({ before: "", after: "1" }, timestamp_ms=50.0))
  assert_true(stack_zero.push({ before: "1", after: "12" }, timestamp_ms=50.0))
  assert_eq(stack_zero.undo_len(), 1)
  assert_true(
    stack_zero.push({ before: "12", after: "123" }, timestamp_ms=50.001),
  )
  assert_eq(stack_zero.undo_len(), 2)

  // D. N-01: Explicitly invalid coalesce_window_ms disables coalescing completely
  let invalid_windows : Array[Double] = [nan, pos_inf, neg_inf, -1.0, -0.0001]
  for w in invalid_windows {
    let s = match
      @undo.UndoStack::try_new(
        rt,
        owner~,
        coalesce_window_ms=w,
        coalesce=merge_text,
      ) {
      Some(st) => st
      None => fail("expected stack for invalid window")
    }
    assert_true(
      s.push({ before: "", after: "a" }, timestamp_ms=10.0, coalesce_key="k"),
    )
    assert_true(
      s.push(
        { before: "a", after: "ab" },
        timestamp_ms=10.0,
        coalesce_key="k",
        coalesce=merge_text,
      ),
    )
    assert_eq(s.undo_len(), 2)
    assert_eq(s.diagnostics().coalesced_entries, 0)
    s.dispose()
    assert_true(s.diagnostics().is_clean())
  }

  // E. No coalesce function configured anywhere never coalesces
  let stack_no_fn = match @undo.UndoStack::try_new(rt, owner~) {
    Some(s) => s
    None => fail("expected stack_no_fn")
  }
  assert_true(stack_no_fn.push(1, coalesce_key="k"))
  assert_true(stack_no_fn.push(2, coalesce_key="k"))
  assert_eq(stack_no_fn.undo_len(), 2)

  owner.dispose()
  assert_true(stack_a.diagnostics().is_clean())
  assert_true(stack_b.diagnostics().is_clean())
  assert_true(stack_zero.diagnostics().is_clean())
  assert_true(stack_no_fn.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "bounded capacity (max_entries <= 0, 1, 3), redo truncation, clear, and on_release reentrancy" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // max_entries == 0 and negative
  for limit in [0, -1, -50] {
    let rel : Array[Int32] = []
    let s = match
      @undo.UndoStack::try_new(
        rt,
        owner~,
        max_entries=limit,
        on_release=x => rel.push(x),
      ) {
      Some(st) => st
      None => fail("expected zero-cap stack")
    }
    assert_eq(s.max_entries(), 0)
    assert_false(s.push(1))
    assert_eq(s.undo_len(), 0)
    assert_eq(s.redo_len(), 0)
    assert_eq(rel, [])
    s.dispose()
    assert_true(s.diagnostics().is_clean())
  }

  // max_entries == 1: coalescing at full capacity must NOT evict or call on_release
  let rel1 : Array[Int32] = []
  let s1 = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      max_entries=1,
      coalesce=(a : Int32, b : Int32) => if b == a + 100 {
        Some(a + b)
      } else {
        None
      },
      on_release=x => rel1.push(x),
    ) {
    Some(st) => st
    None => fail("expected s1")
  }
  assert_true(s1.push(1))
  assert_true(s1.push(101)) // coalesces in-place at max_entries=1 -> no eviction!
  assert_eq(s1.undo_len(), 1)
  assert_eq(s1.peek_undo(), Some(102))
  assert_eq(rel1, [])
  assert_eq(s1.diagnostics().evicted_entries, 0)
  assert_eq(s1.diagnostics().coalesced_entries, 1)
  assert_true(s1.push(2))
  assert_true(s1.push(3))
  assert_eq(s1.undo_len(), 1)
  assert_eq(s1.peek_undo(), Some(3))
  assert_eq(rel1, [102, 2])
  assert_eq(s1.diagnostics().evicted_entries, 2)

  // max_entries == 3 + redo truncation + clear
  let rel3 : Array[Int32] = []
  let s3 = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      max_entries=3,
      on_release=x => rel3.push(x),
    ) {
    Some(st) => st
    None => fail("expected s3")
  }
  assert_true(s3.push(1))
  assert_true(s3.push(2))
  assert_true(s3.push(3))
  assert_true(s3.undo(_ => ()))
  assert_true(s3.undo(_ => ()))
  assert_eq(s3.undo_len(), 1)
  assert_eq(s3.redo_len(), 2)
  assert_eq(s3.peek_redo(), Some(2))
  // New push truncates redo [3, 2] immediately and calls on_release
  assert_true(s3.push(4))
  assert_eq(s3.redo_len(), 0)
  assert_eq(s3.undo_len(), 2)
  assert_eq(rel3, [3, 2])
  assert_true(s3.push(5))
  assert_true(s3.push(6)) // evicts 1
  assert_eq(rel3, [3, 2, 1])
  assert_eq(s3.diagnostics().evicted_entries, 1)

  // on_release reentrancy during clear(): reentrant clear() + dispose() must not double-release
  let rel_re : Array[Int32] = []
  let re_ref : Ref[@undo.UndoStack[Int32]?] = Ref(None)
  let s_re = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      on_release=x => {
        rel_re.push(x)
        match re_ref.val {
          Some(st) => {
            // Reentrant clear & dispose while clear() is notifying released entries
            st.clear()
            if x == 10 {
              st.dispose()
            }
          }
          None => ()
        }
      },
    ) {
    Some(st) => st
    None => fail("expected s_re")
  }
  re_ref.val = Some(s_re)
  assert_true(s_re.push(10))
  assert_true(s_re.push(20))
  assert_true(s_re.undo(_ => ()))
  s_re.clear()
  // Every entry [10, 20] released exactly once despite reentrant clear() & dispose()
  assert_eq(rel_re, [10, 20])
  assert_true(s_re.is_disposed())
  assert_true(s_re.diagnostics().is_clean())

  // on_release reentrancy during dispose(): reentrant dispose/clear/push must not double-release
  let rel_disp : Array[Int32] = []
  let disp_ref : Ref[@undo.UndoStack[Int32]?] = Ref(None)
  let s_disp = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      on_release=x => {
        rel_disp.push(x)
        match disp_ref.val {
          Some(st) => {
            st.dispose()
            st.clear()
            let _ = st.push(999)
          }
          None => ()
        }
      },
    ) {
    Some(st) => st
    None => fail("expected s_disp")
  }
  disp_ref.val = Some(s_disp)
  assert_true(s_disp.push(100))
  assert_true(s_disp.push(200))
  assert_true(s_disp.undo(_ => ()))
  s_disp.dispose()
  assert_eq(rel_disp, [100, 200])
  assert_true(s_disp.diagnostics().is_clean())
  disp_ref.val = None

  // on_release reentrancy during push eviction: reentrant clear/dispose leaves zero double-release
  let rel_push_re : Array[Int32] = []
  let push_re_ref : Ref[@undo.UndoStack[Int32]?] = Ref(None)
  let s_push_re = match
    @undo.UndoStack::try_new(
      rt,
      owner~,
      max_entries=2,
      on_release=x => {
        rel_push_re.push(x)
        if x == 1 {
          match push_re_ref.val {
            Some(st) => st.clear()
            None => ()
          }
        }
      },
    ) {
    Some(st) => st
    None => fail("expected s_push_re")
  }
  push_re_ref.val = Some(s_push_re)
  assert_true(s_push_re.push(1))
  assert_true(s_push_re.push(2))
  assert_true(s_push_re.push(3)) // evicts 1 -> on_release(1) calls clear() -> releases 2, 3 once each
  assert_eq(rel_push_re, [1, 2, 3])
  assert_eq(s_push_re.undo_len(), 0)
  push_re_ref.val = None
  s_push_re.dispose()
  assert_true(s_push_re.diagnostics().is_clean())

  re_ref.val = None
  owner.dispose()
  assert_true(s1.diagnostics().is_clean())
  assert_true(s3.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "replay reentrancy guard, raise? recovery, and mid-replay OwnerScope/explicit disposal" {
  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()
  let stack = match @undo.UndoStack::try_new(rt, owner~) {
    Some(s) => s
    None => fail("expected stack")
  }
  assert_true(stack.push(1))
  assert_true(stack.push(2))

  // 1. Reentrant push / undo / redo / clear during undo & redo
  let mut saw_replaying_undo = false
  let mut reentrant_push_ok = true
  let mut reentrant_undo_ok = true
  let mut reentrant_redo_ok = true
  let mut post_transfer_ok = false
  assert_true(
    stack.undo(e => {
      assert_eq(e, 2)
      saw_replaying_undo = stack.is_replaying()
      post_transfer_ok = stack.undo_len() == 1 &&
        stack.redo_len() == 1 &&
        stack.peek_undo() == Some(1) &&
        stack.peek_redo() == Some(2)
      reentrant_push_ok = stack.push(99)
      reentrant_undo_ok = stack.undo(_ => ())
      reentrant_redo_ok = stack.redo(_ => ())
      stack.clear() // must be no-op while replaying
    }),
  )
  assert_true(saw_replaying_undo)
  assert_true(post_transfer_ok)
  assert_false(reentrant_push_ok)
  assert_false(reentrant_undo_ok)
  assert_false(reentrant_redo_ok)
  assert_false(stack.is_replaying())
  assert_eq(stack.undo_len(), 1)
  assert_eq(stack.redo_len(), 1)

  let mut saw_replaying_redo = false
  assert_true(
    stack.redo(e => {
      assert_eq(e, 2)
      saw_replaying_redo = stack.is_replaying()
      assert_false(stack.push(100))
      assert_false(stack.undo(_ => ()))
      assert_false(stack.redo(_ => ()))
      stack.clear()
    }),
  )
  assert_true(saw_replaying_redo)
  assert_false(stack.is_replaying())
  assert_eq(stack.undo_len(), 2)
  assert_eq(stack.redo_len(), 0)

  // 2. Exception safety (raise?) in undo and redo deterministically resets is_replaying()
  let mut caught_undo = false
  try {
    let _ = stack.undo(_ => raise Boom("undo failed"))
  } catch {
    Boom(_) => caught_undo = true
  }
  assert_true(caught_undo)
  assert_false(stack.is_replaying())
  assert_eq(stack.undo_len(), 1)
  assert_eq(stack.redo_len(), 1)

  let mut caught_redo = false
  try {
    let _ = stack.redo(_ => raise Boom("redo failed"))
  } catch {
    Boom(_) => caught_redo = true
  }
  assert_true(caught_redo)
  assert_false(stack.is_replaying())
  assert_eq(stack.undo_len(), 2)
  assert_eq(stack.redo_len(), 0)
  // Stack remains fully usable after exception
  assert_true(stack.push(3))
  assert_eq(stack.undo_len(), 3)

  // 3. Disposing parent OwnerScope mid-replay (inside undo) clears all slots including moved entry
  let rel_mid_undo : Array[Int32] = []
  let child_owner1 = rt.create_scope()
  let s_mid1 = match
    @undo.UndoStack::try_new(
      rt,
      owner=child_owner1,
      on_release=x => rel_mid_undo.push(x),
    ) {
    Some(s) => s
    None => fail("expected s_mid1")
  }
  assert_true(s_mid1.push(10))
  assert_true(s_mid1.push(20))
  assert_true(
    s_mid1.undo(e => {
      assert_eq(e, 20)
      child_owner1.dispose()
      assert_true(s_mid1.is_disposed())
      assert_eq(s_mid1.undo_len(), 0)
      assert_eq(s_mid1.redo_len(), 0)
    }),
  )
  assert_false(s_mid1.is_replaying())
  assert_eq(rel_mid_undo, [10, 20])
  assert_true(s_mid1.diagnostics().is_clean())

  // 4. Explicit stack.dispose() + raise mid-replay (inside redo) leaves zero retention & replaying=false
  let rel_mid_redo : Array[Int32] = []
  let child_owner2 = rt.create_scope()
  let s_mid2 = match
    @undo.UndoStack::try_new(
      rt,
      owner=child_owner2,
      on_release=x => rel_mid_redo.push(x),
    ) {
    Some(s) => s
    None => fail("expected s_mid2")
  }
  assert_true(s_mid2.push(30))
  assert_true(s_mid2.push(40))
  assert_true(s_mid2.undo(_ => ()))
  let mut caught_mid_redo = false
  try {
    let _ = s_mid2.redo(e => {
      assert_eq(e, 40)
      s_mid2.dispose()
      raise Boom("after dispose")
    })
  } catch {
    Boom(_) => caught_mid_redo = true
    _ => fail("unexpected error")
  }
  assert_true(caught_mid_redo)
  assert_false(s_mid2.is_replaying())
  assert_eq(rel_mid_redo, [30, 40])
  assert_true(s_mid2.diagnostics().is_clean())
  child_owner2.dispose()

  owner.dispose()
  assert_true(stack.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "simulated Perceus RC closure reference cycle releases cleanly on OwnerScope::dispose and explicit dispose" {
  let rt = @delta.Runtime::new()

  // Test both disposal paths: 0 = parent OwnerScope::dispose(), 1 = explicit stack.dispose()
  for mode = 0; mode < 2; mode = mode + 1 {
    let owner = rt.create_scope()
    let live_entries = Ref(0)
    let released_ids : Array[Int32] = []
    let replay_log : Array[String] = []
    let stack_holder : Ref[@undo.UndoStack[CyclicCommand]?] = Ref(None)

    let stack = match
      @undo.UndoStack::try_new(
        rt,
        owner~,
        max_entries=3,
        coalesce=(prev : CyclicCommand, next : CyclicCommand) => {
          // Only coalesce consecutive odd IDs into a combined command capturing stack_holder
          if prev.id % 2 == 1 && next.id == prev.id + 2 {
            // Merged entry represents 1 live slot; account for absorbed entry
            live_entries.val -= 1
            let merged_id = next.id
            Some({
              id: merged_id,
              undo_fn: () => {
                let _ = stack_holder.val
                replay_log.push("undo-merged-\{merged_id}")
              },
              redo_fn: () => {
                let _ = stack_holder.val
                replay_log.push("redo-merged-\{merged_id}")
              },
            })
          } else {
            None
          }
        },
        on_release=(cmd : CyclicCommand) => {
          live_entries.val -= 1
          released_ids.push(cmd.id)
        },
      ) {
      Some(s) => s
      None => fail("expected cyclic stack")
    }
    stack_holder.val = Some(stack)

    // Initial diagnostics: 0 entries + 2 stack closures (coalesce + on_release)
    let d_init = stack.diagnostics()
    assert_true(d_init.alive)
    assert_true(d_init.active_scope)
    assert_eq(d_init.retained_undo_entries, 0)
    assert_eq(d_init.retained_redo_entries, 0)
    assert_eq(d_init.retained_closures, 2)
    assert_false(d_init.is_clean())

    let make_cmd = (id : Int32) => {
      live_entries.val += 1
      let cmd : CyclicCommand = {
        id,
        undo_fn: () => {
          // Captures stack_holder -> creates UndoStack -> CyclicCommand -> closure -> stack_holder -> UndoStack cycle
          let rep = match stack_holder.val {
            Some(s) => s.is_replaying()
            None => false
          }
          replay_log.push("undo-\{id}-\{rep}")
        },
        redo_fn: () => {
          let rep = match stack_holder.val {
            Some(s) => s.is_replaying()
            None => false
          }
          replay_log.push("redo-\{id}-\{rep}")
        },
      }
      cmd
    }

    assert_true(stack.push(make_cmd(1)))
    assert_true(stack.push(make_cmd(3))) // coalesces with 1 -> id 3
    assert_true(stack.push(make_cmd(4)))
    assert_true(stack.push(make_cmd(6)))
    assert_true(stack.push(make_cmd(8))) // evicts 3
    assert_eq(released_ids, [3])
    assert_eq(live_entries.val, 3)

    // Undo one, redo one, undo one so both undo and redo hold cyclic closures
    assert_true(stack.undo(cmd => (cmd.undo_fn)()))
    assert_true(stack.redo(cmd => (cmd.redo_fn)()))
    assert_true(stack.undo(cmd => (cmd.undo_fn)()))
    assert_eq(replay_log, ["undo-8-true", "redo-8-true", "undo-8-true"])
    let d_mid = stack.diagnostics()
    assert_eq(d_mid.retained_undo_entries, 2)
    assert_eq(d_mid.retained_redo_entries, 1)
    assert_eq(d_mid.retained_closures, 5) // 2 undo + 1 redo + 2 stack closures
    assert_eq(d_mid.evicted_entries, 1)
    assert_eq(d_mid.coalesced_entries, 1)
    assert_false(d_mid.is_clean())

    if mode == 0 {
      owner.dispose()
    } else {
      stack.dispose()
      owner.dispose()
    }
    // Break test harness's external ref holder
    stack_holder.val = None

    assert_eq(live_entries.val, 0)
    assert_eq(released_ids, [3, 4, 6, 8])
    assert_true(stack.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "deterministic seeded stress test preserves conservation law and dual clean diagnostics" {
  let rt = @delta.Runtime::new()
  let root = rt.create_scope()
  let mut state : Int64 = 0x5EED_1234_9876L
  let next_u32 = () => {
    state = (state * 6364136223846793005L + 1442695040888963407L) &
      0x7FFF_FFFF_FFFF_FFFFL
    ((state >> 16) & 0x7FFF_FFFFL).to_int()
  }

  let caps : Array[Int32] = [0, 1, 2, 5, 12]
  let windows : Array[Double?] = [
    None,
    Some(0.0),
    Some(50.0),
    Some(-5.0),
    Some(0.0 / 0.0),
  ]

  for idx = 0; idx < caps.length(); idx = idx + 1 {
    let cap = caps[idx]
    let win = windows[idx]
    let child_owner = rt.create_scope()
    let released_count = Ref(0)
    let accepted_pushes = Ref(0)
    let stack = match
      @undo.UndoStack::try_new(
        rt,
        owner=child_owner,
        max_entries=cap,
        coalesce_window_ms?=win,
        coalesce=(a : Int32, b : Int32) => if (a + b) % 2 == 0 {
          Some(a + b)
        } else {
          None
        },
        on_release=_ => released_count.val += 1,
      ) {
      Some(s) => s
      None => fail("expected stress stack")
    }

    let mut clock = 0.0
    for step = 0; step < 120; step = step + 1 {
      let r = next_u32() % 100
      if r < 52 {
        // push
        let dt = (next_u32() % 80 - 10).to_double()
        clock = clock + dt
        let key : String? = match next_u32() % 3 {
          0 => None
          1 => Some("k1")
          _ => Some("k2")
        }
        let ts : Double? = if next_u32() % 10 == 0 {
          None
        } else {
          Some(clock)
        }
        let ok = stack.push(step, timestamp_ms?=ts, coalesce_key?=key)
        if cap <= 0 {
          assert_false(ok)
        } else {
          assert_true(ok)
          accepted_pushes.val += 1
        }
      } else if r < 72 {
        // undo (sometimes reentrant, sometimes raises)
        let should_raise = next_u32() % 7 == 0
        try {
          let did = stack.undo(_ => {
            assert_true(stack.is_replaying())
            assert_false(stack.push(-1))
            assert_false(stack.undo(_ => ()))
            stack.clear()
            if should_raise {
              raise Boom("stress undo")
            }
          })
          ignore(did)
        } catch {
          Boom(_) => ()
          _ => fail("unexpected error")
        }
      } else if r < 88 {
        // redo (sometimes raises)
        let should_raise = next_u32() % 7 == 0
        try {
          let did = stack.redo(_ => {
            assert_true(stack.is_replaying())
            assert_false(stack.push(-2))
            assert_false(stack.redo(_ => ()))
            if should_raise {
              raise Boom("stress redo")
            }
          })
          ignore(did)
        } catch {
          Boom(_) => ()
          _ => fail("unexpected error")
        }
      } else if r < 94 {
        stack.break_coalescing()
      } else {
        stack.clear()
      }

      // Per-step invariant & conservation law checks
      assert_false(stack.is_replaying())
      let diag = stack.diagnostics()
      assert_true(diag.alive)
      assert_true(diag.active_scope)
      assert_true(diag.retained_undo_entries >= 0)
      assert_true(diag.retained_undo_entries <= cap)
      assert_true(diag.retained_redo_entries >= 0)
      assert_eq(
        diag.retained_undo_entries +
        diag.retained_redo_entries +
        released_count.val +
        diag.coalesced_entries,
        accepted_pushes.val,
      )
    }

    // Dispose via alternating paths
    if idx % 2 == 0 {
      child_owner.dispose()
    } else {
      stack.dispose()
      child_owner.dispose()
    }
    let final_diag = stack.diagnostics()
    assert_true(final_diag.is_clean())
    assert_eq(
      released_count.val + final_diag.coalesced_entries,
      accepted_pushes.val,
    )
  }

  root.dispose()
  assert_true(rt.diagnostics().is_clean())
}

///|
test "P1-1: cross-sibling DISPOSING window rejects all UndoStack mutations with zero side effects" {
  let rt = @delta.Runtime::new()

  // Test both direct parent teardown (depth = 0) and grandparent teardown (depth = 1).
  for depth = 0; depth < 2; depth = depth + 1 {
    let root = rt.create_scope()
    let parent = if depth == 0 {
      root
    } else {
      rt.try_create_child_scope(owner=root).unwrap()
    }
    let released : Array[Int32] = []
    let applied : Array[Int32] = []
    let coalesce_calls = Ref(0)
    let stack = match
      @undo.UndoStack::try_new(
        rt,
        owner=parent,
        max_entries=10,
        coalesce=(a : Int32, b : Int32) => {
          coalesce_calls.val += 1
          Some(a + b)
        },
        on_release=(x : Int32) => released.push(x),
      ) {
      Some(s) => s
      None => fail("expected UndoStack")
    }
    assert_true(stack.push(10))
    stack.break_coalescing()
    assert_true(stack.push(20))
    stack.break_coalescing()
    assert_true(stack.push(30))
    assert_true(stack.undo(_ => ()))
    // undo=[10, 20], redo=[30]
    assert_eq(stack.undo_len(), 2)
    assert_eq(stack.redo_len(), 1)

    // Register a later sibling whose on_cleanup executes while root/parent/stack are DISPOSING
    // and before stack's own dispose_internal cleanup has run.
    let sibling = rt.try_create_child_scope(owner=root).unwrap()
    let mut ran_cleanup = false
    let mut parent_alive_raw = false
    let mut stack_alive_during_disposing = true
    let mut diag_alive_during_disposing = true
    let mut diag_scope_during_disposing = true
    let mut push_ok = true
    let mut undo_ok = true
    let mut redo_ok = true
    let mut nested_try_new_none = false
    let mut undo_len_during_disposing : Int32 = -1
    let mut redo_len_during_disposing : Int32 = -1
    let mut can_undo_during_disposing = true
    let mut can_redo_during_disposing = true
    let mut peek_undo_during_disposing : Int32? = Some(-1)
    let mut peek_redo_during_disposing : Int32? = Some(-1)
    let mut diag_retained_undo_during_disposing : Int32 = -1
    let mut diag_retained_redo_during_disposing : Int32 = -1
    let mut diag_retained_closures_during_disposing : Int32 = -1
    let mut diag_clean_during_disposing = true
    let mut releases_during_sibling : Int32 = -1
    let mut scope_alloc_delta : Int32 = -1
    let mut coalesce_delta : Int32 = -1

    sibling.on_cleanup(() => {
      ran_cleanup = true
      parent_alive_raw = parent.is_alive()
      stack_alive_during_disposing = stack.is_alive()
      let d = stack.diagnostics()
      diag_alive_during_disposing = d.alive
      diag_scope_during_disposing = d.active_scope
      diag_retained_undo_during_disposing = d.retained_undo_entries
      diag_retained_redo_during_disposing = d.retained_redo_entries
      diag_retained_closures_during_disposing = d.retained_closures
      diag_clean_during_disposing = d.is_clean()
      let scopes_before = rt.diagnostics().created_scopes
      let releases_before = released.length()
      let coalesce_before = coalesce_calls.val

      push_ok = stack.push(99)
      undo_ok = stack.undo(e => applied.push(e))
      redo_ok = stack.redo(e => applied.push(e))
      stack.break_coalescing()
      stack.clear()
      let nested : @undo.UndoStack[Int32]? = @undo.UndoStack::try_new(
        rt,
        owner=parent,
      )
      nested_try_new_none = nested is None

      undo_len_during_disposing = stack.undo_len()
      redo_len_during_disposing = stack.redo_len()
      can_undo_during_disposing = stack.can_undo()
      can_redo_during_disposing = stack.can_redo()
      peek_undo_during_disposing = stack.peek_undo()
      peek_redo_during_disposing = stack.peek_redo()
      releases_during_sibling = released.length() - releases_before
      scope_alloc_delta = rt.diagnostics().created_scopes - scopes_before
      coalesce_delta = coalesce_calls.val - coalesce_before
    })

    root.dispose()

    assert_true(ran_cleanup)
    if depth == 0 {
      assert_false(parent_alive_raw)
    } else {
      assert_true(parent_alive_raw)
    }
    assert_false(stack_alive_during_disposing)
    assert_false(diag_alive_during_disposing)
    assert_false(diag_scope_during_disposing)
    assert_eq(diag_retained_undo_during_disposing, 2)
    assert_eq(diag_retained_redo_during_disposing, 1)
    assert_eq(diag_retained_closures_during_disposing, 5)
    assert_false(diag_clean_during_disposing)
    assert_false(push_ok)
    assert_false(undo_ok)
    assert_false(redo_ok)
    assert_true(nested_try_new_none)
    assert_eq(undo_len_during_disposing, 0)
    assert_eq(redo_len_during_disposing, 0)
    assert_false(can_undo_during_disposing)
    assert_false(can_redo_during_disposing)
    assert_eq(peek_undo_during_disposing, None)
    assert_eq(peek_redo_during_disposing, None)
    assert_eq(releases_during_sibling, 0)
    assert_eq(scope_alloc_delta, 0)
    assert_eq(coalesce_delta, 0)
    assert_eq(applied, [])
    // Original entries are released cleanly during stack's own teardown, not during sibling cleanup.
    assert_eq(released, [10, 20, 30])
    assert_false(stack.is_alive())
    assert_true(stack.is_disposed())
    assert_true(stack.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "REQ-3: coalesce callback reentrancy guard (stack-level and per-push) and mid-coalesce dispose" {
  let rt = @delta.Runtime::new()

  // 1. Stack-level coalesce: reentrant push/undo/redo/clear/break_coalescing are blocked,
  //    is_replaying() remains false, and lock unlocks cleanly on both Some and None returns.
  let owner1 = rt.create_scope()
  let released1 : Array[Int32] = []
  let stack1_ref : Ref[@undo.UndoStack[Int32]?] = Ref(None)
  let reentrant_results : Array[Bool] = []
  let saw_replaying = Ref(true)
  let return_some = Ref(true)
  let stack1 = match
    @undo.UndoStack::try_new(
      rt,
      owner=owner1,
      max_entries=10,
      coalesce=(a : Int32, b : Int32) => {
        match stack1_ref.val {
          Some(s) => {
            saw_replaying.val = s.is_replaying()
            reentrant_results.push(s.push(999))
            reentrant_results.push(s.undo(_ => ()))
            reentrant_results.push(s.redo(_ => ()))
            s.clear()
            s.break_coalescing()
          }
          None => ()
        }
        if return_some.val {
          Some(a + b)
        } else {
          None
        }
      },
      on_release=x => released1.push(x),
    ) {
    Some(s) => s
    None => fail("expected stack1")
  }
  stack1_ref.val = Some(stack1)
  assert_true(stack1.push(10))
  assert_true(stack1.push(20)) // merges to 30; reentrant calls blocked
  assert_false(saw_replaying.val)
  assert_eq(reentrant_results, [false, false, false])
  assert_eq(stack1.undo_len(), 1)
  assert_eq(stack1.peek_undo(), Some(30))
  assert_eq(released1, [])
  assert_false(stack1.is_replaying())

  // Lock must be released and can_coalesce must NOT have been cleared by blocked break_coalescing().
  reentrant_results.clear()
  return_some.val = false
  assert_true(stack1.push(5)) // coalesce returns None -> pushes 5; reentrant calls still blocked
  assert_eq(reentrant_results, [false, false, false])
  assert_eq(stack1.undo_len(), 2)
  assert_eq(stack1.peek_undo(), Some(5))
  assert_eq(released1, [])

  // Per-push coalesce override also runs under the reentrancy guard.
  let per_push_blocked : Array[Bool] = []
  let mut per_push_replaying = true
  assert_true(
    stack1.push(7, coalesce=(a, b) => {
      per_push_replaying = stack1.is_replaying()
      per_push_blocked.push(stack1.push(888))
      per_push_blocked.push(stack1.undo(_ => ()))
      per_push_blocked.push(stack1.redo(_ => ()))
      stack1.clear()
      stack1.break_coalescing()
      Some(a + b)
    }),
  )
  assert_false(per_push_replaying)
  assert_eq(per_push_blocked, [false, false, false])
  assert_eq(stack1.undo_len(), 2)
  assert_eq(stack1.peek_undo(), Some(12))
  assert_eq(released1, [])

  // Post-coalesce operations work normally.
  let undone1 : Array[Int32] = []
  assert_true(stack1.undo(e => undone1.push(e)))
  assert_eq(undone1, [12])
  stack1_ref.val = None
  owner1.dispose()
  assert_eq(released1, [30, 12])
  assert_true(stack1.diagnostics().is_clean())

  // 2. Explicit stack.dispose() inside coalesce (both returning Some and returning None):
  //    push returns false, zero resurrection, exact single on_release per retained entry.
  for merge_returns_some in [true, false] {
    let owner2 = rt.create_scope()
    let released2 : Array[Int32] = []
    let stack2_ref : Ref[@undo.UndoStack[Int32]?] = Ref(None)
    let stack2 = match
      @undo.UndoStack::try_new(
        rt,
        owner=owner2,
        on_release=x => released2.push(x),
      ) {
      Some(s) => s
      None => fail("expected stack2")
    }
    stack2_ref.val = Some(stack2)
    assert_true(stack2.push(1))
    stack2.break_coalescing()
    assert_true(stack2.push(2))
    let push_ok = stack2.push(3, coalesce=(a, b) => {
      match stack2_ref.val {
        Some(s) => s.dispose()
        None => ()
      }
      if merge_returns_some {
        Some(a + b)
      } else {
        None
      }
    })
    assert_false(push_ok)
    assert_eq(released2, [1, 2])
    assert_false(stack2.is_alive())
    assert_true(stack2.is_disposed())
    assert_eq(stack2.undo_len(), 0)
    assert_eq(stack2.redo_len(), 0)
    assert_eq(stack2.peek_undo(), None)
    assert_true(stack2.diagnostics().is_clean())
    stack2_ref.val = None
    owner2.dispose()
  }

  // 3. Ancestor scope disposal inside coalesce with sibling cleanup observing DISPOSING window.
  let grand = rt.create_scope()
  let parent = rt.try_create_child_scope(owner=grand).unwrap()
  let released3 : Array[Int32] = []
  let stack3 = match
    @undo.UndoStack::try_new(
      rt,
      owner=parent,
      on_release=x => released3.push(x),
    ) {
    Some(s) => s
    None => fail("expected stack3")
  }
  assert_true(stack3.push(100))
  stack3.break_coalescing()
  assert_true(stack3.push(200))
  let sibling = rt.try_create_child_scope(owner=grand).unwrap()
  let mut sib_saw_zero_len = false
  let mut sib_saw_none_peek = false
  let mut sib_push_blocked = true
  sibling.on_cleanup(() => {
    sib_saw_zero_len = stack3.undo_len() == 0 && stack3.redo_len() == 0
    sib_saw_none_peek = stack3.peek_undo() is None &&
      stack3.peek_redo() is None &&
      !stack3.can_undo() &&
      !stack3.can_redo()
    sib_push_blocked = stack3.push(777)
  })
  assert_false(
    stack3.push(300, coalesce=(a, b) => {
      grand.dispose()
      Some(a + b)
    }),
  )
  assert_true(sib_saw_zero_len)
  assert_true(sib_saw_none_peek)
  assert_false(sib_push_blocked)
  assert_eq(released3, [100, 200])
  assert_true(stack3.diagnostics().is_clean())

  // 4. Eviction after coalesce returns None: on_release runs with coalescing lock released,
  //    so on_release can still invoke clear() with exact single release.
  let owner4 = rt.create_scope()
  let released4 : Array[Int32] = []
  let stack4_ref : Ref[@undo.UndoStack[Int32]?] = Ref(None)
  let stack4 = match
    @undo.UndoStack::try_new(
      rt,
      owner=owner4,
      max_entries=2,
      coalesce=(_, _) => None,
      on_release=x => {
        released4.push(x)
        if x == 1 {
          match stack4_ref.val {
            Some(s) => s.clear()
            None => ()
          }
        }
      },
    ) {
    Some(s) => s
    None => fail("expected stack4")
  }
  stack4_ref.val = Some(stack4)
  assert_true(stack4.push(1))
  assert_true(stack4.push(2))
  assert_true(stack4.push(3)) // coalesce returns None -> evicts 1 -> on_release(1) clears 2 & 3
  assert_eq(released4, [1, 2, 3])
  assert_eq(stack4.undo_len(), 0)
  stack4_ref.val = None
  owner4.dispose()
  assert_true(stack4.diagnostics().is_clean())

  assert_true(rt.diagnostics().is_clean())
}
