# fluxionlab/headless

Platform-agnostic headless UI algorithms and incremental state structures for MoonBit 1.0, built on `fluxionlab/delta` (`@delta`) as part of the FluxionLab **L2 cross-platform core**.

100% pure MoonBit with zero platform FFI (`native` / `js` / `wasm-gc` isomorphic), decoupled from DOM, OS widgets, and host rendering lifecycles.

- **Project Profile**: [`docs/agent-project-profile.md`](docs/agent-project-profile.md)
- **Cross-Repo L2/L3 Seam Contract**: [`docs/l2-architecture-and-seam-contract.md`](docs/l2-architecture-and-seam-contract.md)

## Packages & Facade

Import the unified root facade `"fluxionlab/headless"` (`@headless`) for all 5 isomorphic domains, or import individual subpackages on demand:

| Package | Role & Core Exports |
| --- | --- |
| `fluxionlab/headless` | Unified root facade (`@headless`) re-exporting all 49 distinct public symbols from the 5 subpackages plus `version()` |
| `fluxionlab/headless/fenwick` | `O(log N)` dynamic 1D prefix sums (`FenwickHeights`), max-span segment tree (`SpanMaxTree`), scroll anchor compensation (`compute_anchor_scroll_adjustment`), `sanitize_size`, `validate_reorder_info` |
| `fluxionlab/headless/reconcile` | Keyed `ListPatch` reconciler with end-of-batch deferred `OwnerScope` disposal (`KeyedReconciler`), iterative incremental tree flattener (`TreeProjection`), `RetainedDiagnostics` |
| `fluxionlab/headless/utf16` | Zero-dependency UTF-16 code-unit navigation, surrogate/`CRLF`/extended grapheme cluster snapping, CJK/ASCII word boundary scanning, and saturating range helpers |
| `fluxionlab/headless/undo` | Scope-bound, self-clearing coalescing undo/redo stack (`UndoStack`, `UndoDiagnostics`) with replay reentrancy guard and automatic closure release on `OwnerScope` disposal |
| `fluxionlab/headless/overlay` | Zero-dependency 12-placement anchored overlay flipping, negative-coordinate multi-monitor clamping, safe viewport padding, and arrow offset geometry (`compute_overlay_layout`, `compute_overlay_layout_for_point`) |

> **Symbol Disambiguation Note**: Both `@fenwick` and `@reconcile` define `validate_reorder_info`. The root facade `@headless.validate_reorder_info` re-exports `@fenwick::validate_reorder_info` (which validates `affected_range` bounds, empty-list guards, and closed bijection semantics). If you specifically need the `@reconcile` variant, import `"fluxionlab/headless/reconcile"` directly.

### Importing in `moon.pkg`

```text
// Unified root facade
import {
  "fluxionlab/delta",
  "fluxionlab/headless",
}

// Or import individual subpackages directly
import {
  "fluxionlab/headless/fenwick",
  "fluxionlab/headless/utf16",
  "fluxionlab/headless/overlay",
}
```

## End-to-End Composition Example

The following `mbt check` example runs across `native`, `js`, and `wasm-gc` via `bash scripts/ci.sh`. It consumes only `@headless` and `@delta`, composing all five modules inside a single `@delta.OwnerScope` and verifying zero Perceus RC retention on disposal:

```mbt check
///|
test "readme: unified facade end-to-end composition and zero-leak disposal" {
  assert_eq(@headless.version(), "0.1.0")

  let rt = @delta.Runtime::new()
  let owner = rt.create_scope()

  // 1. FenwickHeights + SpanMaxTree + scroll anchor compensation
  let heights = @headless.FenwickHeights::from_sizes([32.0, 40.0, 48.0, 36.0])
  let spans = @headless.SpanMaxTree::from_spans([240.0, 520.0, 310.0, 410.0])
  assert_eq(heights.total_size(), 156.0)
  assert_eq(spans.max_span(), 520.0)
  assert_eq(heights.visible_range(35.0, 80.0, overscan=1), (0, 4))

  let anchor_old = heights.offset_of(2) // 72.0
  assert_true(heights.set_size(0, 52.0)) // Row 0 above anchor grows by +20.0
  let anchor_new = heights.offset_of(2) // 92.0
  let adjusted_scroll = @headless.compute_anchor_scroll_adjustment(
    current_scroll_offset=72.0,
    anchor_old_offset=anchor_old,
    anchor_new_offset=anchor_new,
    max_scroll=200.0,
  )
  assert_eq(adjusted_scroll, 92.0)

  // 2. KeyedReconciler (same-batch remove + reinsert preserves OwnerScope)
  let rows = owner.with_scope(() => @delta.rx_list(rt, ["r1", "r2", "r3"]))
  let reconciler = match
    @headless.KeyedReconciler::try_new(
      rt,
      owner~,
      source=rows,
      key_of=fn(k) { k },
      mount=fn(_ctx) { () },
    ) {
    Ok(r) => r
    Err(_) => fail("expected KeyedReconciler::try_new to succeed")
  }
  let r2_scope_before = reconciler.entry("r2").unwrap().scope_id
  @delta.batch(rt, () => {
    ignore(rows.splice(1, 1))
    ignore(rows.splice(0, 0, inserted=["r2"]))
  })
  assert_eq(reconciler.keys(), ["r2", "r1", "r3"])
  assert_eq(reconciler.entry("r2").unwrap().scope_id, r2_scope_before)

  // 3. TreeProjection (iterative incremental expand/collapse)
  let tree = match
    @headless.TreeProjection::try_new(rt, owner~, roots=[
      @headless.TreeNodeInput::new(key="docs", data="Docs", expanded=false, children=[
        @headless.TreeNodeInput::new(key="guide", data="Guide"),
      ]),
    ]) {
    Ok(t) => t
    Err(_) => fail("expected TreeProjection::try_new to succeed")
  }
  assert_eq(tree.visible_keys(), ["docs"])
  assert_eq(tree.expand("docs"), Ok(true))
  assert_eq(tree.visible_keys(), ["docs", "guide"])
  assert_eq(tree.collapse("docs"), Ok(true))
  assert_eq(tree.visible_keys(), ["docs"])

  // 4. UTF-16 grapheme/word navigation + scope-bound coalescing UndoStack
  let sample = "Hello 👩‍👩‍👧‍👦 世界"
  assert_eq(@headless.grapheme_count(sample), 10)
  let emoji_start = @headless.next_word_offset(sample, 0) + 1 // after "Hello "
  let emoji_end = @headless.next_grapheme_offset(sample, emoji_start)
  assert_eq(
    @headless.slice_utf16(sample, emoji_start, emoji_end),
    "👩‍👩‍👧‍👦",
  )

  let released : Ref[Int32] = Ref(0)
  let doc : Ref[String] = Ref(sample)
  let undo : @headless.UndoStack[(String, String)] = @headless.UndoStack::try_new(
    rt,
    owner~,
    coalesce_window_ms=500.0,
    coalesce=fn(prev, next) { Some((prev.0, next.1)) },
    on_release=fn(_) { released.val += 1 },
  ).unwrap()
  assert_true(
    undo.push(
      (sample, "Hello 👩‍👩‍👧‍👦 世界!"),
      timestamp_ms=100.0,
      coalesce_key="typing",
    ),
  )
  assert_true(
    undo.push(
      (
        "Hello 👩‍👩‍👧‍👦 世界!", "Hello 👩‍👩‍👧‍👦 世界!!",
      ),
      timestamp_ms=250.0,
      coalesce_key="typing",
    ),
  )
  doc.val = "Hello 👩‍👩‍👧‍👦 世界!!"
  assert_eq(undo.undo_len(), 1)
  assert_true(undo.undo(fn(entry) { doc.val = entry.0 }))
  assert_eq(doc.val, sample)
  assert_true(undo.redo(fn(entry) { doc.val = entry.1 }))
  assert_eq(doc.val, "Hello 👩‍👩‍👧‍👦 世界!!")

  // 5. 12-placement anchored overlay flipping & negative-coordinate clamping
  let viewport = @headless.OverlayRect::new(0.0, 0.0, 400.0, 300.0)
  let anchor = @headless.OverlayRect::new(20.0, 270.0, 80.0, 24.0)
  let menu_size = @headless.OverlaySize::new(140.0, 80.0)
  let layout_res = @headless.compute_overlay_layout(
    anchor,
    menu_size,
    viewport,
    placement=@headless.OverlayPlacement::BottomStart,
    main_offset=6.0,
    viewport_padding=@headless.OverlayEdges::all(8.0),
    flip=@headless.FlipAxisPolicy::Both,
  )
  assert_eq(layout_res.resolved_placement, @headless.OverlayPlacement::TopStart)
  assert_true(layout_res.flipped_main)
  assert_true(layout_res.arrow_in_overlap)

  let left_monitor = @headless.OverlayRect::new(
    -1920.0, -1080.0, 1920.0, 1080.0,
  )
  let ctx_menu = @headless.compute_overlay_layout_for_point(
    -1910.0,
    -1070.0,
    menu_size,
    left_monitor,
    viewport_padding=@headless.OverlayEdges::all(8.0),
  )
  assert_true(ctx_menu.x >= -1912.0 && ctx_menu.y >= -1072.0)

  // 6. Dispose OwnerScope and verify zero retained handles/closures across all layers
  owner.dispose()
  assert_true(reconciler.diagnostics().is_clean())
  assert_true(tree.diagnostics().is_clean())
  assert_true(undo.diagnostics().is_clean())
  assert_eq(released.val, 1)
  assert_true(rt.diagnostics().is_clean())
}
```

## Development & Verification Gates

```bash
# Regenerate package .mbti files and format src/ + README.mbt.md
bash scripts/update-mbti.sh

# Full local CI gate (format check, .mbti drift check, native/js/wasm-gc --deny-warn check & test, .deps/delta cleanliness)
bash scripts/ci.sh
```
