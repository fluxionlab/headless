///|
test "wb: scalar decoding handles BMP, surrogate pairs, and lone surrogates" {
  let emoji = "😀" // U+1F600
  assert_eq(decode_scalar_at(emoji, 0), 0x1F600)
  assert_eq(decode_scalar_before(emoji, 2), (0x1F600, 0))

  // Non-BMP CJK U+20000
  let cjk = "𠀀"
  assert_eq(decode_scalar_at(cjk, 0), 0x20000)
  assert_eq(decode_scalar_before(cjk, 2), (0x20000, 0))
  assert_true(is_cjk_word_cp(0x20000))
  assert_true(classify_grapheme_at(cjk, 0) == WordCharClass::CjkWord)

  // Lone surrogates decode as raw code units and classify as Control
  let hi = emoji.unsafe_substring(start=0, end=1)
  let lo = emoji.unsafe_substring(start=1, end=2)
  assert_eq(decode_scalar_at(hi, 0), 0xD83D)
  assert_eq(decode_scalar_before(lo, 1), (0xDE00, 0))
  assert_true(is_gcb_control(0xD83D))
  assert_true(is_gcb_control(0xDE00))
}

///|
test "wb: skin-tone modifiers and regional indicators are disjoint from Extended_Pictographic" {
  // Skin-tone modifiers must be Extend and NOT Extended_Pictographic
  let mut cp : Int32 = 0x1F3FB
  while cp <= 0x1F3FF {
    assert_true(is_gcb_extend(cp))
    assert_false(is_extended_pictographic(cp))
    cp = cp + 1
  }
  // Regional Indicators must NOT be Extended_Pictographic
  cp = 0x1F1E6
  while cp <= 0x1F1FF {
    assert_true(is_gcb_regional_indicator(cp))
    assert_false(is_extended_pictographic(cp))
    cp = cp + 1
  }
}

///|
test "wb: word classifier separates all five classes accurately" {
  assert_true(classify_grapheme_at("\n", 0) == WordCharClass::Newline)
  assert_true(classify_grapheme_at("\r", 0) == WordCharClass::Newline)
  assert_true(classify_grapheme_at("\r\n", 0) == WordCharClass::Newline)
  assert_true(classify_grapheme_at(" ", 0) == WordCharClass::Whitespace)
  assert_true(classify_grapheme_at("\t", 0) == WordCharClass::Whitespace)
  assert_true(classify_grapheme_at("\u{3000}", 0) == WordCharClass::Whitespace)
  assert_true(classify_grapheme_at("a", 0) == WordCharClass::AsciiWord)
  assert_true(classify_grapheme_at("_", 0) == WordCharClass::AsciiWord)
  assert_true(classify_grapheme_at("汉", 0) == WordCharClass::CjkWord)
  assert_true(classify_grapheme_at("あ", 0) == WordCharClass::CjkWord)
  assert_true(classify_grapheme_at("한", 0) == WordCharClass::CjkWord)
  assert_true(classify_grapheme_at("𰀀", 0) == WordCharClass::CjkWord)
  assert_true(classify_grapheme_at("，", 0) == WordCharClass::PunctOrSymbol)
  assert_true(classify_grapheme_at("!", 0) == WordCharClass::PunctOrSymbol)
  assert_true(classify_grapheme_at("👨‍👩‍👧‍👦", 0) == WordCharClass::PunctOrSymbol)
}
