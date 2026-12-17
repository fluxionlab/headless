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

///|
test "wb: GCB predicates and Extended_Pictographic are mutually disjoint across Unicode ranges" {
  // Check BMP + SMP/SIP (0x0000..=0x2FFFF) and Tags/VS Supplement (0xE0000..=0xE01FF)
  let check_range = fn(lo : Int32, hi : Int32) -> Unit raise {
    let mut cp = lo
    while cp <= hi {
      let mut primary_hits : Int32 = 0
      if cp == 0x000D {
        primary_hits = primary_hits + 1
      }
      if cp == 0x000A {
        primary_hits = primary_hits + 1
      }
      if is_gcb_control(cp) {
        primary_hits = primary_hits + 1
      }
      if is_gcb_zwj(cp) {
        primary_hits = primary_hits + 1
      }
      if is_gcb_regional_indicator(cp) {
        primary_hits = primary_hits + 1
      }
      if is_gcb_extend(cp) {
        primary_hits = primary_hits + 1
      }
      if is_gcb_spacing_mark(cp) {
        primary_hits = primary_hits + 1
      }
      if is_gcb_prepend(cp) {
        primary_hits = primary_hits + 1
      }
      if is_hangul_l(cp) ||
        is_hangul_v(cp) ||
        is_hangul_t(cp) ||
        is_hangul_lv(cp) ||
        is_hangul_lvt(cp) {
        primary_hits = primary_hits + 1
      }
      assert_true(primary_hits <= 1)
      if is_extended_pictographic(cp) {
        assert_eq(primary_hits, 0)
      }
      cp = cp + 1
    }
  }
  check_range(0x0000, 0x2FFFF)
  check_range(0xE0000, 0xE01FF)
}

///|
test "wb: scan_next_cluster_from_boundary matches is_grapheme_boundary 100% across GB9a/GB9b/GB11/GB12/GB13 corpus" {
  let assert_scanner_matches_predicate = fn(text : String) -> Unit raise {
    let len = text.length()
    let pred_bounds : Array[Int32] = []
    let mut i : Int32 = 0
    while i <= len {
      if is_grapheme_boundary(text, i) {
        pred_bounds.push(i)
      }
      i = i + 1
    }
    let scan_bounds : Array[Int32] = [0]
    let mut pos : Int32 = 0
    let mut total_steps : Int32 = 0
    while pos < len {
      let (nxt, steps) = scan_next_cluster_with_steps(text, pos)
      assert_true(nxt > pos)
      scan_bounds.push(nxt)
      pos = nxt
      total_steps = total_steps + steps
    }
    assert_eq(scan_bounds, pred_bounds)
    let (cnt, cnt_steps) = grapheme_count_with_steps(text)
    assert_eq(cnt, pred_bounds.length() - 1)
    assert_eq(cnt_steps, total_steps)
  }

  let hi = "😀".unsafe_substring(start=0, end=1)
  let lo = "😀".unsafe_substring(start=1, end=2)
  let fixed_cases : Array[String] = [
    "",
    "a",
    "\r\n",
    "\u{0600}🇺🇸",
    "\u{0600}🇺🇸🇺",
    "\u{0600}🇺🇸🇨🇳",
    "🇺🇸\u{0600}🇨🇳",
    "🇺\u{0600}🇨🇳",
    "\u{0600}👨‍👩‍👧‍👦",
    "\u{0600}😀\u{200D}😀",
    "😀\u{093E}\u{200D}😀",
    "👩\u{0BBF}\u{200D}💻",
    "क\u{093E}க\u{0BBF}ক\u{09BF}ক\u{09BE}க\u{0BBE}",
    "\u{0600}\u{070F}\u{110BD}a",
    "\u{0600}\r\n\u{093E}\u{200B}\u{093E}",
    "\u{0600}\u{1100}\u{1161}\u{11A8}",
    "😀\u{200D}\u{0301}\u{200D}😀",
    "\u{0600}" + hi + "\u{093E}" + lo,
  ]
  let mut k : Int32 = 0
  while k < fixed_cases.length() {
    assert_scanner_matches_predicate(fixed_cases[k])
    k = k + 1
  }

  // Seeded random stress covering GB9a/GB9b/GB11/GB12/GB13/Hangul/Control/Surrogates
  let atoms : Array[String] = [
    "a", "\r", "\n", "\r\n", "\u{200B}", "\u{0301}", "\u{FE0F}", "\u{200D}", "🏽",
    "😀", "👩", "💻", "🇺", "🇸", "\u{093E}", "\u{0BBF}", "\u{09BF}", "\u{09BE}",
    "\u{0600}", "\u{070F}", "\u{110BD}", "\u{1100}", "\u{1161}", "\u{11A8}", hi,
    lo,
  ]
  let atom_count : UInt = atoms.length().reinterpret_as_uint()
  let mut state : UInt = 0x517CC1B7U
  let mut idx : Int32 = 0
  while idx < 200 {
    state = state ^ (state << 13)
    state = state ^ (state >> 17)
    state = state ^ (state << 5)
    let pieces : Int32 = (state % 16U).reinterpret_as_int() + 1
    let buf = StringBuilder()
    let mut j : Int32 = 0
    while j < pieces {
      state = state ^ (state << 13)
      state = state ^ (state >> 17)
      state = state ^ (state << 5)
      let a_idx : Int32 = (state % atom_count).reinterpret_as_int()
      buf.write_string(atoms[a_idx])
      j = j + 1
    }
    assert_scanner_matches_predicate(buf.to_string())
    idx = idx + 1
  }
}

///|
test "wb: 2,000 continuous Regional Indicator flags run in strict O(N) steps" {
  let buf = StringBuilder()
  let mut i : Int32 = 0
  while i < 2000 {
    buf.write_string("🇺🇸")
    i = i + 1
  }
  let flags_2000 = buf.to_string()
  assert_eq(flags_2000.length(), 8000)
  // 2,000 flags = 4,000 Regional Indicator code points
  let code_point_count : Int32 = 4000
  let (count, steps) = grapheme_count_with_steps(flags_2000)
  assert_eq(count, 2000)
  // Strict linear O(N) bound: steps <= 2 * code_point_count (exact: 5999)
  assert_true(steps <= 2 * code_point_count)
  assert_eq(steps, 5999)

  // Odd RI count: 2,000 flags + 1 trailing RI = 2,001 clusters, 4,001 code points
  let flags_odd = flags_2000 + "🇺"
  let (odd_count, odd_steps) = grapheme_count_with_steps(flags_odd)
  assert_eq(odd_count, 2001)
  assert_true(odd_steps <= 2 * (code_point_count + 1))

  // Prepend + 2,000 flags = 2,000 clusters (first cluster is Prepend + RI + RI)
  let prepend_flags = "\u{0600}" + flags_2000
  let (p_count, p_steps) = grapheme_count_with_steps(prepend_flags)
  assert_eq(p_count, 2000)
  assert_true(p_steps <= 2 * (code_point_count + 1))
}
