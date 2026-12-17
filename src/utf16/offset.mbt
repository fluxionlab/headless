///|
/// Returns the length of `text` in UTF-16 code units.
pub fn utf16_len(text : String) -> Int32 {
  text.length()
}

///|
/// Returns `true` if `cu` is a UTF-16 high (leading) surrogate (`0xD800..=0xDBFF`).
pub fn is_high_surrogate(cu : Int32) -> Bool {
  cu >= 0xD800 && cu <= 0xDBFF
}

///|
/// Returns `true` if `cu` is a UTF-16 low (trailing) surrogate (`0xDC00..=0xDFFF`).
pub fn is_low_surrogate(cu : Int32) -> Bool {
  cu >= 0xDC00 && cu <= 0xDFFF
}

///|
/// Clamps a UTF-16 code-unit offset into `[0, text.length()]`.
pub fn clamp_offset(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  if offset < 0 {
    0
  } else if offset > len {
    len
  } else {
    offset
  }
}

///|
/// Returns `true` iff `offset` lies within `[0, text.length()]` and does not
/// split a valid UTF-16 surrogate pair (`0xD800..=0xDBFF` + `0xDC00..=0xDFFF`)
/// or a `\r\n` sequence. Lone surrogates and lone `\r`/`\n` remain valid
/// boundaries on both sides.
pub fn is_valid_offset(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset > len {
    return false
  }
  if offset == 0 || offset == len {
    return true
  }
  let prev = text.code_unit_at(offset - 1).to_int()
  let curr = text.code_unit_at(offset).to_int()
  if is_high_surrogate(prev) && is_low_surrogate(curr) {
    return false
  }
  if prev == 0x000D && curr == 0x000A {
    return false
  }
  true
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps downward to the start
/// of the enclosing surrogate pair or `\r\n` when `offset` falls inside one.
pub fn snap_offset_down(text : String, offset : Int32) -> Int32 {
  let off = clamp_offset(text, offset)
  if is_valid_offset(text, off) {
    off
  } else {
    off - 1
  }
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps upward to the end of
/// the enclosing surrogate pair or `\r\n` when `offset` falls inside one.
pub fn snap_offset_up(text : String, offset : Int32) -> Int32 {
  let off = clamp_offset(text, offset)
  if is_valid_offset(text, off) {
    off
  } else {
    off + 1
  }
}

///|
/// Returns the largest valid UTF-16 offset strictly less than
/// `clamp_offset(text, offset)`, or `0` at the beginning of `text`.
pub fn prev_code_point_offset(text : String, offset : Int32) -> Int32 {
  let off = clamp_offset(text, offset)
  if off <= 0 {
    return 0
  }
  snap_offset_down(text, off - 1)
}

///|
/// Returns the smallest valid UTF-16 offset strictly greater than
/// `clamp_offset(text, offset)`, or `text.length()` at the end of `text`.
pub fn next_code_point_offset(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let off = clamp_offset(text, offset)
  if off >= len {
    return len
  }
  snap_offset_up(text, off + 1)
}

///|
/// Safely extracts a UTF-16 range `[start, end)` from `text` aligned to
/// Extended Grapheme Cluster boundaries, never splitting combining diacritical
/// marks, Regional Indicator flag pairs, emoji skin-tone modifiers, ZWJ emoji
/// sequences, surrogate pairs, or `\r\n`. Out-of-bounds offsets are clamped;
/// `start` snaps downward and `end` snaps upward.
pub fn slice_utf16(text : String, start : Int32, end : Int32) -> String {
  let a = clamp_offset(text, start)
  let b = clamp_offset(text, end)
  if a >= b {
    return ""
  }
  let s = snap_grapheme_down(text, a)
  let e = snap_grapheme_up(text, b)
  if s >= e {
    ""
  } else {
    text.unsafe_substring(start=s, end=e)
  }
}

///|
/// Safely extracts a UTF-16 range `[start, end)` from `text` aligned only to
/// Unicode code-point / `\r\n` boundaries (never splitting a surrogate pair or
/// `\r\n`, without expanding to surrounding Extended Grapheme Clusters).
/// Out-of-bounds offsets are clamped; `start` snaps downward and `end` snaps
/// upward.
pub fn slice_utf16_codepoints(
  text : String,
  start : Int32,
  end : Int32,
) -> String {
  let a = clamp_offset(text, start)
  let b = clamp_offset(text, end)
  if a >= b {
    return ""
  }
  let s = snap_offset_down(text, a)
  let e = snap_offset_up(text, b)
  if s >= e {
    ""
  } else {
    text.unsafe_substring(start=s, end=e)
  }
}

///|
/// Replaces the UTF-16 range `[start, end)` in `text` with `replacement` while
/// keeping all Extended Grapheme Clusters, surrogate pairs, and `\r\n` intact.
///
/// Out-of-bounds offsets are clamped to `[0, text.length()]`. When `start >= end`
/// (after clamping), `replacement` is inserted at `snap_grapheme_down(text, start)`;
/// otherwise `[snap_grapheme_down(text, start), snap_grapheme_up(text, end))` is
/// replaced.
pub fn replace_utf16_range(
  text : String,
  start : Int32,
  end : Int32,
  replacement : String,
) -> String {
  let len = text.length()
  let a = clamp_offset(text, start)
  let b = clamp_offset(text, end)
  let (s, e) = if a >= b {
    let p = snap_grapheme_down(text, a)
    (p, p)
  } else {
    (snap_grapheme_down(text, a), snap_grapheme_up(text, b))
  }
  let prefix = if s > 0 { text.unsafe_substring(start=0, end=s) } else { "" }
  let suffix = if e < len {
    text.unsafe_substring(start=e, end=len)
  } else {
    ""
  }
  prefix + replacement + suffix
}

///|
/// Removes all hard newline code units (`\r\n`, `\n`, and lone `\r`) while
/// preserving all other UTF-16 code units, surrogate pairs, and grapheme
/// sequences verbatim. Returns `text` directly without allocation when no
/// hard newline is present.
pub fn sanitize_single_line(text : String) -> String {
  let len = text.length()
  let mut has_newline = false
  let mut i : Int32 = 0
  while i < len {
    let cu = text.code_unit_at(i).to_int()
    if cu == 0x000A || cu == 0x000D {
      has_newline = true
      break
    }
    i = i + 1
  }
  if !has_newline {
    return text
  }
  let buf = StringBuilder()
  let mut seg_start : Int32 = 0
  let mut idx : Int32 = 0
  while idx < len {
    let cu = text.code_unit_at(idx).to_int()
    if cu == 0x000A || cu == 0x000D {
      if idx > seg_start {
        buf.write_string(text.unsafe_substring(start=seg_start, end=idx))
      }
      idx = idx + 1
      seg_start = idx
    } else {
      idx = idx + 1
    }
  }
  if seg_start < len {
    buf.write_string(text.unsafe_substring(start=seg_start, end=len))
  }
  buf.to_string()
}

///|
/// Computes the saturating UTF-16 range end for `[start, start + length)`
/// without `Int32` wrap-around overflow.
///
/// Negative `start` is clamped to `0`. Non-positive `length` leaves the end
/// equal to the clamped `start`. Positive sums saturate at `2147483647`
/// (`Int32` max) using `Int64` arithmetic. If `max_len` is provided, the result
/// is finally clamped to `[0, max(0, max_len)]`.
pub fn saturating_range_end(
  start : Int32,
  length : Int32,
  max_len? : Int32,
) -> Int32 {
  let clamped_start : Int32 = if start < 0 { 0 } else { start }
  let raw_end : Int32 = if length <= 0 {
    clamped_start
  } else {
    let sum : Int64 = clamped_start.to_int64() + length.to_int64()
    let max_i32 : Int64 = 2147483647L
    if sum > max_i32 {
      2147483647
    } else {
      sum.to_int()
    }
  }
  match max_len {
    None => raw_end
    Some(limit) => {
      let safe_limit : Int32 = if limit < 0 { 0 } else { limit }
      if raw_end > safe_limit {
        safe_limit
      } else {
        raw_end
      }
    }
  }
}

///|
/// Decodes the Unicode scalar value (or lone surrogate code unit) starting at
/// valid UTF-16 index `offset` (`0 <= offset < text.length()`).
fn decode_scalar_at(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let cu = text.code_unit_at(offset).to_int()
  if is_high_surrogate(cu) && offset + 1 < len {
    let lo = text.code_unit_at(offset + 1).to_int()
    if is_low_surrogate(lo) {
      return 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
    }
  }
  cu
}

///|
/// Decodes the Unicode scalar value (or lone surrogate code unit) starting at
/// valid UTF-16 index `offset` (`0 <= offset < text.length()`), returning
/// `(code_point, next_offset)`.
fn decode_code_point_at(text : String, offset : Int32) -> (Int32, Int32) {
  let len = text.length()
  let cu = text.code_unit_at(offset).to_int()
  if is_high_surrogate(cu) && offset + 1 < len {
    let lo = text.code_unit_at(offset + 1).to_int()
    if is_low_surrogate(lo) {
      let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
      return (cp, offset + 2)
    }
  }
  (cu, offset + 1)
}

///|
/// Decodes the Unicode scalar value (or lone surrogate code unit) ending at
/// valid UTF-16 index `offset` (`0 < offset <= text.length()`), returning
/// `(code_point, start_offset)`.
fn decode_scalar_before(text : String, offset : Int32) -> (Int32, Int32) {
  let lo = text.code_unit_at(offset - 1).to_int()
  if is_low_surrogate(lo) && offset >= 2 {
    let hi = text.code_unit_at(offset - 2).to_int()
    if is_high_surrogate(hi) {
      let cp = 0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00)
      return (cp, offset - 2)
    }
  }
  (lo, offset - 1)
}
