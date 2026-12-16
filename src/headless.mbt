///|
/// Re-exports dynamic 1D prefix-sum indexing, max-span tracking, and scroll
/// anchor compensation primitives from `fluxionlab/headless/fenwick`.
///
/// Note: `validate_reorder_info` points to `@fenwick::validate_reorder_info`
/// (which validates `affected_range` bounds, empty-list guards, and closed
/// bijection semantics). Callers needing the `@reconcile` variant can import
/// `fluxionlab/headless/reconcile` directly.
pub using @fenwick {
  type FenwickHeights,
  type SpanMaxTree,
  compute_anchor_scroll_adjustment,
  sanitize_size,
  validate_reorder_info,
}

///|
/// Re-exports keyed `ListPatch` reconciliation with end-of-batch deferred
/// disposal and iterative incremental tree flattening from
/// `fluxionlab/headless/reconcile`.
pub using @reconcile {
  type FlattenedTreeNode,
  type KeyedMountCtx,
  type KeyedReconciler,
  type MountedEntry,
  type ReconcileError,
  type ReconcilerStats,
  type RetainedDiagnostics,
  type TreeNodeInput,
  type TreeNodeSnapshot,
  type TreeProjection,
  type TreeProjectionStats,
}

///|
/// Re-exports platform-agnostic UTF-16 code-unit navigation, extended grapheme
/// cluster snapping, CJK/ASCII word boundary scanning, and saturating range
/// helpers from `fluxionlab/headless/utf16`.
pub using @utf16 {
  clamp_offset,
  grapheme_count,
  is_grapheme_boundary,
  is_high_surrogate,
  is_low_surrogate,
  is_valid_offset,
  line_end_offset,
  line_start_offset,
  next_code_point_offset,
  next_grapheme_offset,
  next_word_offset,
  prev_code_point_offset,
  prev_grapheme_offset,
  prev_word_offset,
  saturating_range_end,
  slice_utf16,
  snap_grapheme_down,
  snap_grapheme_up,
  snap_offset_down,
  snap_offset_up,
  utf16_len,
}

///|
/// Re-exports scope-bound, self-clearing coalescing undo/redo stack primitives
/// from `fluxionlab/headless/undo`.
pub using @undo {type UndoDiagnostics, type UndoStack}

///|
/// Re-exports 12-placement anchored overlay viewport flipping, multi-monitor
/// negative-coordinate clamping, and arrow offset geometry from
/// `fluxionlab/headless/overlay`.
pub using @overlay {
  type FlipAxisPolicy,
  type OverlayEdges,
  type OverlayLayoutResult,
  type OverlayPlacement,
  type OverlayRect,
  type OverlaySize,
  compute_overlay_layout,
  compute_overlay_layout_for_point,
  sanitize_finite,
  sanitize_non_negative,
}

///|
/// Returns the crate semantic version string.
pub fn version() -> String {
  "0.1.0"
}
