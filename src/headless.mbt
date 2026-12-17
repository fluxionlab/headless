///|
/// Re-exports dynamic 1D prefix-sum indexing, max-span tracking, and scroll
/// anchor compensation primitives from `fluxionlab/headless/fenwick`.
///
/// Note: `SpanMaxTree::query_max` is available directly on the re-exported
/// `SpanMaxTree` type. `validate_reorder_info` is unified on
/// `@reconcile::validate_reorder_info` below (allocation-free fast paths).
pub using @fenwick {
  type FenwickHeights,
  type SpanMaxTree,
  compute_anchor_scroll_adjustment,
  sanitize_size,
}

///|
/// Axis-neutral type alias for `@fenwick.FenwickHeights`, usable for both
/// vertical row heights and horizontal column widths with full type identity.
pub type FenwickSizes = @fenwick.FenwickHeights

///|
/// Re-exports keyed `ListPatch` reconciliation with end-of-batch deferred
/// disposal, iterative incremental tree flattening, and lightweight key-only
/// tree projection from `fluxionlab/headless/reconcile`.
///
/// Note: `validate_reorder_info` points to `@reconcile::validate_reorder_info`
/// (the allocation-free `mlen <= 2` and `FixedArray[Int32]` bitmap fast-path
/// implementation, 100% behaviorally equivalent to
/// `@fenwick::validate_reorder_info`).
pub using @reconcile {
  type FlattenedTreeNode,
  type KeyedMountCtx,
  type KeyedReconciler,
  type MountedEntry,
  type ReconcileError,
  type ReconcilerStats,
  type RetainedDiagnostics,
  type TreeKeyProjection,
  type TreeNodeInput,
  type TreeNodeSnapshot,
  type TreeProjection,
  type TreeProjectionStats,
  validate_reorder_info,
}

///|
/// Re-exports platform-agnostic UTF-16 code-unit navigation, extended grapheme
/// cluster snapping, CJK/ASCII word boundary scanning, editing/column helpers,
/// and saturating range helpers from `fluxionlab/headless/utf16`.
pub using @utf16 {
  clamp_offset,
  cluster_column_on_line,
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
  offset_at_cluster_column,
  prev_code_point_offset,
  prev_grapheme_offset,
  prev_word_offset,
  replace_utf16_range,
  sanitize_single_line,
  saturating_range_end,
  slice_utf16,
  slice_utf16_codepoints,
  snap_grapheme_down,
  snap_grapheme_up,
  snap_offset_down,
  snap_offset_up,
  utf16_len,
  word_range_at,
}

///|
/// Re-exports scope-bound, self-clearing coalescing undo/redo stack primitives
/// from `fluxionlab/headless/undo`.
pub using @undo {type UndoDiagnostics, type UndoStack}

///|
/// Re-exports 12-placement anchored overlay viewport flipping, main-axis fit
/// policies, multi-monitor negative-coordinate clamping, and arrow offset
/// geometry from `fluxionlab/headless/overlay`.
pub using @overlay {
  type FlipAxisPolicy,
  type MainAxisFitPolicy,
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
