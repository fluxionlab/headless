///|
/// Validates that `info` represents a well-formed in-bounds bijection on a list
/// of length `len`, covering all four `@delta.ReorderKind` variants without
/// aborting. Runs in O(1) for canonical `Reposition`/`Swap` and O(|moves|) for
/// explicit move lists.
pub fn validate_reorder_info(
  info : @delta.ReorderInfo,
  len : Int32,
) -> Result[Unit, String] {
  if len < 0 {
    return Err("negative list length")
  }
  if info.moved_count < 0 {
    return Err("negative moved_count")
  }
  if info.moved_count > 0 && len == 0 {
    return Err("reorder on empty list")
  }
  match info.affected_range {
    Some((lo, hi)) =>
      if lo < 0 || hi < lo || hi >= len {
        return Err("reorder affected_range out of bounds")
      }
    None => ()
  }
  if info.is_canonical_reposition() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) =>
        validate_block_range_checked(start, new_start, limit, len)
      _ => Err("canonical reposition missing range metadata")
    }
  } else if info.is_canonical_swap() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) => {
        match validate_block_range_checked(start, new_start, limit, len) {
          Err(msg) => return Err(msg)
          Ok(_) => ()
        }
        let dist = if start > new_start {
          start - new_start
        } else {
          new_start - start
        }
        if limit > 1 && dist < limit {
          return Err("swap ranges overlap")
        }
        Ok(())
      }
      _ => Err("canonical swap missing range metadata")
    }
  } else if info.is_permutation() {
    let plen = info.permutation_length()
    if plen < 0 || plen > len {
      return Err("reorder permutation length out of range")
    }
    Ok(())
  } else {
    match (info.kind, info.start, info.new_start, info.limit) {
      (Reposition | Swap, Some(start), Some(new_start), Some(limit)) => {
        if limit < 0 {
          return Err("negative reorder limit")
        }
        if start < 0 || new_start < 0 || start > len || new_start > len {
          return Err("reorder range index out of range")
        }
        if limit > 0 {
          if start >= len || limit > len - start {
            return Err("reorder start range out of bounds")
          }
          if new_start >= len || limit > len - new_start {
            return Err("reorder new_start range out of bounds")
          }
          if info.kind == Swap && start != new_start && limit > 1 {
            let dist = if start > new_start {
              start - new_start
            } else {
              new_start - start
            }
            if dist < limit {
              return Err("swap ranges overlap")
            }
          }
        }
      }
      _ => ()
    }
    validate_explicit_moves(info.moves(), len)
  }
}

///|
fn validate_block_range_checked(
  start : Int32,
  new_start : Int32,
  limit : Int32,
  len : Int32,
) -> Result[Unit, String] {
  if start < 0 || limit <= 0 || start >= len || limit > len - start {
    return Err("reorder start index out of range")
  }
  if new_start < 0 || new_start >= len || limit > len - new_start {
    return Err("reorder new_start index out of range")
  }
  Ok(())
}

///|
fn validate_explicit_moves(
  moves : Array[(Int32, Int32)],
  len : Int32,
) -> Result[Unit, String] {
  let mlen = moves.length()
  if mlen == 0 {
    return Ok(())
  }
  if mlen == 1 {
    let (old_idx, new_idx) = moves[0]
    if old_idx < 0 || old_idx >= len || new_idx < 0 || new_idx >= len {
      return Err("reorder index out of range")
    }
    if old_idx != new_idx {
      return Err("reorder moves must form a bijection")
    }
    return Ok(())
  }
  if mlen == 2 {
    let (o0, n0) = moves[0]
    let (o1, n1) = moves[1]
    if o0 < 0 ||
      o0 >= len ||
      n0 < 0 ||
      n0 >= len ||
      o1 < 0 ||
      o1 >= len ||
      n1 < 0 ||
      n1 >= len {
      return Err("reorder index out of range")
    }
    if o0 == o1 || n0 == n1 {
      return Err("duplicate reorder index")
    }
    if !((n0 == o0 || n0 == o1) && (n1 == o0 || n1 == o1)) {
      return Err("reorder moves must form a bijection")
    }
    return Ok(())
  }
  let mut min_idx : Int32 = len
  let mut max_idx : Int32 = -1
  for i = 0; i < mlen; i = i + 1 {
    let (old_idx, new_idx) = moves[i]
    if old_idx < 0 || old_idx >= len || new_idx < 0 || new_idx >= len {
      return Err("reorder index out of range")
    }
    let lo = if old_idx < new_idx { old_idx } else { new_idx }
    let hi = if old_idx > new_idx { old_idx } else { new_idx }
    if lo < min_idx {
      min_idx = lo
    }
    if hi > max_idx {
      max_idx = hi
    }
  }
  let span_i64 = max_idx.to_int64() - min_idx.to_int64() + 1L
  if span_i64 <= mlen.to_int64() * 4L && span_i64 <= 65536L {
    let span = span_i64.to_int()
    // Bit 1: seen as old_idx; Bit 2: seen as new_idx.
    let flags : FixedArray[Int32] = FixedArray::make(span, 0)
    for i = 0; i < mlen; i = i + 1 {
      let (old_idx, new_idx) = moves[i]
      let oi = old_idx - min_idx
      let ni = new_idx - min_idx
      if (flags[oi] & 1) != 0 {
        return Err("duplicate source reorder index")
      }
      flags[oi] = flags[oi] | 1
      if (flags[ni] & 2) != 0 {
        return Err("duplicate destination reorder index")
      }
      flags[ni] = flags[ni] | 2
    }
    for i = 0; i < mlen; i = i + 1 {
      let (_, new_idx) = moves[i]
      if (flags[new_idx - min_idx] & 1) == 0 {
        return Err("reorder moves must form a bijection")
      }
    }
    Ok(())
  } else {
    let flags : Map[Int32, Int32] = Map([], capacity=mlen)
    for i = 0; i < mlen; i = i + 1 {
      let (old_idx, new_idx) = moves[i]
      let of = flags.get(old_idx).unwrap_or(0)
      if (of & 1) != 0 {
        return Err("duplicate source reorder index")
      }
      flags.set(old_idx, of | 1)
      let nf = flags.get(new_idx).unwrap_or(0)
      if (nf & 2) != 0 {
        return Err("duplicate destination reorder index")
      }
      flags.set(new_idx, nf | 2)
    }
    for i = 0; i < mlen; i = i + 1 {
      let (_, new_idx) = moves[i]
      if (flags.get(new_idx).unwrap_or(0) & 1) == 0 {
        return Err("reorder moves must form a bijection")
      }
    }
    Ok(())
  }
}

///|
/// Computes the exact algebraic inverse of a previously validated `ReorderInfo`
/// for O(|moved|) transaction rollback.
fn invert_reorder_info(info : @delta.ReorderInfo) -> @delta.ReorderInfo {
  if info.moved_count == 0 {
    return info
  }
  if info.is_canonical_swap() {
    // Non-overlapping block swap is an involution.
    return info
  }
  if info.is_canonical_reposition() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) =>
        return @delta.ReorderInfo::from_reposition(new_start, start, limit)
      _ => ()
    }
  }
  if info.is_permutation() {
    let n = info.permutation_length()
    let inv : FixedArray[Int32] = FixedArray::make(n, 0)
    info.for_each_move(fn(old_idx, new_idx) { inv[old_idx] = new_idx })
    return @delta.ReorderInfo::from_permutation_owned(info.kind, inv)
  }
  let moves = info.moves()
  let mlen = moves.length()
  let rev : Array[(Int32, Int32)] = Array(capacity=mlen)
  for i = 0; i < mlen; i = i + 1 {
    let (old_idx, new_idx) = moves[i]
    rev.push((new_idx, old_idx))
  }
  @delta.ReorderInfo::from_moves_owned(info.kind, rev)
}

///|
/// Truncates `arr` to `new_len` while releasing all vacated backing-buffer
/// slots so MoonBit `Array` capacity never retains stale item/key references.
fn[T] truncate_array_released(arr : Array[T], new_len : Int32) -> Unit {
  let old_len = arr.length()
  if new_len >= old_len {
    return
  }
  if new_len <= 0 {
    arr.clear()
    arr.shrink_to_fit()
    return
  }
  let keep = arr[0]
  for i = new_len; i < old_len; i = i + 1 {
    arr[i] = keep
  }
  arr.truncate(new_len)
  let cap = arr.capacity()
  if cap > 64 && new_len * 4 <= cap {
    arr.shrink_to_fit()
  }
}

///|
/// In-place array splice with O(|inserted|) fast paths for tail append,
/// tail truncation, and same-length replacement.
fn[T] splice_array_in_place(
  arr : Array[T],
  start : Int32,
  delete_count : Int32,
  inserted : Array[T],
) -> Unit {
  let old_len = arr.length()
  let ins_len = inserted.length()
  if delete_count == 0 && ins_len == 0 {
    return
  }
  if start == old_len && delete_count == 0 {
    for i = 0; i < ins_len; i = i + 1 {
      arr.push(inserted[i])
    }
    return
  }
  if start + delete_count == old_len && ins_len == 0 {
    truncate_array_released(arr, start)
    return
  }
  if delete_count == ins_len {
    for i = 0; i < ins_len; i = i + 1 {
      arr[start + i] = inserted[i]
    }
    return
  }
  let tail_start = start + delete_count
  if ins_len < delete_count {
    for i = 0; i < ins_len; i = i + 1 {
      arr[start + i] = inserted[i]
    }
    let shift = delete_count - ins_len
    for i = tail_start; i < old_len; i = i + 1 {
      arr[i - shift] = arr[i]
    }
    truncate_array_released(arr, old_len - shift)
  } else {
    let grow = ins_len - delete_count
    let filler = inserted[0]
    for _i = 0; _i < grow; _i = _i + 1 {
      arr.push(filler)
    }
    for i = old_len - 1; i >= tail_start; i = i - 1 {
      arr[i + grow] = arr[i]
    }
    for i = 0; i < ins_len; i = i + 1 {
      arr[start + i] = inserted[i]
    }
  }
}
