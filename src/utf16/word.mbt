///|
#derive(Eq)
priv enum WordCharClass {
  Newline
  Whitespace
  AsciiWord
  CjkWord
  PunctOrSymbol
}

///|
fn is_hard_newline_unit(cu : Int32) -> Bool {
  cu == 0x000A || cu == 0x000D
}

///|
fn is_horizontal_whitespace_cp(cp : Int32) -> Bool {
  cp == 0x0009 ||
  cp == 0x000B ||
  cp == 0x000C ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (cp >= 0x2000 && cp <= 0x200A) ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000
}

///|
fn is_ascii_word_cp(cp : Int32) -> Bool {
  (cp >= 0x0030 && cp <= 0x0039) || // '0'..'9'
  (cp >= 0x0041 && cp <= 0x005A) || // 'A'..'Z'
  (cp >= 0x0061 && cp <= 0x007A) || // 'a'..'z'
  cp == 0x005F // '_'
}

///|
fn is_cjk_word_cp(cp : Int32) -> Bool {
  (cp >= 0x1100 && cp <= 0x11FF) || // Hangul Jamo
  (cp >= 0x3040 && cp <= 0x30FF) || // Hiragana & Katakana
  (cp >= 0x3130 && cp <= 0x318F) || // Hangul Compatibility Jamo
  (cp >= 0x31F0 && cp <= 0x31FF) || // Katakana Phonetic Extensions
  (cp >= 0x3400 && cp <= 0x4DBF) || // CJK Unified Ideographs Ext A
  (cp >= 0x4E00 && cp <= 0x9FFF) || // CJK Unified Ideographs
  (cp >= 0xA960 && cp <= 0xA97F) || // Hangul Jamo Extended-A
  (cp >= 0xAC00 && cp <= 0xD7AF) || // Hangul Syllables
  (cp >= 0xD7B0 && cp <= 0xD7FF) || // Hangul Jamo Extended-B
  (cp >= 0xF900 && cp <= 0xFAFF) || // CJK Compatibility Ideographs
  (cp >= 0xFF66 && cp <= 0xFF9D) || // Halfwidth Katakana
  (cp >= 0x20000 && cp <= 0x2FA1F) || // CJK Ext B..F & Compat Supplement
  (cp >= 0x30000 && cp <= 0x323AF) // CJK Ext G..H
}

///|
/// Classifies the Extended Grapheme Cluster beginning at valid boundary `offset`.
fn classify_grapheme_at(text : String, offset : Int32) -> WordCharClass {
  let len = text.length()
  if offset < 0 || offset >= len {
    return WordCharClass::Whitespace
  }
  let cp = decode_scalar_at(text, offset)
  if is_hard_newline_unit(cp) {
    WordCharClass::Newline
  } else if is_horizontal_whitespace_cp(cp) {
    WordCharClass::Whitespace
  } else if is_ascii_word_cp(cp) {
    WordCharClass::AsciiWord
  } else if is_cjk_word_cp(cp) {
    WordCharClass::CjkWord
  } else {
    WordCharClass::PunctOrSymbol
  }
}

///|
/// Returns the UTF-16 offset of the start of the logical line containing
/// `offset` (immediately after the preceding `\r\n`, `\n`, or lone `\r`, or `0`).
pub fn line_start_offset(text : String, offset : Int32) -> Int32 {
  let mut pos = snap_offset_down(text, offset)
  while pos > 0 {
    let prev = text.code_unit_at(pos - 1).to_int()
    if is_hard_newline_unit(prev) {
      return pos
    }
    pos = pos - 1
  }
  0
}

///|
/// Returns the UTF-16 offset of the end of the logical line containing `offset`
/// (immediately before the trailing `\r\n`, `\n`, or lone `\r`, or at EOF).
pub fn line_end_offset(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let mut pos = snap_offset_down(text, offset)
  while pos < len {
    let curr = text.code_unit_at(pos).to_int()
    if is_hard_newline_unit(curr) {
      return pos
    }
    pos = pos + 1
  }
  len
}

///|
/// Advances to the next word boundary from `offset`, stepping in Extended
/// Grapheme Clusters so combining marks, surrogate pairs, ZWJ emoji, and
/// `\r\n` are never split.
///
/// Distinguishes hard newlines (`\r\n`, `\n`, lone `\r`), horizontal
/// whitespace, ASCII identifiers, CJK runs (including Hiragana, Katakana,
/// Hangul, BMP and non-BMP CJK ideographs), and punctuation/symbols/emoji.
pub fn next_word_offset(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let mut pos = snap_grapheme_down(text, offset)
  if pos >= len {
    return len
  }
  if classify_grapheme_at(text, pos) == WordCharClass::Newline {
    return next_grapheme_offset(text, pos)
  }
  while pos < len && classify_grapheme_at(text, pos) == WordCharClass::Whitespace {
    pos = next_grapheme_offset(text, pos)
  }
  if pos >= len || classify_grapheme_at(text, pos) == WordCharClass::Newline {
    return pos
  }
  let cls = classify_grapheme_at(text, pos)
  while pos < len && classify_grapheme_at(text, pos) == cls {
    pos = next_grapheme_offset(text, pos)
  }
  pos
}

///|
/// Moves backward to the previous word boundary from `offset`, stepping in
/// Extended Grapheme Clusters so combining marks, surrogate pairs, ZWJ emoji,
/// and `\r\n` are never split.
///
/// Symmetrically mirrors `next_word_offset` across hard newlines (`\r\n`, `\n`,
/// lone `\r`), horizontal whitespace, ASCII identifiers, CJK runs, and
/// punctuation/symbols/emoji.
pub fn prev_word_offset(text : String, offset : Int32) -> Int32 {
  let mut pos = snap_grapheme_up(text, offset)
  if pos <= 0 {
    return 0
  }
  let before = prev_grapheme_offset(text, pos)
  if classify_grapheme_at(text, before) == WordCharClass::Newline {
    return before
  }
  while pos > 0 {
    let p = prev_grapheme_offset(text, pos)
    if classify_grapheme_at(text, p) == WordCharClass::Whitespace {
      pos = p
    } else {
      break
    }
  }
  if pos <= 0 {
    return 0
  }
  let first = prev_grapheme_offset(text, pos)
  let cls = classify_grapheme_at(text, first)
  if cls == WordCharClass::Newline {
    return pos
  }
  pos = first
  while pos > 0 {
    let p = prev_grapheme_offset(text, pos)
    if classify_grapheme_at(text, p) == cls {
      pos = p
    } else {
      break
    }
  }
  pos
}
