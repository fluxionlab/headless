///|
/// UAX #29 `Grapheme_Cluster_Break = Control` (excluding CR `0x000D`,
/// LF `0x000A`, ZWNJ `0x200C`, and ZWJ `0x200D`). Lone surrogates are also
/// treated as Control so they never merge across combining marks.
fn is_gcb_control(cp : Int32) -> Bool {
  (cp >= 0x0000 && cp <= 0x0009) ||
  cp == 0x000B ||
  cp == 0x000C ||
  (cp >= 0x000E && cp <= 0x001F) ||
  (cp >= 0x007F && cp <= 0x009F) ||
  cp == 0x00AD ||
  cp == 0x061C ||
  cp == 0x180E ||
  cp == 0x200B ||
  cp == 0x200E ||
  cp == 0x200F ||
  (cp >= 0x2028 && cp <= 0x202E) ||
  (cp >= 0x2060 && cp <= 0x206F) ||
  (cp >= 0xD800 && cp <= 0xDFFF) ||
  cp == 0xFEFF ||
  (cp >= 0xFFF0 && cp <= 0xFFFB)
}

///|
/// UAX #29 `Grapheme_Cluster_Break = ZWJ` (`U+200D`).
fn is_gcb_zwj(cp : Int32) -> Bool {
  cp == 0x200D
}

///|
/// UAX #29 `Grapheme_Cluster_Break = Regional_Indicator` (`U+1F1E6..=U+1F1FF`).
fn is_gcb_regional_indicator(cp : Int32) -> Bool {
  cp >= 0x1F1E6 && cp <= 0x1F1FF
}

///|
/// UAX #29 `Grapheme_Cluster_Break = Extend`, covering combining diacritical
/// marks, variation selectors (`U+FE00..=U+FE0F`, `U+E0100..=U+E01EF`),
/// emoji skin-tone modifiers (`U+1F3FB..=U+1F3FF`), keycap `U+20E3`, ZWNJ
/// (`U+200C`), Japanese voiced marks, and emoji tag sequences (`U+E0020..=U+E007F`).
fn is_gcb_extend(cp : Int32) -> Bool {
  (cp >= 0x0300 && cp <= 0x036F) || // Combining Diacritical Marks
  (cp >= 0x0483 && cp <= 0x0489) || // Cyrillic combining marks
  (cp >= 0x0591 && cp <= 0x05BD) || // Hebrew accents/points
  cp == 0x05BF ||
  cp == 0x05C1 ||
  cp == 0x05C2 ||
  cp == 0x05C4 ||
  cp == 0x05C5 ||
  cp == 0x05C7 ||
  (cp >= 0x0610 && cp <= 0x061A) || // Arabic combining marks
  (cp >= 0x064B && cp <= 0x065F) ||
  cp == 0x0670 ||
  (cp >= 0x06D6 && cp <= 0x06DC) ||
  (cp >= 0x06DF && cp <= 0x06E4) ||
  cp == 0x06E7 ||
  cp == 0x06E8 ||
  (cp >= 0x06EA && cp <= 0x06ED) ||
  cp == 0x0711 ||
  (cp >= 0x0730 && cp <= 0x074A) ||
  (cp >= 0x07A6 && cp <= 0x07B0) ||
  (cp >= 0x07EB && cp <= 0x07F3) ||
  cp == 0x07FD ||
  cp == 0x0901 ||
  cp == 0x0902 ||
  cp == 0x093C ||
  (cp >= 0x0941 && cp <= 0x0948) ||
  cp == 0x094D ||
  (cp >= 0x0951 && cp <= 0x0957) ||
  cp == 0x0962 ||
  cp == 0x0963 ||
  cp == 0x0E31 ||
  (cp >= 0x0E34 && cp <= 0x0E3A) || // Thai combining marks
  (cp >= 0x0E47 && cp <= 0x0E4E) ||
  (cp >= 0x1AB0 && cp <= 0x1AFF) || // Combining Diacritical Marks Extended
  (cp >= 0x1DC0 && cp <= 0x1DFF) || // Combining Diacritical Marks Supplement
  cp == 0x200C || // ZWNJ
  (cp >= 0x20D0 && cp <= 0x20FF) || // Combining Diacritical Marks for Symbols (incl. 0x20E3)
  (cp >= 0x302A && cp <= 0x302F) || // Ideographic & Hangul tone marks
  cp == 0x3099 ||
  cp == 0x309A || // Hiragana/Katakana voiced sound marks
  (cp >= 0xFE00 && cp <= 0xFE0F) || // Variation Selectors 1..16
  (cp >= 0xFE20 && cp <= 0xFE2F) || // Combining Half Marks
  cp == 0xFF9E ||
  cp == 0xFF9F || // Halfwidth Katakana voiced sound marks
  (cp >= 0x1F3FB && cp <= 0x1F3FF) || // Emoji Fitzpatrick skin-tone modifiers
  (cp >= 0xE0020 && cp <= 0xE007F) || // Tag characters
  (cp >= 0xE0100 && cp <= 0xE01EF) // Variation Selectors Supplement
}

///|
/// Unicode `Extended_Pictographic` property used by UAX #29 GB11
/// (`Extended_Pictographic Extend* ZWJ × Extended_Pictographic`).
/// Strictly disjoint from skin-tone modifiers (`U+1F3FB..=U+1F3FF`) and
/// Regional Indicators (`U+1F1E6..=U+1F1FF`).
fn is_extended_pictographic(cp : Int32) -> Bool {
  cp == 0x00A9 ||
  cp == 0x00AE ||
  cp == 0x203C ||
  cp == 0x2049 ||
  cp == 0x2122 ||
  cp == 0x2139 ||
  (cp >= 0x2194 && cp <= 0x2199) ||
  cp == 0x21A9 ||
  cp == 0x21AA ||
  cp == 0x231A ||
  cp == 0x231B ||
  cp == 0x2328 ||
  cp == 0x2388 ||
  cp == 0x23CF ||
  (cp >= 0x23E9 && cp <= 0x23F3) ||
  (cp >= 0x23F8 && cp <= 0x23FA) ||
  cp == 0x24C2 ||
  cp == 0x25AA ||
  cp == 0x25AB ||
  cp == 0x25B6 ||
  cp == 0x25C0 ||
  (cp >= 0x25FB && cp <= 0x25FE) ||
  (cp >= 0x2600 && cp <= 0x2605) ||
  (cp >= 0x2607 && cp <= 0x2612) ||
  (cp >= 0x2614 && cp <= 0x2685) ||
  (cp >= 0x2690 && cp <= 0x2705) ||
  (cp >= 0x2708 && cp <= 0x2712) ||
  cp == 0x2714 ||
  cp == 0x2716 ||
  cp == 0x271D ||
  cp == 0x2721 ||
  cp == 0x2728 ||
  cp == 0x2733 ||
  cp == 0x2734 ||
  cp == 0x2744 ||
  cp == 0x2747 ||
  cp == 0x274C ||
  cp == 0x274E ||
  (cp >= 0x2753 && cp <= 0x2755) ||
  cp == 0x2757 ||
  (cp >= 0x2763 && cp <= 0x2767) ||
  (cp >= 0x2795 && cp <= 0x2797) ||
  cp == 0x27A1 ||
  cp == 0x27B0 ||
  cp == 0x27BF ||
  cp == 0x2934 ||
  cp == 0x2935 ||
  (cp >= 0x2B05 && cp <= 0x2B07) ||
  cp == 0x2B1B ||
  cp == 0x2B1C ||
  cp == 0x2B50 ||
  cp == 0x2B55 ||
  cp == 0x3030 ||
  cp == 0x303D ||
  cp == 0x3297 ||
  cp == 0x3299 ||
  (cp >= 0x1F000 && cp <= 0x1F0FF) ||
  (cp >= 0x1F10D && cp <= 0x1F10F) ||
  cp == 0x1F12F ||
  (cp >= 0x1F16C && cp <= 0x1F171) ||
  cp == 0x1F17E ||
  cp == 0x1F17F ||
  cp == 0x1F18E ||
  (cp >= 0x1F191 && cp <= 0x1F19A) ||
  (cp >= 0x1F1AD && cp <= 0x1F1E5) ||
  (cp >= 0x1F201 && cp <= 0x1F20F) ||
  cp == 0x1F21A ||
  cp == 0x1F22F ||
  (cp >= 0x1F232 && cp <= 0x1F23A) ||
  (cp >= 0x1F23C && cp <= 0x1F23F) ||
  (cp >= 0x1F249 && cp <= 0x1F3FA) ||
  (cp >= 0x1F400 && cp <= 0x1F53D) ||
  (cp >= 0x1F546 && cp <= 0x1F64F) ||
  (cp >= 0x1F680 && cp <= 0x1F6FF) ||
  (cp >= 0x1F774 && cp <= 0x1F77F) ||
  (cp >= 0x1F7D5 && cp <= 0x1F7FF) ||
  (cp >= 0x1F80C && cp <= 0x1F80F) ||
  (cp >= 0x1F848 && cp <= 0x1F84F) ||
  (cp >= 0x1F85A && cp <= 0x1F85F) ||
  (cp >= 0x1F888 && cp <= 0x1F88F) ||
  (cp >= 0x1F8AE && cp <= 0x1F8FF) ||
  (cp >= 0x1F90C && cp <= 0x1F93A) ||
  (cp >= 0x1F93C && cp <= 0x1F945) ||
  (cp >= 0x1F947 && cp <= 0x1FAFF) ||
  (cp >= 0x1FC00 && cp <= 0x1FFFD)
}

///|
fn is_hangul_l(cp : Int32) -> Bool {
  (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0xA960 && cp <= 0xA97C)
}

///|
fn is_hangul_v(cp : Int32) -> Bool {
  (cp >= 0x1160 && cp <= 0x11A7) || (cp >= 0xD7B0 && cp <= 0xD7C6)
}

///|
fn is_hangul_t(cp : Int32) -> Bool {
  (cp >= 0x11A8 && cp <= 0x11FF) || (cp >= 0xD7CB && cp <= 0xD7FB)
}

///|
fn is_hangul_lv(cp : Int32) -> Bool {
  cp >= 0xAC00 && cp <= 0xD7A3 && (cp - 0xAC00) % 28 == 0
}

///|
fn is_hangul_lvt(cp : Int32) -> Bool {
  cp >= 0xAC00 && cp <= 0xD7A3 && (cp - 0xAC00) % 28 != 0
}

///|
/// Single authoritative grapheme-cluster boundary predicate at UTF-16
/// code-unit index `offset`, implementing a practical UAX #29 rule subset:
///
/// Covered rules:
/// - UTF-16 surrogate-pair integrity (never splits a valid surrogate pair)
/// - `GB1` / `GB2`: start and end of text (`offset == 0 || offset == len`)
/// - `GB3`: `CR × LF` (`CRLF` kept intact)
/// - `GB4` / `GB5`: breaks around `Control`, `CR`, and `LF` (including lone
///   surrogates treated as `Control`)
/// - `GB6` / `GB7` / `GB8`: Hangul syllable composition (`L`, `V`, `T`, `LV`, `LVT`)
/// - `GB9`: `× (Extend | ZWJ)` covering combining diacritical marks, variation
///   selectors (`VS1–VS16` and supplement), emoji Fitzpatrick skin-tone
///   modifiers, keycap `U+20E3`, ZWNJ/ZWJ, Japanese voiced marks, and emoji tag
///   sequences
/// - `GB11`: Emoji ZWJ sequences (`Extended_Pictographic Extend* ZWJ × Extended_Pictographic`)
/// - `GB12` / `GB13`: Regional Indicator flag pairs (`U+1F1E6..=U+1F1FF`)
/// - `GB999`: `Any ÷ Any`
///
/// Explicitly NOT included (zero-table lightweight subset):
/// - Brahmic `SpacingMark` / `Prepend` tables (`GB9a` / `GB9b`)
/// - Indic conjunct cluster (`InCB`) tables (`GB9c`)
///
/// All grapheme snapping and stepping functions in this package derive from
/// this predicate, guaranteeing strict round-trip symmetry across all covered
/// grapheme boundaries.
pub fn is_grapheme_boundary(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset > len {
    return false
  }
  // GB1 / GB2: start and end of text are always grapheme boundaries.
  if offset == 0 || offset == len {
    return true
  }
  // Never split a valid UTF-16 surrogate pair or CRLF (also satisfies GB3).
  if !is_valid_offset(text, offset) {
    return false
  }
  let (prev_cp, prev_start) = decode_scalar_before(text, offset)
  let curr_cp = decode_scalar_at(text, offset)
  // GB4: (Control | CR | LF) ÷
  if prev_cp == 0x000D || prev_cp == 0x000A || is_gcb_control(prev_cp) {
    return true
  }
  // GB5: ÷ (Control | CR | LF)
  if curr_cp == 0x000D || curr_cp == 0x000A || is_gcb_control(curr_cp) {
    return true
  }
  // GB6: L × (L | V | LV | LVT)
  if is_hangul_l(prev_cp) &&
    (
      is_hangul_l(curr_cp) ||
      is_hangul_v(curr_cp) ||
      is_hangul_lv(curr_cp) ||
      is_hangul_lvt(curr_cp)
    ) {
    return false
  }
  // GB7: (LV | V) × (V | T)
  if (is_hangul_lv(prev_cp) || is_hangul_v(prev_cp)) &&
    (is_hangul_v(curr_cp) || is_hangul_t(curr_cp)) {
    return false
  }
  // GB8: (LVT | T) × T
  if (is_hangul_lvt(prev_cp) || is_hangul_t(prev_cp)) && is_hangul_t(curr_cp) {
    return false
  }
  // GB9: × (Extend | ZWJ)
  if is_gcb_extend(curr_cp) || is_gcb_zwj(curr_cp) {
    return false
  }
  // GB11: \p{Extended_Pictographic} Extend* ZWJ × \p{Extended_Pictographic}
  if is_gcb_zwj(prev_cp) && is_extended_pictographic(curr_cp) {
    let mut scan = prev_start
    while scan > 0 {
      let (cp, start) = decode_scalar_before(text, scan)
      if is_gcb_extend(cp) {
        scan = start
      } else {
        return !is_extended_pictographic(cp)
      }
    }
    return true
  }
  // GB12 / GB13: pair Regional Indicators from the start of the contiguous RI run.
  if is_gcb_regional_indicator(prev_cp) && is_gcb_regional_indicator(curr_cp) {
    let mut ri_count : Int32 = 1
    let mut scan = prev_start
    while scan > 0 {
      let (cp, start) = decode_scalar_before(text, scan)
      if is_gcb_regional_indicator(cp) {
        ri_count = ri_count + 1
        scan = start
      } else {
        break
      }
    }
    return ri_count % 2 == 0
  }
  // GB999: Any ÷ Any
  true
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps downward to the nearest
/// grapheme boundary defined by `is_grapheme_boundary` (practical UAX #29
/// subset excluding `GB9a`/`GB9b`/`GB9c`; returns `offset` itself if already
/// on a boundary).
pub fn snap_grapheme_down(text : String, offset : Int32) -> Int32 {
  let mut p = clamp_offset(text, offset)
  while p > 0 && !is_grapheme_boundary(text, p) {
    p = p - 1
  }
  p
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps upward to the nearest
/// grapheme boundary defined by `is_grapheme_boundary` (practical UAX #29
/// subset excluding `GB9a`/`GB9b`/`GB9c`; returns `offset` itself if already
/// on a boundary).
pub fn snap_grapheme_up(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let mut p = clamp_offset(text, offset)
  while p < len && !is_grapheme_boundary(text, p) {
    p = p + 1
  }
  p
}

///|
/// Returns the largest grapheme boundary (per `is_grapheme_boundary`,
/// practical UAX #29 subset excluding `GB9a`/`GB9b`/`GB9c`) strictly less than
/// `clamp_offset(text, offset)`, or `0` at the beginning of `text`.
pub fn prev_grapheme_offset(text : String, offset : Int32) -> Int32 {
  let off = clamp_offset(text, offset)
  if off <= 0 {
    return 0
  }
  snap_grapheme_down(text, off - 1)
}

///|
/// Returns the smallest grapheme boundary (per `is_grapheme_boundary`,
/// practical UAX #29 subset excluding `GB9a`/`GB9b`/`GB9c`) strictly greater
/// than `clamp_offset(text, offset)`, or `text.length()` at the end of `text`.
pub fn next_grapheme_offset(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let off = clamp_offset(text, offset)
  if off >= len {
    return len
  }
  snap_grapheme_up(text, off + 1)
}

///|
/// Counts the number of grapheme clusters in `text` as segmented by
/// `is_grapheme_boundary` (practical UAX #29 subset excluding
/// `GB9a`/`GB9b`/`GB9c`).
pub fn grapheme_count(text : String) -> Int32 {
  let len = text.length()
  let mut pos : Int32 = 0
  let mut count : Int32 = 0
  while pos < len {
    pos = next_grapheme_offset(text, pos)
    count = count + 1
  }
  count
}
