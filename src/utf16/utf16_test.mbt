///|
fn collect_valid_offsets(text : String) -> Array[Int32] {
  let len = @utf16.utf16_len(text)
  let out : Array[Int32] = []
  let mut i : Int32 = 0
  while i <= len {
    if @utf16.is_valid_offset(text, i) {
      out.push(i)
    }
    i = i + 1
  }
  out
}

///|
fn collect_grapheme_boundaries(text : String) -> Array[Int32] {
  let len = @utf16.utf16_len(text)
  let out : Array[Int32] = []
  let mut i : Int32 = 0
  while i <= len {
    if @utf16.is_grapheme_boundary(text, i) {
      out.push(i)
    }
    i = i + 1
  }
  out
}

///|
fn verify_all_invariants(text : String) -> Unit raise {
  let len = @utf16.utf16_len(text)
  let valid = collect_valid_offsets(text)
  let egc = collect_grapheme_boundaries(text)

  // Out-of-bounds checks
  assert_false(@utf16.is_valid_offset(text, -1))
  assert_false(@utf16.is_valid_offset(text, len + 1))
  assert_false(@utf16.is_grapheme_boundary(text, -1))
  assert_false(@utf16.is_grapheme_boundary(text, len + 1))
  assert_eq(@utf16.clamp_offset(text, -100), 0)
  assert_eq(@utf16.clamp_offset(text, len + 100), len)

  // Start and end are always valid & EGC boundaries
  assert_true(@utf16.is_valid_offset(text, 0))
  assert_true(@utf16.is_valid_offset(text, len))
  assert_true(@utf16.is_grapheme_boundary(text, 0))
  assert_true(@utf16.is_grapheme_boundary(text, len))

  // Forward/backward code point walk matches valid offsets
  let cp_fwd : Array[Int32] = [0]
  let mut p : Int32 = 0
  while p < len {
    let nxt = @utf16.next_code_point_offset(text, p)
    assert_true(nxt > p)
    assert_true(@utf16.is_valid_offset(text, nxt))
    cp_fwd.push(nxt)
    p = nxt
  }
  assert_eq(cp_fwd, valid)

  let cp_bwd : Array[Int32] = [len]
  p = len
  while p > 0 {
    let prv = @utf16.prev_code_point_offset(text, p)
    assert_true(prv < p)
    assert_true(@utf16.is_valid_offset(text, prv))
    cp_bwd.push(prv)
    p = prv
  }
  cp_bwd.rev_in_place()
  assert_eq(cp_bwd, valid)

  // Forward/backward EGC walk matches EGC boundaries and grapheme_count
  let egc_fwd : Array[Int32] = [0]
  p = 0
  while p < len {
    let nxt = @utf16.next_grapheme_offset(text, p)
    assert_true(nxt > p)
    assert_true(@utf16.is_grapheme_boundary(text, nxt))
    egc_fwd.push(nxt)
    p = nxt
  }
  assert_eq(egc_fwd, egc)
  assert_eq(@utf16.grapheme_count(text), egc.length() - 1)

  let egc_bwd : Array[Int32] = [len]
  p = len
  while p > 0 {
    let prv = @utf16.prev_grapheme_offset(text, p)
    assert_true(prv < p)
    assert_true(@utf16.is_grapheme_boundary(text, prv))
    egc_bwd.push(prv)
    p = prv
  }
  egc_bwd.rev_in_place()
  assert_eq(egc_bwd, egc)

  // Strict round-trip symmetry on all EGC boundaries
  let mut k : Int32 = 0
  while k < egc.length() {
    let b = egc[k]
    assert_true(@utf16.is_valid_offset(text, b))
    assert_eq(@utf16.snap_grapheme_down(text, b), b)
    assert_eq(@utf16.snap_grapheme_up(text, b), b)
    if k + 1 < egc.length() {
      let next_b = @utf16.next_grapheme_offset(text, b)
      assert_eq(next_b, egc[k + 1])
      assert_eq(@utf16.prev_grapheme_offset(text, next_b), b)
      // Interior points within (b, next_b)
      let mut inner = b + 1
      while inner < next_b {
        assert_false(@utf16.is_grapheme_boundary(text, inner))
        assert_eq(@utf16.snap_grapheme_down(text, inner), b)
        assert_eq(@utf16.snap_grapheme_up(text, inner), next_b)
        assert_eq(@utf16.prev_grapheme_offset(text, inner), b)
        assert_eq(@utf16.next_grapheme_offset(text, inner), next_b)
        inner = inner + 1
      }
    } else {
      assert_eq(@utf16.next_grapheme_offset(text, b), len)
    }
    if k > 0 {
      let prev_b = @utf16.prev_grapheme_offset(text, b)
      assert_eq(prev_b, egc[k - 1])
      assert_eq(@utf16.next_grapheme_offset(text, prev_b), b)
    } else {
      assert_eq(@utf16.prev_grapheme_offset(text, b), 0)
    }
    k = k + 1
  }

  // Every code-unit offset: snap, word, and line invariants
  let mut i : Int32 = 0
  while i <= len {
    let sd = @utf16.snap_offset_down(text, i)
    let su = @utf16.snap_offset_up(text, i)
    assert_true(@utf16.is_valid_offset(text, sd))
    assert_true(@utf16.is_valid_offset(text, su))
    assert_true(sd <= i && i <= su)

    let nw = @utf16.next_word_offset(text, i)
    let pw = @utf16.prev_word_offset(text, i)
    assert_true(@utf16.is_grapheme_boundary(text, nw))
    assert_true(@utf16.is_grapheme_boundary(text, pw))
    if i < len {
      assert_true(nw > i)
    } else {
      assert_eq(nw, len)
    }
    if i > 0 {
      assert_true(pw < i)
    } else {
      assert_eq(pw, 0)
    }

    let ls = @utf16.line_start_offset(text, i)
    let le = @utf16.line_end_offset(text, i)
    assert_true(@utf16.is_grapheme_boundary(text, ls))
    assert_true(@utf16.is_grapheme_boundary(text, le))
    assert_true(ls <= sd && sd <= le)
    assert_eq(@utf16.line_start_offset(text, ls), ls)
    assert_eq(@utf16.line_end_offset(text, le), le)
    // Verify no hard newline inside [ls, le)
    let mut scan = ls
    while scan < le {
      let cu = text.code_unit_at(scan).to_int()
      assert_true(cu != 0x000A && cu != 0x000D)
      scan = scan + 1
    }

    // cluster_column_on_line / offset_at_cluster_column round-trip
    let gd = @utf16.snap_grapheme_down(text, i)
    let g_ls = @utf16.line_start_offset(text, gd)
    let g_le = @utf16.line_end_offset(text, gd)
    let col = @utf16.cluster_column_on_line(text, i)
    assert_true(col >= 0)
    assert_eq(@utf16.offset_at_cluster_column(text, g_ls, g_le, col), gd)

    // word_range_at returns cluster-aligned range within [0, len]
    let (ws, we) = @utf16.word_range_at(text, i)
    assert_true(0 <= ws && ws <= we && we <= len)
    assert_true(@utf16.is_grapheme_boundary(text, ws))
    assert_true(@utf16.is_grapheme_boundary(text, we))
    i = i + 1
  }
}

///|
test "empty string, single ASCII, and out-of-bounds clamping" {
  assert_eq(@utf16.utf16_len(""), 0)
  assert_eq(@utf16.grapheme_count(""), 0)
  assert_eq(@utf16.clamp_offset("", -5), 0)
  assert_eq(@utf16.clamp_offset("", 5), 0)
  assert_eq(@utf16.prev_code_point_offset("", 0), 0)
  assert_eq(@utf16.next_code_point_offset("", 0), 0)
  assert_eq(@utf16.prev_grapheme_offset("", 0), 0)
  assert_eq(@utf16.next_grapheme_offset("", 0), 0)
  assert_eq(@utf16.prev_word_offset("", 0), 0)
  assert_eq(@utf16.next_word_offset("", 0), 0)
  assert_eq(@utf16.line_start_offset("", 0), 0)
  assert_eq(@utf16.line_end_offset("", 0), 0)
  assert_eq(@utf16.slice_utf16("", -10, 10), "")
  verify_all_invariants("")
  verify_all_invariants("x")
  verify_all_invariants("   \t\u{3000}  ")
}

///|
test "surrogate pairs, lone surrogates, and CRLF/CR/LF boundaries" {
  // Valid surrogate pair: 😀 (UTF-16 len 2)
  let emoji = "😀"
  assert_eq(@utf16.utf16_len(emoji), 2)
  assert_true(@utf16.is_high_surrogate(emoji.code_unit_at(0).to_int()))
  assert_true(@utf16.is_low_surrogate(emoji.code_unit_at(1).to_int()))
  assert_true(@utf16.is_valid_offset(emoji, 0))
  assert_false(@utf16.is_valid_offset(emoji, 1))
  assert_true(@utf16.is_valid_offset(emoji, 2))
  assert_eq(@utf16.snap_offset_down(emoji, 1), 0)
  assert_eq(@utf16.snap_offset_up(emoji, 1), 2)
  assert_eq(@utf16.prev_code_point_offset(emoji, 1), 0)
  assert_eq(@utf16.next_code_point_offset(emoji, 1), 2)
  assert_eq(@utf16.slice_utf16(emoji, 1, 2), emoji)
  assert_eq(@utf16.slice_utf16(emoji, 0, 1), emoji)
  assert_eq(@utf16.slice_utf16(emoji, 1, 1), "")
  assert_eq(@utf16.slice_utf16("a😀b", 0, 2), "a😀")
  assert_eq(@utf16.slice_utf16("a😀b", 2, 4), "😀b")
  assert_eq(@utf16.slice_utf16("abc", 3, 1), "")
  assert_eq(@utf16.slice_utf16("abc", -5, 100), "abc")
  verify_all_invariants("a😀b")

  // Lone surrogates & reversed surrogates
  let hi = emoji.unsafe_substring(start=0, end=1)
  let lo = emoji.unsafe_substring(start=1, end=2)
  assert_eq(collect_valid_offsets(hi + "a"), [0, 1, 2])
  assert_eq(collect_valid_offsets("a" + lo), [0, 1, 2])
  assert_eq(collect_valid_offsets(lo + hi), [0, 1, 2])
  assert_eq(collect_valid_offsets(hi + hi), [0, 1, 2])
  assert_eq(collect_valid_offsets(lo + lo), [0, 1, 2])
  assert_eq(collect_valid_offsets(hi + hi + lo), [0, 1, 3])
  assert_eq(collect_valid_offsets(hi + lo + lo), [0, 2, 3])
  verify_all_invariants(hi + "a" + lo + lo + hi + hi + hi + lo + lo)
  verify_all_invariants(hi + "\u{0301}" + lo)

  // CRLF, lone CR, lone LF, and mixed newlines
  let crlf = "a\r\nb"
  assert_eq(collect_valid_offsets(crlf), [0, 1, 3, 4])
  assert_false(@utf16.is_valid_offset(crlf, 2))
  assert_eq(@utf16.snap_offset_down(crlf, 2), 1)
  assert_eq(@utf16.snap_offset_up(crlf, 2), 3)
  assert_eq(@utf16.slice_utf16(crlf, 2, 3), "\r\n")
  verify_all_invariants(crlf)
  verify_all_invariants("\r\n\r\r\n\n\r\u{0301}\n\u{0301}")
}

///|
test "extended grapheme clusters: ZWJ, skin-tone, VS16, keycap, combining, flags" {
  // ZWJ Family Emoji 👨‍👩‍👧‍👦 (4 non-BMP + 3 ZWJ = 11 UTF-16 units)
  let family = "👨‍👩‍👧‍👦"
  assert_eq(@utf16.utf16_len(family), 11)
  assert_eq(@utf16.grapheme_count(family), 1)
  assert_eq(collect_grapheme_boundaries(family), [0, 11])
  verify_all_invariants(family)

  // Skin-tone modifier + ZWJ 👩🏽‍💻 (2 + 2 + 1 + 2 = 7 UTF-16 units)
  let technologist = "👩🏽‍💻"
  assert_eq(@utf16.utf16_len(technologist), 7)
  assert_eq(@utf16.grapheme_count(technologist), 1)
  assert_eq(collect_grapheme_boundaries(technologist), [0, 7])
  verify_all_invariants(technologist)

  // Variation selector + ZWJ 🏳️‍🌈 (2 + 1 + 1 + 2 = 6 UTF-16 units)
  let rainbow_flag = "🏳️‍🌈"
  assert_eq(@utf16.utf16_len(rainbow_flag), 6)
  assert_eq(@utf16.grapheme_count(rainbow_flag), 1)
  assert_eq(collect_grapheme_boundaries(rainbow_flag), [0, 6])
  verify_all_invariants(rainbow_flag)

  // Heart on fire ❤️‍🔥 (1 + 1 + 1 + 2 = 5 UTF-16 units)
  let heart_fire = "❤️‍🔥"
  assert_eq(@utf16.utf16_len(heart_fire), 5)
  assert_eq(@utf16.grapheme_count(heart_fire), 1)
  verify_all_invariants(heart_fire)

  // Keycap sequence 1️⃣ ('1' + VS16 + U+20E3 = 3 UTF-16 units)
  let keycap = "1\u{FE0F}\u{20E3}"
  assert_eq(@utf16.utf16_len(keycap), 3)
  assert_eq(@utf16.grapheme_count(keycap), 1)
  assert_eq(collect_grapheme_boundaries(keycap), [0, 3])
  verify_all_invariants(keycap)

  // Combining diacritics e + U+0301, cafe + U+0301, multi-combining
  let e_acute = "e\u{0301}"
  assert_eq(@utf16.utf16_len(e_acute), 2)
  assert_eq(@utf16.grapheme_count(e_acute), 1)
  verify_all_invariants("cafe\u{0301}")
  verify_all_invariants("a\u{0301}\u{0327}b")

  // Even and odd Regional Indicator flag pairs: 🇺🇸🇨🇳 and 🇺🇸🇺
  let two_flags = "🇺🇸🇨🇳"
  assert_eq(@utf16.utf16_len(two_flags), 8)
  assert_eq(@utf16.grapheme_count(two_flags), 2)
  assert_eq(collect_grapheme_boundaries(two_flags), [0, 4, 8])
  verify_all_invariants(two_flags)

  let three_ri = "🇺🇸🇺"
  assert_eq(@utf16.utf16_len(three_ri), 6)
  assert_eq(@utf16.grapheme_count(three_ri), 2)
  assert_eq(collect_grapheme_boundaries(three_ri), [0, 4, 6])
  verify_all_invariants(three_ri)

  // Prefix before RI resets parity
  let prefix_flags = "A🇺🇸🇨🇳B"
  assert_eq(collect_grapheme_boundaries(prefix_flags), [0, 1, 5, 9, 10])
  verify_all_invariants(prefix_flags)

  // Negative GB11 cases: non-ExtPict + ZWJ + ExtPict must break before ExtPict
  let non_ep_zwj = "a\u{200D}😀"
  assert_eq(collect_grapheme_boundaries(non_ep_zwj), [0, 2, 4])
  verify_all_invariants(non_ep_zwj)

  // Double ZWJ breaks before second ExtPict
  let double_zwj = "😀\u{200D}\u{200D}😀"
  assert_eq(collect_grapheme_boundaries(double_zwj), [0, 4, 6])
  verify_all_invariants(double_zwj)

  // Stray skin-tone modifier + ZWJ + Emoji must break (Extend != ExtPict)
  let stray_tone_zwj = "🏽\u{200D}😀"
  assert_eq(collect_grapheme_boundaries(stray_tone_zwj), [0, 3, 5])
  verify_all_invariants(stray_tone_zwj)

  // Leading ZWJ + Emoji must break
  let leading_zwj = "\u{200D}😀"
  assert_eq(collect_grapheme_boundaries(leading_zwj), [0, 1, 3])
  verify_all_invariants(leading_zwj)

  // Control + combining mark breaks (GB4 beats GB9)
  let ctrl_comb = "\u{200B}\u{0301}"
  assert_eq(collect_grapheme_boundaries(ctrl_comb), [0, 1, 2])
  verify_all_invariants(ctrl_comb)

  // Mixed skin-tone couple 👩🏽‍🤝‍👨🏿, woman health worker 👩‍⚕️, England tag flag
  let couple = "👩🏽‍🤝‍👨🏿"
  assert_eq(@utf16.grapheme_count(couple), 1)
  verify_all_invariants(couple)

  let health_worker = "👩‍⚕️"
  assert_eq(@utf16.grapheme_count(health_worker), 1)
  verify_all_invariants(health_worker)

  let england_flag = "🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}"
  assert_eq(@utf16.grapheme_count(england_flag), 1)
  verify_all_invariants(england_flag)

  // Decomposed Hangul Jamo & Japanese NFD + halfwidth Katakana
  let hangul_jamo = "\u{1100}\u{1161}\u{11A8}"
  assert_eq(@utf16.grapheme_count(hangul_jamo), 1)
  verify_all_invariants(hangul_jamo + "안녕하세요")

  let jp_nfd = "か\u{3099}ｶ\u{FF9E}abc"
  assert_eq(@utf16.grapheme_count(jp_nfd), 5)
  assert_eq(@utf16.next_word_offset(jp_nfd, 0), 4)
  assert_eq(@utf16.prev_word_offset(jp_nfd, 4), 0)
  verify_all_invariants(jp_nfd)

  // Combined complex sequence
  let combined = "Hi " +
    family +
    technologist +
    rainbow_flag +
    keycap +
    e_acute +
    two_flags +
    three_ri +
    "!"
  verify_all_invariants(combined)
}

///|
test "word boundaries: no-whitespace mixed CJK/ASCII/punct/Emoji symmetry" {
  // N-02: No-whitespace mixed CJK, non-BMP CJK, ASCII, punctuation, and Emoji
  // Segments: "hello" [0..5], "世界𠀀" [5..9], "，!" [9..11], "👨‍👩‍👧‍👦" [11..22] -> punct+emoji are same class [9..22], "foo_1" [22..27], "かな한" [27..30]
  let mixed = "hello世界𠀀，!👨‍👩‍👧‍👦foo_1かな한"
  verify_all_invariants(mixed)

  let fwd : Array[Int32] = [0]
  let mut p : Int32 = 0
  let len = @utf16.utf16_len(mixed)
  while p < len {
    let nxt = @utf16.next_word_offset(mixed, p)
    assert_true(@utf16.is_grapheme_boundary(mixed, nxt))
    fwd.push(nxt)
    p = nxt
  }
  assert_eq(fwd, [0, 5, 9, 22, 27, 30])

  let bwd : Array[Int32] = [len]
  p = len
  while p > 0 {
    let prv = @utf16.prev_word_offset(mixed, p)
    assert_true(@utf16.is_grapheme_boundary(mixed, prv))
    bwd.push(prv)
    p = prv
  }
  bwd.rev_in_place()
  // Strict round-trip symmetry on whitespace-free mixed text
  assert_eq(bwd, fwd)

  // Combining accent attached to ASCII word stays intact
  let cafe = "cafe\u{0301}你好"
  assert_eq(@utf16.next_word_offset(cafe, 0), 5)
  assert_eq(@utf16.next_word_offset(cafe, 5), 7)
  assert_eq(@utf16.prev_word_offset(cafe, 7), 5)
  assert_eq(@utf16.prev_word_offset(cafe, 5), 0)
  // Interior of e + U+0301 (offset 4)
  assert_eq(@utf16.next_word_offset(cafe, 4), 5)
  assert_eq(@utf16.prev_word_offset(cafe, 4), 0)
  verify_all_invariants(cafe)

  // Interior of ZWJ emoji word
  let emoji_words = "abc 👩🏽‍💻 def"
  // "abc" [0..3], " " [3..4], "👩🏽‍💻" [4..11], " " [11..12], "def" [12..15]
  assert_eq(@utf16.next_word_offset(emoji_words, 6), 11)
  assert_eq(@utf16.prev_word_offset(emoji_words, 6), 4)
  verify_all_invariants(emoji_words)
}

///|
test "line boundaries and word boundaries consistency across LF, CRLF, and lone CR" {
  // N-02: Consistency across \n, \r\n, lone \r, and horizontal whitespace (incl. \u{3000})
  let doc = "  foo\u{3000}你好  \r\n  bar\rbaz\n  "
  verify_all_invariants(doc)

  // Line 1: "  foo\u{3000}你好  " -> [0, 10], newline \r\n at [10, 12]
  assert_eq(@utf16.line_start_offset(doc, 0), 0)
  assert_eq(@utf16.line_end_offset(doc, 0), 10)
  assert_eq(@utf16.line_start_offset(doc, 10), 0)
  assert_eq(@utf16.line_end_offset(doc, 10), 10)
  // Interior of \r\n (offset 11) snaps down to 10 (end of line 1)
  assert_eq(@utf16.line_start_offset(doc, 11), 0)
  assert_eq(@utf16.line_end_offset(doc, 11), 10)

  // Line 2: "  bar" -> [12, 17], lone \r at [17, 18]
  assert_eq(@utf16.line_start_offset(doc, 12), 12)
  assert_eq(@utf16.line_end_offset(doc, 12), 17)
  assert_eq(@utf16.line_start_offset(doc, 15), 12)
  assert_eq(@utf16.line_end_offset(doc, 15), 17)

  // Line 3: "baz" -> [18, 21], \n at [21, 22]
  assert_eq(@utf16.line_start_offset(doc, 18), 18)
  assert_eq(@utf16.line_end_offset(doc, 18), 21)

  // Line 4: "  " -> [22, 24]
  assert_eq(@utf16.line_start_offset(doc, 22), 22)
  assert_eq(@utf16.line_end_offset(doc, 22), 24)
  assert_eq(@utf16.line_start_offset(doc, 24), 22)
  assert_eq(@utf16.line_end_offset(doc, 24), 24)

  // Word navigation across newlines and horizontal whitespace
  assert_eq(@utf16.next_word_offset(doc, 0), 5) // "  foo"
  assert_eq(@utf16.next_word_offset(doc, 5), 8) // "\u{3000}你好"
  assert_eq(@utf16.next_word_offset(doc, 8), 10) // "  " stops before \r\n
  assert_eq(@utf16.next_word_offset(doc, 10), 12) // crosses \r\n
  assert_eq(@utf16.next_word_offset(doc, 12), 17) // "  bar"
  assert_eq(@utf16.next_word_offset(doc, 17), 18) // crosses lone \r
  assert_eq(@utf16.next_word_offset(doc, 18), 21) // "baz"
  assert_eq(@utf16.next_word_offset(doc, 21), 22) // crosses \n
  assert_eq(@utf16.next_word_offset(doc, 22), 24) // trailing "  "

  // Backward word navigation across newlines
  assert_eq(@utf16.prev_word_offset(doc, 24), 22) // trailing "  " stops after \n
  assert_eq(@utf16.prev_word_offset(doc, 22), 21) // crosses \n
  assert_eq(@utf16.prev_word_offset(doc, 21), 18) // "baz"
  assert_eq(@utf16.prev_word_offset(doc, 18), 17) // crosses lone \r
  assert_eq(@utf16.prev_word_offset(doc, 17), 14) // "bar"
  assert_eq(@utf16.prev_word_offset(doc, 14), 12) // "  " stops after \r\n
  assert_eq(@utf16.prev_word_offset(doc, 12), 10) // crosses \r\n
  assert_eq(@utf16.prev_word_offset(doc, 10), 6) // "你好  "
  assert_eq(@utf16.prev_word_offset(doc, 6), 2) // "foo\u{3000}"
  assert_eq(@utf16.prev_word_offset(doc, 2), 0) // leading "  "
}

///|
test "saturating_range_end prevents Int32 overflow across all extrema" {
  let max_i32 : Int32 = 2147483647
  let min_i32 : Int32 = -2147483648

  // Normal sums
  assert_eq(@utf16.saturating_range_end(0, 0), 0)
  assert_eq(@utf16.saturating_range_end(10, 25), 35)
  assert_eq(@utf16.saturating_range_end(10, 25, max_len=20), 20)
  assert_eq(@utf16.saturating_range_end(10, 25, max_len=100), 35)

  // Overflow saturation without wrap-around
  assert_eq(@utf16.saturating_range_end(max_i32, 1), max_i32)
  assert_eq(@utf16.saturating_range_end(1, max_i32), max_i32)
  assert_eq(@utf16.saturating_range_end(1073741824, 1073741824), max_i32)
  assert_eq(@utf16.saturating_range_end(max_i32, max_i32), max_i32)
  assert_eq(@utf16.saturating_range_end(2000000000, 2000000000), max_i32)
  assert_eq(@utf16.saturating_range_end(max_i32, max_i32, max_len=500), 500)
  assert_eq(
    @utf16.saturating_range_end(max_i32, max_i32, max_len=max_i32),
    max_i32,
  )

  // Negative start clamping
  assert_eq(@utf16.saturating_range_end(-10, 5), 5)
  assert_eq(@utf16.saturating_range_end(min_i32, 10), 10)
  assert_eq(@utf16.saturating_range_end(min_i32, max_i32), max_i32)
  assert_eq(@utf16.saturating_range_end(min_i32, min_i32), 0)

  // Non-positive length leaves clamped start
  assert_eq(@utf16.saturating_range_end(15, 0), 15)
  assert_eq(@utf16.saturating_range_end(15, -5), 15)
  assert_eq(@utf16.saturating_range_end(15, min_i32), 15)
  assert_eq(@utf16.saturating_range_end(15, -5, max_len=10), 10)

  // Negative max_len clamps to 0
  assert_eq(@utf16.saturating_range_end(10, 5, max_len=0), 0)
  assert_eq(@utf16.saturating_range_end(10, 5, max_len=-1), 0)
  assert_eq(@utf16.saturating_range_end(max_i32, max_i32, max_len=min_i32), 0)
}

///|
test "deterministic seeded random Unicode stress test for all boundary invariants" {
  let hi = "😀".unsafe_substring(start=0, end=1)
  let lo = "😀".unsafe_substring(start=1, end=2)
  let atoms : Array[String] = [
    "a", "Z", "9", "_", ".", "!", " ", "\t", "\u{3000}", "\n", "\r", "\r\n", "\u{0301}",
    "\u{0327}", "\u{FE0F}", "\u{20E3}", "\u{200D}", "\u{200C}", "\u{200B}", "🏽",
    "🏿", "😀", "👩", "👨", "💻", "❤", "🔥", "🏳", "🌈", "🇺", "🇸", "🇨",
    "🇳", "汉", "あ", "한", "𠀀", "，", "क", "\u{093E}", "க", "\u{0BBF}", "ক",
    "\u{09BF}", "\u{09BE}", "\u{0600}", "\u{070F}", "\u{110BD}", hi, lo,
  ]
  let atom_count : UInt = atoms.length().reinterpret_as_uint()
  let mut state : UInt = 0x9E3779B9U
  let mut case_idx : Int32 = 0
  while case_idx < 150 {
    // Deterministic xorshift32
    state = state ^ (state << 13)
    state = state ^ (state >> 17)
    state = state ^ (state << 5)
    let pieces : Int32 = (state % 14U).reinterpret_as_int() + 1
    let buf = StringBuilder()
    let mut j : Int32 = 0
    while j < pieces {
      state = state ^ (state << 13)
      state = state ^ (state >> 17)
      state = state ^ (state << 5)
      let idx : Int32 = (state % atom_count).reinterpret_as_int()
      buf.write_string(atoms[idx])
      j = j + 1
    }
    verify_all_invariants(buf.to_string())
    case_idx = case_idx + 1
  }
}

///|
test "REQ-5: slice_utf16 preserves extended grapheme clusters and slice_utf16_codepoints retains code-point alignment" {
  // Combining mark: e + U+0301 (UTF-16 len 2, 1 EGC)
  let e_acute = "e\u{0301}"
  assert_eq(@utf16.slice_utf16(e_acute, 0, 1), e_acute)
  assert_eq(@utf16.slice_utf16(e_acute, 1, 2), e_acute)
  assert_eq(@utf16.slice_utf16(e_acute, 1, 1), "")
  assert_eq(@utf16.slice_utf16_codepoints(e_acute, 0, 1), "e")
  assert_eq(@utf16.slice_utf16_codepoints(e_acute, 1, 2), "\u{0301}")

  // Flag Regional Indicator pair: 🇨🇳 (UTF-16 len 4, 1 EGC)
  let cn = "🇨🇳"
  assert_eq(@utf16.slice_utf16(cn, 0, 1), cn)
  assert_eq(@utf16.slice_utf16(cn, 0, 2), cn)
  assert_eq(@utf16.slice_utf16(cn, 1, 3), cn)
  assert_eq(@utf16.slice_utf16(cn, 2, 4), cn)
  assert_eq(@utf16.slice_utf16_codepoints(cn, 0, 1), "🇨")
  assert_eq(@utf16.slice_utf16_codepoints(cn, 0, 2), "🇨")
  assert_eq(@utf16.slice_utf16_codepoints(cn, 2, 4), "🇳")

  // Two flags: 🇺🇸🇨🇳 (boundaries 0, 4, 8)
  let two_flags = "🇺🇸🇨🇳"
  assert_eq(@utf16.slice_utf16(two_flags, 0, 2), "🇺🇸")
  assert_eq(@utf16.slice_utf16(two_flags, 2, 6), two_flags)
  assert_eq(@utf16.slice_utf16(two_flags, 4, 5), "🇨🇳")
  assert_eq(@utf16.slice_utf16_codepoints(two_flags, 2, 6), "🇸🇨")

  // Skin-tone modifier: 👋🏽 (UTF-16 len 4, 1 EGC)
  let wave = "👋🏽"
  assert_eq(@utf16.slice_utf16(wave, 0, 2), wave)
  assert_eq(@utf16.slice_utf16(wave, 2, 4), wave)
  assert_eq(@utf16.slice_utf16_codepoints(wave, 0, 2), "👋")
  assert_eq(@utf16.slice_utf16_codepoints(wave, 2, 4), "🏽")

  // ZWJ Family Emoji: 👨‍👩‍👧‍👦 (UTF-16 len 11, 1 EGC)
  let family = "👨‍👩‍👧‍👦"
  assert_eq(@utf16.slice_utf16(family, 0, 2), family)
  assert_eq(@utf16.slice_utf16(family, 2, 5), family)
  assert_eq(@utf16.slice_utf16(family, 9, 10), family)
  assert_eq(@utf16.slice_utf16("x" + family + "y", 3, 6), family)
  assert_eq(@utf16.slice_utf16_codepoints(family, 0, 2), "👨")
  assert_eq(@utf16.slice_utf16_codepoints(family, 2, 3), "\u{200D}")

  // Surrogate pair & CRLF preservation in slice_utf16_codepoints
  assert_eq(@utf16.slice_utf16_codepoints("a😀b", 0, 2), "a😀")
  assert_eq(@utf16.slice_utf16_codepoints("a😀b", 2, 4), "😀b")
  assert_eq(@utf16.slice_utf16_codepoints("a\r\nb", 2, 3), "\r\n")
  assert_eq(@utf16.slice_utf16_codepoints("abc", 3, 1), "")
  assert_eq(@utf16.slice_utf16_codepoints("abc", -5, 100), "abc")
  assert_eq(@utf16.slice_utf16_codepoints("", -5, 5), "")
}

///|
test "REQ-5: GB9a SpacingMark, GB9b Prepend, and interaction with GB4/GB5/GB11/GB12/GB13" {
  // GB9a SpacingMark across Indic / SEA scripts
  let devanagari = "क\u{093E}" // Devanagari KA + AA
  assert_eq(@utf16.grapheme_count(devanagari), 1)
  assert_eq(collect_grapheme_boundaries(devanagari), [0, 2])
  assert_eq(@utf16.slice_utf16(devanagari, 0, 1), devanagari)
  verify_all_invariants(devanagari)

  let tamil = "க\u{0BBF}" // Tamil KA + vowel sign I
  assert_eq(@utf16.grapheme_count(tamil), 1)
  assert_eq(collect_grapheme_boundaries(tamil), [0, 2])
  verify_all_invariants(tamil)

  let bengali = "ক\u{09BF}" // Bengali KA + vowel sign I
  assert_eq(@utf16.grapheme_count(bengali), 1)
  assert_eq(collect_grapheme_boundaries(bengali), [0, 2])
  verify_all_invariants(bengali)

  // Additional SpacingMark & Other_Grapheme_Extend Indic vowel signs
  let indic_mix = "क\u{0903}க\u{0BC6}க\u{0BBE}ক\u{09BE}ก\u{0E33}"
  assert_eq(@utf16.grapheme_count(indic_mix), 5)
  verify_all_invariants(indic_mix)

  // GB9b Prepend (Arabic, Syriac, Malayalam, Kaithi, Sharada)
  assert_eq(@utf16.grapheme_count("\u{0600}a"), 1)
  assert_eq(@utf16.grapheme_count("\u{0600}123"), 3)
  assert_eq(@utf16.grapheme_count("\u{06DD}1"), 1)
  assert_eq(@utf16.grapheme_count("\u{070F}a"), 1)
  assert_eq(@utf16.grapheme_count("\u{0890}5"), 1)
  assert_eq(@utf16.grapheme_count("\u{08E2}x"), 1)
  assert_eq(@utf16.grapheme_count("\u{110BD}1"), 1)
  assert_eq(@utf16.grapheme_count("\u{110CD}a"), 1)
  assert_eq(@utf16.grapheme_count("\u{0600}\u{070F}a"), 1)
  assert_eq(collect_grapheme_boundaries("a\u{0600}"), [0, 1, 2])
  verify_all_invariants("\u{0600}123\u{070F}a\u{110BD}1")

  // GB4 / GB5 priority strictly beats GB9a / GB9b (including lone surrogates)
  let hi = "😀".unsafe_substring(start=0, end=1)
  assert_eq(collect_grapheme_boundaries("\u{200B}\u{093E}"), [0, 1, 2])
  assert_eq(collect_grapheme_boundaries("\r\u{093E}"), [0, 1, 2])
  assert_eq(collect_grapheme_boundaries("\n\u{093E}"), [0, 1, 2])
  assert_eq(collect_grapheme_boundaries(hi + "\u{093E}"), [0, 1, 2])
  assert_eq(collect_grapheme_boundaries("\u{0600}\u{200B}"), [0, 1, 2])
  assert_eq(collect_grapheme_boundaries("\u{0600}\r\n"), [0, 1, 3])
  assert_eq(collect_grapheme_boundaries("\u{0600}\n"), [0, 1, 2])
  assert_eq(collect_grapheme_boundaries("\u{0600}" + hi), [0, 1, 2])
  verify_all_invariants("\u{0600}\r\n\u{093E}\u{0600}\u{200B}\u{093E}" + hi + "\u{093E}")

  // Critical interactions: Prepend + RI + RI, Prepend + ExtPict + ZWJ + ExtPict, ExtPict + SpacingMark + ZWJ + ExtPict
  let prepend_flag = "\u{0600}🇺🇸"
  assert_eq(@utf16.grapheme_count(prepend_flag), 1)
  assert_eq(collect_grapheme_boundaries(prepend_flag), [0, 5])
  verify_all_invariants(prepend_flag)

  let prepend_3ri = "\u{0600}🇺🇸🇺"
  assert_eq(@utf16.grapheme_count(prepend_3ri), 2)
  assert_eq(collect_grapheme_boundaries(prepend_3ri), [0, 5, 7])
  verify_all_invariants(prepend_3ri)

  let flag_prepend_flag = "🇺🇸\u{0600}🇨🇳"
  assert_eq(@utf16.grapheme_count(flag_prepend_flag), 2)
  assert_eq(collect_grapheme_boundaries(flag_prepend_flag), [0, 4, 9])
  verify_all_invariants(flag_prepend_flag)

  let prepend_zwj = "\u{0600}👨‍👩‍👧‍👦"
  assert_eq(@utf16.grapheme_count(prepend_zwj), 1)
  assert_eq(collect_grapheme_boundaries(prepend_zwj), [0, 12])
  verify_all_invariants(prepend_zwj)

  // SpacingMark is NOT Extend, so GB11 must NOT bridge across SpacingMark
  let ep_sm_zwj_ep = "😀\u{093E}\u{200D}😀"
  assert_eq(@utf16.grapheme_count(ep_sm_zwj_ep), 2)
  assert_eq(collect_grapheme_boundaries(ep_sm_zwj_ep), [0, 4, 6])
  verify_all_invariants(ep_sm_zwj_ep)

  let ep_tamil_sm_zwj_ep = "👩\u{0BBF}\u{200D}💻"
  assert_eq(@utf16.grapheme_count(ep_tamil_sm_zwj_ep), 2)
  assert_eq(collect_grapheme_boundaries(ep_tamil_sm_zwj_ep), [0, 4, 6])
  verify_all_invariants(ep_tamil_sm_zwj_ep)
}

///|
test "REQ-5: 2,000 continuous Regional Indicator flags linear count and column operations" {
  let buf = StringBuilder()
  let mut i : Int32 = 0
  while i < 2000 {
    buf.write_string("🇺🇸")
    i = i + 1
  }
  let flags = buf.to_string()
  assert_eq(@utf16.utf16_len(flags), 8000)
  assert_eq(@utf16.grapheme_count(flags), 2000)
  assert_eq(@utf16.cluster_column_on_line(flags, 8000), 2000)
  assert_eq(@utf16.cluster_column_on_line(flags, 4000), 1000)
  assert_eq(@utf16.offset_at_cluster_column(flags, 0, 8000, 1500), 6000)
  assert_eq(@utf16.next_word_offset(flags, 0), 8000)
  // Odd RI trailing sequence
  assert_eq(@utf16.grapheme_count(flags + "🇺"), 2001)
}

///|
test "REQ-5: replace_utf16_range and sanitize_single_line" {
  // replace_utf16_range: empty, insert, reversed, cluster interior, clamping
  assert_eq(@utf16.replace_utf16_range("", 0, 0, "hi"), "hi")
  assert_eq(@utf16.replace_utf16_range("", -5, 10, "hi"), "hi")
  assert_eq(@utf16.replace_utf16_range("abc", 1, 2, "XY"), "aXYc")
  assert_eq(@utf16.replace_utf16_range("abc", 1, 1, "XY"), "aXYbc")
  assert_eq(@utf16.replace_utf16_range("abc", 2, 1, "X"), "abXc")
  assert_eq(@utf16.replace_utf16_range("abc", -10, 100, "z"), "z")
  assert_eq(@utf16.replace_utf16_range("abc", 1, 3, ""), "a")

  // Never splits ZWJ family emoji, flags, skin-tone, combining marks, or CRLF
  let fam_str = "a👨‍👩‍👧‍👦b"
  assert_eq(@utf16.replace_utf16_range(fam_str, 3, 5, "X"), "aXb")
  assert_eq(@utf16.replace_utf16_range(fam_str, 5, 5, "X"), "aX👨‍👩‍👧‍👦b")
  assert_eq(@utf16.replace_utf16_range("a🇺🇸b", 1, 3, "🇨🇳"), "a🇨🇳b")
  assert_eq(@utf16.replace_utf16_range("a👋🏽b", 2, 3, "!"), "a!b")
  assert_eq(@utf16.replace_utf16_range("cafe\u{0301}!", 4, 5, "s"), "cafs!")
  assert_eq(@utf16.replace_utf16_range("a\r\nb", 2, 2, "X"), "aX\r\nb")
  assert_eq(@utf16.replace_utf16_range("a\r\nb", 2, 3, ""), "ab")

  // sanitize_single_line: fast path & stripping \n / \r / \r\n verbatim
  assert_eq(@utf16.sanitize_single_line(""), "")
  assert_eq(
    @utf16.sanitize_single_line("hello 世界 👨‍👩‍👧‍👦 🇺🇸"),
    "hello 世界 👨‍👩‍👧‍👦 🇺🇸",
  )
  assert_eq(@utf16.sanitize_single_line("a\nb\r\nc\rd"), "abcd")
  assert_eq(@utf16.sanitize_single_line("\r\n\n\r\r\n"), "")
  assert_eq(
    @utf16.sanitize_single_line("line1😀\r\nline2👨‍👩‍👧‍👦\nline3\r世界"),
    "line1😀line2👨‍👩‍👧‍👦line3世界",
  )
}

///|
test "REQ-5: cluster_column_on_line and offset_at_cluster_column round-trip" {
  // Line 0: "a👨‍👩‍👧‍👦e\u{0301}" (clusters: [0,1], [1,12], [12,14] -> 3 cols), "\r\n" at [14,16]
  // Line 1: "🇺🇸क\u{093E}\u{0600}b" (clusters: [16,20], [20,22], [22,24] -> 3 cols), "\n" at [24,25]
  // Line 2: "" (empty line at [25,25]), "\r" at [25,26]
  // Line 3: "世界" (clusters: [26,27], [27,28] -> 2 cols)
  let text = "a👨‍👩‍👧‍👦e\u{0301}\r\n🇺🇸क\u{093E}\u{0600}b\n\r世界"
  assert_eq(@utf16.cluster_column_on_line("", 0), 0)
  assert_eq(@utf16.offset_at_cluster_column("", 0, 0, 3), 0)

  // Line 0
  assert_eq(@utf16.cluster_column_on_line(text, 0), 0)
  assert_eq(@utf16.cluster_column_on_line(text, 1), 1)
  assert_eq(@utf16.cluster_column_on_line(text, 5), 1) // interior of family snaps down to 1
  assert_eq(@utf16.cluster_column_on_line(text, 12), 2)
  assert_eq(@utf16.cluster_column_on_line(text, 13), 2) // interior of e+0301 snaps down to 12
  assert_eq(@utf16.cluster_column_on_line(text, 14), 3)
  assert_eq(@utf16.cluster_column_on_line(text, 15), 3) // interior of \r\n snaps down to 14
  assert_eq(@utf16.offset_at_cluster_column(text, 0, 14, -3), 0)
  assert_eq(@utf16.offset_at_cluster_column(text, 0, 14, 0), 0)
  assert_eq(@utf16.offset_at_cluster_column(text, 0, 14, 1), 1)
  assert_eq(@utf16.offset_at_cluster_column(text, 0, 14, 2), 12)
  assert_eq(@utf16.offset_at_cluster_column(text, 0, 14, 3), 14)
  assert_eq(@utf16.offset_at_cluster_column(text, 0, 14, 99), 14)

  // Line 1
  assert_eq(@utf16.cluster_column_on_line(text, 16), 0)
  assert_eq(@utf16.cluster_column_on_line(text, 18), 0) // interior of 🇺🇸
  assert_eq(@utf16.cluster_column_on_line(text, 20), 1)
  assert_eq(@utf16.cluster_column_on_line(text, 22), 2)
  assert_eq(@utf16.cluster_column_on_line(text, 24), 3)
  assert_eq(@utf16.offset_at_cluster_column(text, 16, 24, 0), 16)
  assert_eq(@utf16.offset_at_cluster_column(text, 16, 24, 1), 20)
  assert_eq(@utf16.offset_at_cluster_column(text, 16, 24, 2), 22)
  assert_eq(@utf16.offset_at_cluster_column(text, 16, 24, 3), 24)
  assert_eq(@utf16.offset_at_cluster_column(text, 16, 24, 50), 24)

  // Line 2 (empty) and Line 3 (after lone \r)
  assert_eq(@utf16.cluster_column_on_line(text, 25), 0)
  assert_eq(@utf16.cluster_column_on_line(text, 26), 0)
  assert_eq(@utf16.cluster_column_on_line(text, 27), 1)
  assert_eq(@utf16.cluster_column_on_line(text, 28), 2)
  assert_eq(@utf16.offset_at_cluster_column(text, 26, 28, 1), 27)
  assert_eq(@utf16.offset_at_cluster_column(text, 26, 28, 2), 28)
  // Reversed / out-of-bounds clamping
  assert_eq(@utf16.offset_at_cluster_column(text, 20, 16, 2), 20)
  assert_eq(@utf16.offset_at_cluster_column(text, -5, 1000, 1000), 28)
}

///|
test "REQ-5: word_range_at covers ASCII, CJK, punctuation, whitespace, Emoji, combining marks, and line/EOF edges" {
  // Aligns with prism word_range_at semantics
  let text = "hello, 世界! foo_123  cafe\u{0301}\nsecond line\r\n\nlast"
  // "hello" [0, 5)
  assert_eq(@utf16.word_range_at(text, 0), (0, 5))
  assert_eq(@utf16.word_range_at(text, 4), (0, 5))
  assert_eq(@utf16.slice_utf16(text, 0, 5), "hello")
  // "," [5, 6)
  assert_eq(@utf16.word_range_at(text, 5), (5, 6))
  // " " [6, 7)
  assert_eq(@utf16.word_range_at(text, 6), (6, 7))
  // "世界" [7, 9)
  assert_eq(@utf16.word_range_at(text, 7), (7, 9))
  assert_eq(@utf16.word_range_at(text, 8), (7, 9))
  // "!" [9, 10)
  assert_eq(@utf16.word_range_at(text, 9), (9, 10))
  // "foo_123" [11, 18)
  assert_eq(@utf16.word_range_at(text, 14), (11, 18))
  // "  " [18, 20)
  assert_eq(@utf16.word_range_at(text, 18), (18, 20))
  // "cafe\u{0301}" [20, 25), interior offset 24 between 'e' and U+0301
  assert_eq(@utf16.word_range_at(text, 24), (20, 25))
  // At '\n' (offset 25) immediately after "cafe\u{0301}" falls back to "cafe\u{0301}"
  assert_eq(@utf16.word_range_at(text, 25), (20, 25))
  // Inside "\r\n" (offset 38) after "line" [33, 37) falls back to "line"
  assert_eq(@utf16.word_range_at(text, 37), (33, 37))
  assert_eq(@utf16.word_range_at(text, 38), (33, 37))
  // Empty line at offset 39 (between "\r\n" and "\n") returns (39, 39)
  assert_eq(@utf16.word_range_at(text, 39), (39, 39))
  // EOF falls back to "last" [40, 44)
  let len = @utf16.utf16_len(text)
  assert_eq(@utf16.word_range_at(text, len), (40, 44))
  assert_eq(@utf16.word_range_at(text, len + 50), (40, 44))
  assert_eq(@utf16.word_range_at(text, -10), (0, 5))

  // Empty text, leading newline, trailing newline, lone CR
  assert_eq(@utf16.word_range_at("", 0), (0, 0))
  assert_eq(@utf16.word_range_at("", -5), (0, 0))
  assert_eq(@utf16.word_range_at("\nhello", 0), (0, 0))
  assert_eq(@utf16.word_range_at("abc\n", 4), (4, 4))
  assert_eq(@utf16.word_range_at("abc\r\n", 5), (5, 5))
  assert_eq(@utf16.word_range_at("abc\rdef", 3), (0, 3))
  assert_eq(@utf16.word_range_at("abc\r\rdef", 4), (4, 4))

  // ZWJ Emoji, flags, and non-BMP CJK
  let rich = "a 👨‍👩‍👧‍👦 🇺🇸🇨🇳 𠀀한あ"
  assert_eq(@utf16.word_range_at(rich, 5), (2, 13))
  assert_eq(@utf16.slice_utf16(rich, 2, 13), "👨‍👩‍👧‍👦")
  assert_eq(@utf16.word_range_at(rich, 16), (14, 22))
  assert_eq(@utf16.slice_utf16(rich, 14, 22), "🇺🇸🇨🇳")
  assert_eq(@utf16.word_range_at(rich, 24), (23, 27))
  assert_eq(@utf16.slice_utf16(rich, 23, 27), "𠀀한あ")
}
