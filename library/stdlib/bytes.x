module std.bytes

// Package bytes implements functions for the manipulation of byte slices.
// It is analogous to the facilities of the strings package.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/bytes/bytes.go, src/bytes/buffer.go, src/bytes/reader.go
// API map:
//   Equal / Compare                        -> bytes.equal / bytes.compare
//   Count                                  -> bytes.count
//   Contains / ContainsAny / ContainsRune / ContainsFunc
//                                          -> contains / contains_any /
//                                             contains_rune / contains_func
//   Index / IndexByte / IndexRune / IndexAny / IndexFunc
//                                          -> index / index_byte /
//                                             index_rune / index_any / index_func
//   LastIndex / LastIndexByte / LastIndexRune / LastIndexAny / LastIndexFunc
//                                          -> last_index / last_index_byte /
//                                             last_index_rune / last_index_any /
//                                             last_index_func
//   Split / SplitN / SplitAfter / SplitAfterN
//                                          -> split / split_n / split_after /
//                                             split_after_n
//   Fields / FieldsFunc / Join             -> fields / fields_func / join
//   HasPrefix / HasSuffix                  -> has_prefix / has_suffix
//   Map                                    -> map
//   Repeat                                 -> repeat
//   ToUpper / ToLower / ToTitle / Title    -> to_upper / to_lower / to_title / title
//   ToValidUTF8                            -> to_valid_utf8
//   Trim / TrimLeft / TrimRight / TrimSpace
//                                          -> trim / trim_left / trim_right / trim_space
//   TrimFunc / TrimLeftFunc / TrimRightFunc-> trim_func / trim_left_func / trim_right_func
//   TrimPrefix / TrimSuffix                -> trim_prefix / trim_suffix
//   Runes                                  -> runes
//   Replace / ReplaceAll                   -> replace / replace_all
//   EqualFold                              -> equal_fold
//   Cut / CutPrefix / CutSuffix / CutLast  -> cut / cut_prefix / cut_suffix / cut_last
//   Clone                                  -> clone
//   Buffer, NewBuffer, NewBufferString     -> class Buffer, new_buffer,
//                                             new_buffer_string; methods keep
//                                             their Go names in snake_case
//   Reader, NewReader                      -> class Reader, new_reader
//
// Deviations:
//   * Go's []byte is an [integer] array, one element per byte (0..255), as in
//     io, hex, fnv and bufio.  There is no slice header; every function
//     returns a fresh array, so Go's "shares the underlying array" clauses for
//     Split/Trim/Cut/Bytes are not observable — callers get copies.
//   * Sub-slicing is bytes.slice(b, from, to) where Go writes s[i:j], and
//     []byte(s) / string(b) are bytes.from_string / bytes.to_string.
//   * Go's multi-value returns become result classes: CutPrefix/CutSuffix use
//     CutResult (the unused side is empty), ReadRune uses RuneResult, and the
//     (n, err) pairs reuse io.Result / io.BytesResult / io.ByteResult.
//   * Buffer.Truncate clamps an out-of-range n instead of panicking, and a
//     negative Grow clamps to zero.  Reader.Seek and ReadAt return Go's errors
//     instead of panicking.
//   * ToUpperSpecial / ToLowerSpecial / ToTitleSpecial need unicode.SpecialCase
//     tables and are deferred, as are Append*/Copy (no in-place slice growth)
//     and Buffer.AvailableBuffer / iter.go sequences (DEFERRED.md).
//   * The zero value of Buffer and Reader works, as in Go.

import std.errors
import std.io
import std.strings
import std.unicode
import std.unicode.utf8

// ---- constants ------------------------------------------------------------

/// MinRead is the minimum slice size passed to Buffer.ReadFrom.
export let bytes_MinRead: integer = 512

let bytes_small_buffer_size: integer = 64

// ---- internal byte helpers ------------------------------------------------

function bytes_at(b: [integer], i: integer) -> integer {
    if i < 0 || i >= b.length() {
        return 0
    }
    return b[i] & 0xFF
}

function bytes_string_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

/// bytes_zeros returns a zero-filled byte array of length n.
function bytes_zeros(n: integer) -> [integer] {
    let out: [integer] = []
    let mut i = 0
    while i < n {
        out.push(0)
        i = i + 1
    }
    return out
}

function bytes_copy_range(src: [integer], from: integer, to: integer) -> [integer] {
    let out: [integer] = []
    if from < 0 {
        from = 0
    }
    if to > src.length() {
        to = src.length()
    }
    let mut i = from
    while i < to {
        out.push(src[i] & 0xFF)
        i = i + 1
    }
    return out
}

function bytes_append_range(out: [integer], src: [integer], from: integer, to: integer) {
    let mut i = from
    while i < to {
        out.push(src[i] & 0xFF)
        i = i + 1
    }
}

// bytes_match_at reports whether s[at:at+n] equals pat[0:n].  The caller
// guarantees at + n <= s.length() and n <= pat.length().
function bytes_match_at(s: [integer], at: integer, pat: [integer], n: integer) -> boolean {
    let mut k = 0
    while k < n {
        if bytes_at(s, at + k) != bytes_at(pat, k) {
            return false
        }
        k = k + 1
    }
    return true
}

function bytes_is_cont(b: integer) -> boolean {
    return b >= 0x80 && b <= 0xBF
}

function bytes_rune_start(b: integer) -> boolean {
    return (b & 0xC0) != 0x80
}

// bytes_rune_len_at returns the width of the UTF-8 sequence at i (>= 1),
// following Go's utf8.DecodeRune acceptance rules.
function bytes_rune_len_at(s: [integer], i: integer) -> integer {
    let b0 = bytes_at(s, i)
    if b0 < 0x80 {
        return 1
    }
    if b0 < 0xC2 {
        return 1
    }
    if b0 < 0xE0 {
        if i + 1 >= s.length() || !bytes_is_cont(bytes_at(s, i + 1)) {
            return 1
        }
        return 2
    }
    if b0 < 0xF0 {
        if i + 2 >= s.length() || !bytes_is_cont(bytes_at(s, i + 1)) || !bytes_is_cont(bytes_at(s, i + 2)) {
            return 1
        }
        if b0 == 0xE0 && bytes_at(s, i + 1) < 0xA0 {
            return 1
        }
        if b0 == 0xED && bytes_at(s, i + 1) >= 0xA0 {
            return 1
        }
        return 3
    }
    if b0 < 0xF5 {
        if i + 3 >= s.length() || !bytes_is_cont(bytes_at(s, i + 1)) ||
            !bytes_is_cont(bytes_at(s, i + 2)) || !bytes_is_cont(bytes_at(s, i + 3)) {
            return 1
        }
        if b0 == 0xF0 && bytes_at(s, i + 1) < 0x90 {
            return 1
        }
        if b0 == 0xF4 && bytes_at(s, i + 1) >= 0x90 {
            return 1
        }
        return 4
    }
    return 1
}

// bytes_decode_rune decodes the code point at i, storing its byte width in
// width[0].  Invalid input yields RuneError with width 1; the end of the slice
// yields RuneError with width 0, exactly like utf8.DecodeRune.
function bytes_decode_rune(s: [integer], i: integer, width: [integer]) -> integer {
    if i < 0 || i >= s.length() {
        width[0] = 0
        return utf8.RuneError
    }
    let n = bytes_rune_len_at(s, i)
    width[0] = n
    if n == 1 {
        let b0 = bytes_at(s, i)
        if b0 < 0x80 {
            return b0
        }
        return utf8.RuneError
    }
    let mut r = 0
    if n == 2 {
        r = bytes_at(s, i) & 0x1F
    } else if n == 3 {
        r = bytes_at(s, i) & 0x0F
    } else {
        r = bytes_at(s, i) & 0x07
    }
    let mut k = 1
    while k < n {
        r = (r << 6) | (bytes_at(s, i + k) & 0x3F)
        k = k + 1
    }
    return r
}

// bytes_decode_last_rune decodes the last code point of s[:end], storing its
// width in width[0].  It mirrors utf8.DecodeLastRune.
function bytes_decode_last_rune(s: [integer], end: integer, width: [integer]) -> integer {
    if end <= 0 {
        width[0] = 0
        return utf8.RuneError
    }
    let last = bytes_at(s, end - 1)
    if last < 0x80 {
        width[0] = 1
        return last
    }
    let mut lim = end - 4
    if lim < 0 {
        lim = 0
    }
    let mut j = end - 2
    while j >= lim {
        if bytes_rune_start(bytes_at(s, j)) {
            let probe: [integer] = [0]
            let r = bytes_decode_rune(s, j, probe)
            if probe[0] > 0 && j + probe[0] == end {
                width[0] = probe[0]
                return r
            }
        }
        j = j - 1
    }
    width[0] = 1
    return utf8.RuneError
}

function bytes_runes_contains(set: [integer], r: integer) -> boolean {
    let mut i = 0
    while i < set.length() {
        if set[i] == r {
            return true
        }
        i = i + 1
    }
    return false
}

// bytes_cutset_runes decodes a UTF-8 cutset into its code points.
function bytes_cutset_runes(cutset: [integer]) -> [integer] {
    let out: [integer] = []
    let mut i = 0
    while i < cutset.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(cutset, i, width)
        out.push(r)
        let w = width[0]
        if w <= 0 {
            break
        }
        i = i + w
    }
    return out
}

function bytes_append_rune(out: [integer], r: integer) {
    let tmp: [integer] = [0, 0, 0, 0]
    let w = utf8.encode_rune(tmp, 0, r)
    let mut i = 0
    while i < w {
        out.push(tmp[i] & 0xFF)
        i = i + 1
    }
}

// ---- conversion -----------------------------------------------------------

/// from_string returns the bytes of s.
export function bytes_from_string(s: string) -> [integer] {
    let out: [integer] = []
    let n = string_length(s)
    let mut i = 0
    while i < n {
        out.push(bytes_string_byte(s, i))
        i = i + 1
    }
    return out
}

/// to_string returns the string made of b's bytes.
export function bytes_to_string(b: [integer]) -> string {
    return strings.from_bytes(b, 0, b.length())
}

/// slice returns a copy of b[from:to], clamped to the array.
export function bytes_slice(b: [integer], from: integer, to: integer) -> [integer] {
    return bytes_copy_range(b, from, to)
}

// ---- equality and comparison ----------------------------------------------

/// Equal reports whether a and b are the same length and contain the same
/// bytes.  A nil argument is equivalent to an empty slice.
export function bytes_equal(a: [integer], b: [integer]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    let mut i = 0
    while i < a.length() {
        if bytes_at(a, i) != bytes_at(b, i) {
            return false
        }
        i = i + 1
    }
    return true
}

/// Compare returns an integer comparing two byte slices lexicographically.
/// The result is 0 if a == b, -1 if a < b, and +1 if a > b.
export function bytes_compare(a: [integer], b: [integer]) -> integer {
    let n = a.length()
    if b.length() < n {
        n = b.length()
    }
    let mut i = 0
    while i < n {
        let x = bytes_at(a, i)
        let y = bytes_at(b, i)
        if x < y {
            return -1
        }
        if x > y {
            return 1
        }
        i = i + 1
    }
    if a.length() < b.length() {
        return -1
    }
    if a.length() > b.length() {
        return 1
    }
    return 0
}

// ---- counting and searching ----------------------------------------------

/// Count counts the number of non-overlapping instances of sep in s.
/// If sep is empty, Count returns 1 + the number of UTF-8 runes in s.
export function bytes_count(s: [integer], sep: [integer]) -> integer {
    if sep.length() == 0 {
        let mut n = 0
        let mut i = 0
        while i < s.length() {
            let width: [integer] = [0]
            bytes_decode_rune(s, i, width)
            if width[0] <= 0 {
                break
            }
            i = i + width[0]
            n = n + 1
        }
        return n + 1
    }
    let n = sep.length()
    if n > s.length() {
        return 0
    }
    let mut count = 0
    let mut i = 0
    while i + n <= s.length() {
        if bytes_match_at(s, i, sep, n) {
            count = count + 1
            i = i + n
        } else {
            i = i + 1
        }
    }
    return count
}

/// Contains reports whether subslice is within b.
export function bytes_contains(b: [integer], subslice: [integer]) -> boolean {
    return bytes_index(b, subslice) >= 0
}

/// ContainsAny reports whether any of the UTF-8 code points in chars occur in b.
export function bytes_contains_any(b: [integer], chars: string) -> boolean {
    return bytes_index_any(b, chars) >= 0
}

/// ContainsRune reports whether r occurs in the UTF-8 bytes of b.
export function bytes_contains_rune(b: [integer], r: integer) -> boolean {
    return bytes_index_rune(b, r) >= 0
}

/// ContainsFunc reports whether any code point of b satisfies f.
export function bytes_contains_func(b: [integer], f: (integer) -> boolean) -> boolean {
    return bytes_index_func(b, f) >= 0
}

/// Index returns the index of the first instance of sep in s, or -1.
export function bytes_index(s: [integer], sep: [integer]) -> integer {
    let n = sep.length()
    if n == 0 {
        return 0
    }
    if n > s.length() {
        return -1
    }
    let mut i = 0
    while i + n <= s.length() {
        if bytes_match_at(s, i, sep, n) {
            return i
        }
        i = i + 1
    }
    return -1
}

/// IndexByte returns the index of the first instance of c in b, or -1.
export function bytes_index_byte(b: [integer], c: integer) -> integer {
    let want = c & 0xFF
    let mut i = 0
    while i < b.length() {
        if bytes_at(b, i) == want {
            return i
        }
        i = i + 1
    }
    return -1
}

/// IndexRune returns the index of the first instance of r in b.  For
/// RuneError, it returns the first instance of any invalid UTF-8 sequence.
export function bytes_index_rune(s: [integer], r: integer) -> integer {
    if r >= 0 && r < 0x80 {
        return bytes_index_byte(s, r)
    }
    if r == utf8.RuneError {
        let mut i = 0
        while i < s.length() {
            let width: [integer] = [0]
            let r1 = bytes_decode_rune(s, i, width)
            if r1 == utf8.RuneError {
                return i
            }
            if width[0] <= 0 {
                return -1
            }
            i = i + width[0]
        }
        return -1
    }
    if !utf8.valid_rune(r) {
        return -1
    }
    let tmp: [integer] = [0, 0, 0, 0]
    let w = utf8.encode_rune(tmp, 0, r)
    return bytes_index(s, bytes_copy_range(tmp, 0, w))
}

/// IndexAny returns the index of the first occurrence in s of any of the UTF-8
/// code points in chars, or -1 if chars is empty or nothing matches.
export function bytes_index_any(s: [integer], chars: string) -> integer {
    if string_length(chars) == 0 {
        return -1
    }
    let set = bytes_cutset_runes(bytes_from_string(chars))
    let mut i = 0
    while i < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, i, width)
        if bytes_runes_contains(set, r) {
            return i
        }
        if width[0] <= 0 {
            return -1
        }
        i = i + width[0]
    }
    return -1
}

/// IndexFunc returns the index into s of the first code point satisfying f,
/// or -1.
export function bytes_index_func(s: [integer], f: (integer) -> boolean) -> integer {
    let mut i = 0
    while i < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, i, width)
        if f(r) {
            return i
        }
        if width[0] <= 0 {
            return -1
        }
        i = i + width[0]
    }
    return -1
}

/// LastIndex returns the index of the last instance of sep in s, or -1.
export function bytes_last_index(s: [integer], sep: [integer]) -> integer {
    let n = sep.length()
    if n == 0 {
        return s.length()
    }
    if n > s.length() {
        return -1
    }
    let mut i = s.length() - n
    while i >= 0 {
        if bytes_match_at(s, i, sep, n) {
            return i
        }
        i = i - 1
    }
    return -1
}

/// LastIndexByte returns the index of the last instance of c in s, or -1.
export function bytes_last_index_byte(s: [integer], c: integer) -> integer {
    let want = c & 0xFF
    let mut i = s.length() - 1
    while i >= 0 {
        if bytes_at(s, i) == want {
            return i
        }
        i = i - 1
    }
    return -1
}

/// LastIndexAny returns the index of the last occurrence in s of any of the
/// UTF-8 code points in chars, or -1.
export function bytes_last_index_any(s: [integer], chars: string) -> integer {
    if string_length(chars) == 0 {
        return -1
    }
    let set = bytes_cutset_runes(bytes_from_string(chars))
    let mut i = s.length()
    while i > 0 {
        let width: [integer] = [0]
        let r = bytes_decode_last_rune(s, i, width)
        if width[0] <= 0 {
            return -1
        }
        i = i - width[0]
        if bytes_runes_contains(set, r) {
            return i
        }
    }
    return -1
}

/// LastIndexFunc returns the index of the last code point satisfying f, or -1.
export function bytes_last_index_func(s: [integer], f: (integer) -> boolean) -> integer {
    let mut i = s.length()
    while i > 0 {
        let width: [integer] = [0]
        let r = bytes_decode_last_rune(s, i, width)
        if width[0] <= 0 {
            return -1
        }
        i = i - width[0]
        if f(r) {
            return i
        }
    }
    return -1
}

/// LastIndexRune returns the index of the last instance of r in s, or -1.
export function bytes_last_index_rune(s: [integer], r: integer) -> integer {
    if r >= 0 && r < 0x80 {
        return bytes_last_index_byte(s, r)
    }
    if r != utf8.RuneError && !utf8.valid_rune(r) {
        return -1
    }
    let mut i = s.length()
    while i > 0 {
        let width: [integer] = [0]
        let got = bytes_decode_last_rune(s, i, width)
        if width[0] <= 0 {
            return -1
        }
        i = i - width[0]
        if got == r {
            return i
        }
    }
    return -1
}

// ---- prefixes and suffixes ------------------------------------------------

/// HasPrefix reports whether s begins with prefix.
export function bytes_has_prefix(s: [integer], prefix: [integer]) -> boolean {
    let n = prefix.length()
    if n > s.length() {
        return false
    }
    return bytes_match_at(s, 0, prefix, n)
}

/// HasSuffix reports whether s ends with suffix.
export function bytes_has_suffix(s: [integer], suffix: [integer]) -> boolean {
    let n = suffix.length()
    if n > s.length() {
        return false
    }
    return bytes_match_at(s, s.length() - n, suffix, n)
}

// ---- splitting and joining -----------------------------------------------

/// bytes_explode splits s after each UTF-8 sequence, returning at most n
/// pieces (n <= 0 or n > len(s) means no limit), matching Go's explode.
function bytes_explode(s: [integer], n: integer) -> [[integer]] {
    let out: [[integer]] = []
    if n <= 0 || n > s.length() {
        n = s.length()
    }
    let mut i = 0
    while i < s.length() {
        if out.length() + 1 >= n {
            out.push(bytes_copy_range(s, i, s.length()))
            break
        }
        let width: [integer] = [0]
        bytes_decode_rune(s, i, width)
        let w = width[0]
        if w <= 0 {
            out.push(bytes_copy_range(s, i, s.length()))
            break
        }
        out.push(bytes_copy_range(s, i, i + w))
        i = i + w
    }
    return out
}

/// bytes_gen_split is Go's genSplit: split around sep, keeping sepSave bytes
/// of the separator in each piece, at most n pieces.
function bytes_gen_split(s: [integer], sep: [integer], sep_save: integer, n: integer) -> [[integer]] {
    let out: [[integer]] = []
    if n == 0 {
        return out
    }
    if sep.length() == 0 {
        return bytes_explode(s, n)
    }
    let mut rest = bytes_copy_range(s, 0, s.length())
    loop {
        if n > 0 && out.length() == n - 1 {
            out.push(rest)
            return out
        }
        let m = bytes_index(rest, sep)
        if m < 0 {
            out.push(rest)
            return out
        }
        out.push(bytes_copy_range(rest, 0, m + sep_save))
        rest = bytes_copy_range(rest, m + sep.length(), rest.length())
    }
}

/// Split slices s into all subslices separated by sep.
export function bytes_split(s: [integer], sep: [integer]) -> [[integer]] {
    return bytes_gen_split(s, sep, 0, -1)
}

/// SplitN slices s into subslices separated by sep, returning at most n.
export function bytes_split_n(s: [integer], sep: [integer], n: integer) -> [[integer]] {
    return bytes_gen_split(s, sep, 0, n)
}

/// SplitAfter slices s into all subslices after each instance of sep.
export function bytes_split_after(s: [integer], sep: [integer]) -> [[integer]] {
    return bytes_gen_split(s, sep, sep.length(), -1)
}

/// SplitAfterN slices s into subslices after each instance of sep, at most n.
export function bytes_split_after_n(s: [integer], sep: [integer], n: integer) -> [[integer]] {
    return bytes_gen_split(s, sep, sep.length(), n)
}

/// Fields splits s around each instance of one or more consecutive white space
/// code points, as defined by unicode.IsSpace.
export function bytes_fields(s: [integer]) -> [[integer]] {
    let out: [[integer]] = []
    let mut i = 0
    while i < s.length() {
        let w1: [integer] = [0]
        let r1 = bytes_decode_rune(s, i, w1)
        if unicode.is_space(r1) {
            if w1[0] <= 0 {
                break
            }
            i = i + w1[0]
        } else {
            let start = i
            while i < s.length() {
                let w2: [integer] = [0]
                let r2 = bytes_decode_rune(s, i, w2)
                if unicode.is_space(r2) || w2[0] <= 0 {
                    break
                }
                i = i + w2[0]
            }
            out.push(bytes_copy_range(s, start, i))
        }
    }
    return out
}

/// FieldsFunc splits s at each run of code points satisfying f, discarding
/// empty runs.
export function bytes_fields_func(s: [integer], f: (integer) -> boolean) -> [[integer]] {
    let out: [[integer]] = []
    let mut i = 0
    while i < s.length() {
        let w1: [integer] = [0]
        let r1 = bytes_decode_rune(s, i, w1)
        if f(r1) {
            if w1[0] <= 0 {
                break
            }
            i = i + w1[0]
        } else {
            let start = i
            while i < s.length() {
                let w2: [integer] = [0]
                let r2 = bytes_decode_rune(s, i, w2)
                if f(r2) || w2[0] <= 0 {
                    break
                }
                i = i + w2[0]
            }
            out.push(bytes_copy_range(s, start, i))
        }
    }
    return out
}

/// Join concatenates the elements of s, separating them with sep.
export function bytes_join(s: [[integer]], sep: [integer]) -> [integer] {
    let out: [integer] = []
    let n = s.length()
    let mut i = 0
    while i < n {
        if i > 0 {
            bytes_append_range(out, sep, 0, sep.length())
        }
        let part = s[i]
        bytes_append_range(out, part, 0, part.length())
        i = i + 1
    }
    return out
}

// ---- repetition and case --------------------------------------------------

/// Repeat returns a new byte slice consisting of count copies of b.
export function bytes_repeat(b: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    if count <= 0 || b.length() == 0 {
        return out
    }
    let mut k = 0
    while k < count {
        bytes_append_range(out, b, 0, b.length())
        k = k + 1
    }
    return out
}

/// Map returns a copy of s with each code point replaced by f(code point).
/// A negative result drops the code point.
export function bytes_map(mapping: (integer) -> integer, s: [integer]) -> [integer] {
    let out: [integer] = []
    let mut i = 0
    while i < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, i, width)
        let w = width[0]
        if w <= 0 {
            break
        }
        let mapped = mapping(r)
        if mapped >= 0 {
            bytes_append_rune(out, mapped)
        }
        i = i + w
    }
    return out
}

/// ToUpper returns a copy of s with all code points mapped to upper case.
export function bytes_to_upper(s: [integer]) -> [integer] {
    return bytes_map(unicode.to_upper, s)
}

/// ToLower returns a copy of s with all code points mapped to lower case.
export function bytes_to_lower(s: [integer]) -> [integer] {
    return bytes_map(unicode.to_lower, s)
}

/// ToTitle returns a copy of s with all code points mapped to title case.
export function bytes_to_title(s: [integer]) -> [integer] {
    return bytes_map(unicode.to_title, s)
}

/// bytes_is_separator reports whether r could mark a word boundary, matching
/// Go's unexported isSeparator.
function bytes_is_separator(r: integer) -> boolean {
    if r <= 0x7F {
        if r >= 0x30 && r <= 0x39 {
            return false
        }
        if r >= 0x61 && r <= 0x7A {
            return false
        }
        if r >= 0x41 && r <= 0x5A {
            return false
        }
        if r == 0x5F {
            return false
        }
        return true
    }
    if unicode.is_letter(r) || unicode.is_digit(r) {
        return false
    }
    return unicode.is_space(r)
}

/// Title returns a copy of s with the first code point of each word mapped to
/// title case, matching Go's deprecated Title.
export function bytes_title(s: [integer]) -> [integer] {
    let out: [integer] = []
    let mut prev = 0x20
    let mut i = 0
    while i < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, i, width)
        let w = width[0]
        if w <= 0 {
            break
        }
        let mut mapped = r
        if bytes_is_separator(prev) {
            mapped = unicode.to_title(r)
        }
        bytes_append_rune(out, mapped)
        prev = r
        i = i + w
    }
    return out
}

/// ToValidUTF8 returns a copy of s with each run of invalid UTF-8 bytes
/// replaced by replacement.
export function bytes_to_valid_utf8(s: [integer], replacement: [integer]) -> [integer] {
    let out: [integer] = []
    let mut invalid = false
    let mut i = 0
    while i < s.length() {
        let ch = bytes_at(s, i)
        if ch < 0x80 {
            i = i + 1
            invalid = false
            out.push(ch)
        } else {
            let width: [integer] = [0]
            bytes_decode_rune(s, i, width)
            let w = width[0]
            if w <= 1 {
                i = i + 1
                if !invalid {
                    invalid = true
                    bytes_append_range(out, replacement, 0, replacement.length())
                }
            } else {
                invalid = false
                bytes_append_range(out, s, i, i + w)
                i = i + w
            }
        }
    }
    return out
}

// ---- trimming -------------------------------------------------------------

function bytes_trim_left_runes(s: [integer], set: [integer]) -> integer {
    let mut lo = 0
    while lo < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, lo, width)
        if width[0] <= 0 || !bytes_runes_contains(set, r) {
            break
        }
        lo = lo + width[0]
    }
    return lo
}

function bytes_trim_right_runes(s: [integer], set: [integer]) -> integer {
    let mut hi = s.length()
    while hi > 0 {
        let width: [integer] = [0]
        let r = bytes_decode_last_rune(s, hi, width)
        if width[0] <= 0 || !bytes_runes_contains(set, r) {
            break
        }
        hi = hi - width[0]
    }
    return hi
}

/// TrimSpace returns a subslice of s with leading and trailing white space
/// (as defined by unicode.IsSpace) removed.
export function bytes_trim_space(s: [integer]) -> [integer] {
    let mut lo = 0
    while lo < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, lo, width)
        if width[0] <= 0 || !unicode.is_space(r) {
            break
        }
        lo = lo + width[0]
    }
    let mut hi = s.length()
    while hi > lo {
        let width: [integer] = [0]
        let r = bytes_decode_last_rune(s, hi, width)
        if width[0] <= 0 || !unicode.is_space(r) {
            break
        }
        hi = hi - width[0]
    }
    return bytes_copy_range(s, lo, hi)
}

/// Trim returns a subslice of s with leading and trailing code points in
/// cutset removed.
export function bytes_trim(s: [integer], cutset: string) -> [integer] {
    let set = bytes_cutset_runes(bytes_from_string(cutset))
    let lo = bytes_trim_left_runes(s, set)
    let hi = bytes_trim_right_runes(s, set)
    if hi < lo {
        return bytes_copy_range(s, 0, 0)
    }
    return bytes_copy_range(s, lo, hi)
}

/// TrimLeft returns a subslice of s with leading code points in cutset
/// removed.
export function bytes_trim_left(s: [integer], cutset: string) -> [integer] {
    let set = bytes_cutset_runes(bytes_from_string(cutset))
    return bytes_copy_range(s, bytes_trim_left_runes(s, set), s.length())
}

/// TrimRight returns a subslice of s with trailing code points in cutset
/// removed.
export function bytes_trim_right(s: [integer], cutset: string) -> [integer] {
    let set = bytes_cutset_runes(bytes_from_string(cutset))
    return bytes_copy_range(s, 0, bytes_trim_right_runes(s, set))
}

/// TrimFunc returns a subslice of s with leading and trailing code points
/// satisfying f removed.
export function bytes_trim_func(s: [integer], f: (integer) -> boolean) -> [integer] {
    let mut lo = 0
    while lo < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, lo, width)
        if width[0] <= 0 || !f(r) {
            break
        }
        lo = lo + width[0]
    }
    let mut hi = s.length()
    while hi > lo {
        let width: [integer] = [0]
        let r = bytes_decode_last_rune(s, hi, width)
        if width[0] <= 0 || !f(r) {
            break
        }
        hi = hi - width[0]
    }
    return bytes_copy_range(s, lo, hi)
}

/// TrimLeftFunc returns a subslice of s with leading code points satisfying f
/// removed.
export function bytes_trim_left_func(s: [integer], f: (integer) -> boolean) -> [integer] {
    let mut lo = 0
    while lo < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, lo, width)
        if width[0] <= 0 || !f(r) {
            break
        }
        lo = lo + width[0]
    }
    return bytes_copy_range(s, lo, s.length())
}

/// TrimRightFunc returns a subslice of s with trailing code points satisfying
/// f removed.
export function bytes_trim_right_func(s: [integer], f: (integer) -> boolean) -> [integer] {
    let mut hi = s.length()
    while hi > 0 {
        let width: [integer] = [0]
        let r = bytes_decode_last_rune(s, hi, width)
        if width[0] <= 0 || !f(r) {
            break
        }
        hi = hi - width[0]
    }
    return bytes_copy_range(s, 0, hi)
}

/// TrimPrefix returns s without the leading prefix, or s unchanged.
export function bytes_trim_prefix(s: [integer], prefix: [integer]) -> [integer] {
    if bytes_has_prefix(s, prefix) {
        return bytes_copy_range(s, prefix.length(), s.length())
    }
    return bytes_copy_range(s, 0, s.length())
}

/// TrimSuffix returns s without the trailing suffix, or s unchanged.
export function bytes_trim_suffix(s: [integer], suffix: [integer]) -> [integer] {
    if bytes_has_suffix(s, suffix) {
        return bytes_copy_range(s, 0, s.length() - suffix.length())
    }
    return bytes_copy_range(s, 0, s.length())
}

// ---- replacing ------------------------------------------------------------

/// Replace returns a copy of s with the first n non-overlapping instances of
/// old replaced by repl.  n < 0 means no limit.  An empty old matches at the
/// start and after each UTF-8 sequence, yielding up to k+1 replacements for a
/// k-rune slice.
export function bytes_replace(s: [integer], old: [integer], repl: [integer], n: integer) -> [integer] {
    if n == 0 {
        return bytes_copy_range(s, 0, s.length())
    }
    let out: [integer] = []
    let mut done = 0
    if old.length() == 0 {
        let mut i = 0
        loop {
            if n < 0 || done < n {
                bytes_append_range(out, repl, 0, repl.length())
                done = done + 1
            }
            if i >= s.length() {
                break
            }
            let width: [integer] = [0]
            bytes_decode_rune(s, i, width)
            let w = width[0]
            if w <= 0 {
                break
            }
            bytes_append_range(out, s, i, i + w)
            i = i + w
        }
        return out
    }
    let m = old.length()
    let mut i = 0
    while i < s.length() {
        if (n < 0 || done < n) && i + m <= s.length() && bytes_match_at(s, i, old, m) {
            bytes_append_range(out, repl, 0, repl.length())
            i = i + m
            done = done + 1
        } else {
            out.push(bytes_at(s, i))
            i = i + 1
        }
    }
    return out
}

/// ReplaceAll returns a copy of the slice s with all non-overlapping instances
/// of old replaced by repl.
export function bytes_replace_all(s: [integer], old: [integer], repl: [integer]) -> [integer] {
    return bytes_replace(s, old, repl, -1)
}

// ---- folding --------------------------------------------------------------

/// EqualFold reports whether s and t are equal under Unicode simple case
/// folding.
export function bytes_equal_fold(s: [integer], t: [integer]) -> boolean {
    let mut i = 0
    let mut j = 0
    while i < s.length() && j < t.length() {
        let wi: [integer] = [0]
        let wj: [integer] = [0]
        let mut sr = bytes_decode_rune(s, i, wi)
        let mut tr = bytes_decode_rune(t, j, wj)
        let mi = wi[0]
        let mj = wj[0]
        if mi <= 0 || mj <= 0 {
            return mi <= 0 && mj <= 0
        }
        if tr == sr {
            i = i + mi
            j = j + mj
            continue
        }
        if tr < sr {
            let swap = tr
            tr = sr
            sr = swap
        }
        if tr < 0x80 {
            if sr >= 0x41 && sr <= 0x5A && tr == sr + 32 {
                i = i + mi
                j = j + mj
                continue
            }
            return false
        }
        let mut r = unicode.simple_fold(sr)
        let mut guard = 0
        while r != sr && r < tr && guard < 8 {
            r = unicode.simple_fold(r)
            guard = guard + 1
        }
        if r != tr {
            return false
        }
        i = i + mi
        j = j + mj
    }
    return i >= s.length() && j >= t.length()
}

// ---- cutting --------------------------------------------------------------

/// CutResult is Go's (before, after []byte, found bool) triple for Cut and
/// CutLast.  CutPrefix returns Go's (after, found) pair with `before` empty
/// and `after` holding the first result; CutSuffix returns Go's
/// (before, found) pair with `before` holding the first result.
export class bytes_CutResult {
    public let mutable before: [integer]
    public let mutable after: [integer]
    public let mutable found: boolean
    public new(before: [integer], after: [integer], found: boolean) {
        this.before = before
        this.after = after
        this.found = found
    }
}

/// Cut slices s around the first instance of sep.
export function bytes_cut(s: [integer], sep: [integer]) -> bytes_CutResult {
    let none: [integer] = []
    let at = bytes_index(s, sep)
    if at < 0 {
        return bytes_CutResult(bytes_copy_range(s, 0, s.length()), none, false)
    }
    return bytes_CutResult(
        bytes_copy_range(s, 0, at),
        bytes_copy_range(s, at + sep.length(), s.length()),
        true)
}

/// CutPrefix returns s without the leading prefix.  Go's two results
/// (after, found) both live in `after` here: on a miss it carries s.
export function bytes_cut_prefix(s: [integer], prefix: [integer]) -> bytes_CutResult {
    let none: [integer] = []
    if bytes_has_prefix(s, prefix) {
        return bytes_CutResult(none, bytes_copy_range(s, prefix.length(), s.length()), true)
    }
    return bytes_CutResult(none, bytes_copy_range(s, 0, s.length()), false)
}

/// CutSuffix returns s without the trailing suffix.  Go's two results
/// (before, found) both live in `before` here: on a miss it carries s.
export function bytes_cut_suffix(s: [integer], suffix: [integer]) -> bytes_CutResult {
    let none: [integer] = []
    if bytes_has_suffix(s, suffix) {
        return bytes_CutResult(bytes_copy_range(s, 0, s.length() - suffix.length()), none, true)
    }
    return bytes_CutResult(bytes_copy_range(s, 0, s.length()), none, false)
}

/// CutLast slices s around the last instance of sep.
export function bytes_cut_last(s: [integer], sep: [integer]) -> bytes_CutResult {
    let none: [integer] = []
    let at = bytes_last_index(s, sep)
    if at < 0 {
        return bytes_CutResult(bytes_copy_range(s, 0, s.length()), none, false)
    }
    return bytes_CutResult(
        bytes_copy_range(s, 0, at),
        bytes_copy_range(s, at + sep.length(), s.length()),
        true)
}

// ---- other ----------------------------------------------------------------

/// Clone returns a copy of b, or an empty slice for nil.
export function bytes_clone(b: [integer]) -> [integer] {
    return bytes_copy_range(b, 0, b.length())
}

/// Runes interprets s as UTF-8 and returns its code points.  Invalid encodings
/// become RuneError.
export function bytes_runes(s: [integer]) -> [integer] {
    let out: [integer] = []
    let mut i = 0
    while i < s.length() {
        let width: [integer] = [0]
        let r = bytes_decode_rune(s, i, width)
        let w = width[0]
        if w <= 0 {
            break
        }
        out.push(r)
        i = i + w
    }
    return out
}

// ---- result classes -------------------------------------------------------

/// RuneResult is Go's (rune, size, err) triple from ReadRune.
export class bytes_RuneResult {
    public let mutable rune_value: integer
    public let mutable size: integer
    public let mutable err: errors_Error
    public new(rune_value: integer, size: integer, err: errors_Error) {
        this.rune_value = rune_value
        this.size = size
        this.err = err
    }
}

/// StringResult is Go's (string, error) pair from ReadString.
export class bytes_StringResult {
    public let mutable value: string
    public let mutable err: errors_Error
    public new(value: string, err: errors_Error) {
        this.value = value
        this.err = err
    }
}

// ---- Buffer ---------------------------------------------------------------

/// Buffer is a variable-sized buffer of bytes with read and write methods.
/// The zero value of Buffer is an empty buffer ready to use.
export class bytes_Buffer {
    /// The contents are the bytes buf[off:].
    public let mutable buf: [integer]
    /// Read position; writes append at buf.length().
    public let mutable off: integer
    /// Allocated capacity, always >= buf.length().
    public let mutable capacity: integer
    /// The last read operation: 0 for none, -1 for a non-rune read, 1..4 for
    /// the size of the last rune read.  Used by the Unread* methods.
    public let mutable last_read: integer

    public new() {
        let empty: [integer] = []
        this.buf = empty
        this.off = 0
        this.capacity = 0
        this.last_read = 0
    }

    /// bytes_ returns a slice of length len() holding the unread portion.
    public function bytes_() -> [integer] {
        return bytes_copy_range(this.buf, this.off, this.buf.length())
    }

    /// string returns the contents of the unread portion as a string.
    public function string() -> string {
        return strings.from_bytes(this.buf, this.off, this.buf.length() - this.off)
    }

    /// len returns the number of unread bytes.
    public function len() -> integer {
        return this.buf.length() - this.off
    }

    /// cap returns the capacity of the buffer.
    public function cap() -> integer {
        return this.capacity
    }

    /// available returns how many bytes are unused in the buffer.
    public function available() -> integer {
        return this.capacity - this.buf.length()
    }

    /// empty reports whether the unread portion is empty.
    function empty() -> boolean {
        return this.buf.length() <= this.off
    }

    /// reset discards the contents but retains the storage.
    public function reset() {
        this.buf = bytes_copy_range(this.buf, 0, 0)
        this.off = 0
        this.last_read = 0
    }

    /// truncate discards all but the first n unread bytes.
    public function truncate(n: integer) {
        if n <= 0 {
            this.reset()
            return
        }
        if n > this.len() {
            n = this.len()
        }
        this.last_read = 0
        this.buf = bytes_copy_range(this.buf, 0, this.off + n)
    }

    /// grow_capacity guarantees room for n more bytes and returns the index at
    /// which to write.
    function grow_capacity(n: integer) -> integer {
        let mut m = this.len()
        if m == 0 && this.off != 0 {
            this.reset()
            m = 0
        }
        let need = this.buf.length() + n
        if need <= this.capacity {
            return this.buf.length()
        }
        if this.off > 0 {
            this.buf = bytes_copy_range(this.buf, this.off, this.buf.length())
            this.off = 0
            if this.buf.length() + n <= this.capacity {
                return this.buf.length()
            }
        }
        let mut next = this.capacity * 2
        if next < need {
            next = need
        }
        if next < bytes_small_buffer_size {
            next = bytes_small_buffer_size
        }
        this.capacity = next
        return this.buf.length()
    }

    /// grow grows the capacity to guarantee space for another n bytes.
    public function grow(n: integer) {
        if n < 0 {
            n = 0
        }
        this.grow_capacity(n)
    }

    /// write appends p[off:off+n] to the buffer.
    public function write(p: [integer], off: integer, n: integer) -> io_Result {
        this.last_read = 0
        let count = this.write_at(p, off, n)
        return io_Result(count, null)
    }

    /// write_at is the internal append used by write and write_string.
    function write_at(p: [integer], off: integer, n: integer) -> integer {
        let start = this.grow_capacity(n)
        let mut k = 0
        while k < n {
            this.buf.push(bytes_at(p, off + k))
            k = k + 1
        }
        return this.buf.length() - start
    }

    /// write_string appends s to the buffer.
    public function write_string(s: string) -> io_Result {
        this.last_read = 0
        let n = string_length(s)
        this.grow_capacity(n)
        let mut i = 0
        while i < n {
            this.buf.push(bytes_string_byte(s, i))
            i = i + 1
        }
        return io_Result(n, null)
    }

    /// write_byte appends the single byte c.
    public function write_byte(c: integer) -> errors_Error {
        this.last_read = 0
        this.grow_capacity(1)
        this.buf.push(c & 0xFF)
        return null
    }

    /// write_rune appends the UTF-8 encoding of r.
    public function write_rune(r: integer) -> io_Result {
        this.last_read = 0
        let tmp: [integer] = [0, 0, 0, 0]
        let w = utf8.encode_rune(tmp, 0, r)
        this.grow_capacity(w)
        let mut i = 0
        while i < w {
            this.buf.push(tmp[i] & 0xFF)
            i = i + 1
        }
        return io_Result(w, null)
    }

    /// read reads into p[off:off+n] and reports how many bytes were filled.
    public function read(p: [integer], off: integer, n: integer) -> io_Result {
        this.last_read = 0
        if this.empty() {
            this.reset()
            if n == 0 {
                return io_Result(0, null)
            }
            return io_Result(0, io_EOF)
        }
        let avail = this.len()
        let mut count = n
        if count > avail {
            count = avail
        }
        let mut i = 0
        while i < count {
            p[off + i] = this.buf[this.off + i]
            i = i + 1
        }
        this.off = this.off + count
        if count > 0 {
            this.last_read = -1
        }
        return io_Result(count, null)
    }

    /// next returns the next n bytes, advancing the buffer.
    public function next(n: integer) -> [integer] {
        this.last_read = 0
        let m = this.len()
        if n > m {
            n = m
        }
        if n < 0 {
            n = 0
        }
        let out = bytes_copy_range(this.buf, this.off, this.off + n)
        this.off = this.off + n
        if n > 0 {
            this.last_read = -1
        }
        return out
    }

    /// peek returns the next n bytes without advancing.  When fewer than n
    /// bytes remain it returns all of them along with io.EOF.
    public function peek(n: integer) -> io_BytesResult {
        if this.len() < n {
            return io_BytesResult(bytes_copy_range(this.buf, this.off, this.buf.length()), io_EOF)
        }
        return io_BytesResult(bytes_copy_range(this.buf, this.off, this.off + n), null)
    }

    /// read_byte reads and returns the next byte.
    public function read_byte() -> io_ByteResult {
        if this.empty() {
            this.reset()
            return io_ByteResult(0, io_EOF)
        }
        let ch = bytes_at(this.buf, this.off)
        this.off = this.off + 1
        this.last_read = -1
        return io_ByteResult(ch, null)
    }

    /// read_rune reads and returns the next UTF-8 code point.
    public function read_rune() -> bytes_RuneResult {
        if this.empty() {
            this.reset()
            return bytes_RuneResult(0, 0, io_EOF)
        }
        let width: [integer] = [0]
        let r = bytes_decode_rune(this.buf, this.off, width)
        let w = width[0]
        if w <= 0 {
            return bytes_RuneResult(0, 0, io_EOF)
        }
        this.off = this.off + w
        this.last_read = w
        return bytes_RuneResult(r, w, null)
    }

    /// unread_rune undoes the last read_rune.
    public function unread_rune() -> errors_Error {
        if this.last_read <= 0 {
            return errors.new_error("bytes.Buffer: UnreadRune: previous operation was not a successful ReadRune")
        }
        if this.off >= this.last_read {
            this.off = this.off - this.last_read
        }
        this.last_read = 0
        return null
    }

    /// unread_byte undoes the last successful read of at least one byte.
    public function unread_byte() -> errors_Error {
        if this.last_read == 0 {
            return errors.new_error("bytes.Buffer: UnreadByte: previous operation was not a successful read")
        }
        this.last_read = 0
        if this.off > 0 {
            this.off = this.off - 1
        }
        return null
    }

    /// read_slice returns the bytes up to and including delim.
    function read_slice(delim: integer) -> io_BytesResult {
        let i = bytes_index_byte(bytes_copy_range(this.buf, this.off, this.buf.length()), delim)
        let mut end = this.buf.length()
        let mut err: errors_Error = null
        if i < 0 {
            err = io_EOF
        } else {
            end = this.off + i + 1
        }
        let line = bytes_copy_range(this.buf, this.off, end)
        this.off = end
        this.last_read = -1
        return io_BytesResult(line, err)
    }

    /// read_bytes reads until the first occurrence of delim, inclusive.
    public function read_bytes(delim: integer) -> io_BytesResult {
        let res = this.read_slice(delim)
        return io_BytesResult(bytes_clone(res.value), res.err)
    }

    /// read_string reads until the first occurrence of delim, inclusive.
    public function read_string(delim: integer) -> bytes_StringResult {
        let res = this.read_slice(delim)
        return bytes_StringResult(bytes_to_string(res.value), res.err)
    }

    /// read_from reads from r until EOF and appends to the buffer.
    public function read_from(r: io_Reader) -> io_CopyResult {
        this.last_read = 0
        let mut total = 0
        loop {
            let chunk: [integer] = bytes_zeros(bytes_MinRead)
            let m = r.read(chunk, 0, chunk.length())
            let got = m.n
            if got < 0 {
                return io_CopyResult(total, errors.new_error("bytes.Buffer: reader returned negative count from Read"))
            }
            let mut i = 0
            while i < got {
                this.buf.push(chunk[i] & 0xFF)
                i = i + 1
            }
            total = total + got
            if m.err == io_EOF {
                return io_CopyResult(total, null)
            }
            if m.err != null {
                return io_CopyResult(total, m.err)
            }
            if got == 0 {
                return io_CopyResult(total, null)
            }
        }
        return io_CopyResult(total, null)
    }

    /// write_to writes the unread portion to w and resets the buffer.
    public function write_to(w: io_Writer) -> io_CopyResult {
        this.last_read = 0
        let nbytes = this.len()
        if nbytes > 0 {
            let m = w.write(this.buf, this.off, nbytes)
            let written = m.n
            if written > nbytes {
                written = nbytes
            }
            this.off = this.off + written
            if m.err != null {
                return io_CopyResult(written, m.err)
            }
            if written != nbytes {
                return io_CopyResult(written, io_ErrShortWrite)
            }
            this.reset()
            return io_CopyResult(written, null)
        }
        this.reset()
        return io_CopyResult(0, null)
    }
}

// ---- Buffer constructors and adapters -------------------------------------

/// new_buffer creates a Buffer using buf as its initial contents.
export function bytes_new_buffer(buf: [integer]) -> bytes_Buffer {
    let b = bytes_Buffer()
    b.buf = bytes_clone(buf)
    b.capacity = b.buf.length()
    return b
}

/// new_buffer_string creates a Buffer using s as its initial contents.
export function bytes_new_buffer_string(s: string) -> bytes_Buffer {
    return bytes_new_buffer(bytes_from_string(s))
}

function bytes_buffer_read(ctx: *(), p: [integer], off: integer, n: integer) -> io_Result {
    let b = ctx as bytes_Buffer
    return b.read(p, off, n)
}

function bytes_buffer_write(ctx: *(), p: [integer], off: integer, n: integer) -> io_Result {
    let b = ctx as bytes_Buffer
    return b.write(p, off, n)
}

function bytes_buffer_read_from(ctx: *(), r: io_Reader) -> io_CopyResult {
    let b = ctx as bytes_Buffer
    return b.read_from(r)
}

function bytes_buffer_write_to(ctx: *(), w: io_Writer) -> io_CopyResult {
    let b = ctx as bytes_Buffer
    return b.write_to(w)
}

function bytes_buffer_write_string(ctx: *(), s: string) -> io_Result {
    let b = ctx as bytes_Buffer
    return b.write_string(s)
}

/// buffer_as_reader presents a Buffer as an io.Reader that advertises
/// WriterTo.
export function bytes_buffer_as_reader(b: bytes_Buffer) -> io_Reader {
    let r = io_Reader(b as *(), bytes_buffer_read)
    r.has_write_to = true
    r.write_to_fn = bytes_buffer_write_to
    return r
}

/// buffer_as_writer presents a Buffer as an io.Writer that advertises
/// StringWriter and ReaderFrom.
export function bytes_buffer_as_writer(b: bytes_Buffer) -> io_Writer {
    let w = io_Writer(b as *(), bytes_buffer_write)
    w.has_string_writer = true
    w.string_write_fn = bytes_buffer_write_string
    w.has_read_from = true
    w.read_from_fn = bytes_buffer_read_from
    return w
}

// ---- Reader ---------------------------------------------------------------

/// Reader implements io.Reader, io.ReaderAt, io.WriterTo, io.Seeker,
/// io.ByteScanner and io.RuneScanner by reading from a byte slice.
export class bytes_Reader {
    /// The data being read.
    public let mutable s: [integer]
    /// Current reading index.
    public let mutable i: integer
    /// Index of the previous rune, or -1.
    public let mutable prev_rune: integer

    public new() {
        let empty: [integer] = []
        this.s = empty
        this.i = 0
        this.prev_rune = -1
    }

    /// len returns the number of unread bytes.
    public function len() -> integer {
        if this.i >= this.s.length() {
            return 0
        }
        return this.s.length() - this.i
    }

    /// size returns the original length of the underlying slice.
    public function size() -> integer {
        return this.s.length()
    }

    /// read reads into p[off:off+n].
    public function read(p: [integer], off: integer, n: integer) -> io_Result {
        if this.i >= this.s.length() {
            return io_Result(0, io_EOF)
        }
        this.prev_rune = -1
        let avail = this.s.length() - this.i
        let mut count = n
        if count > avail {
            count = avail
        }
        let mut k = 0
        while k < count {
            p[off + k] = this.s[this.i + k]
            k = k + 1
        }
        this.i = this.i + count
        return io_Result(count, null)
    }

    /// read_at reads len(b) bytes starting at off, without moving the cursor.
    public function read_at(p: [integer], off: integer, n: integer, at: integer) -> io_Result {
        if at < 0 {
            return io_Result(0, errors.new_error("bytes.Reader.ReadAt: negative offset"))
        }
        if at >= this.s.length() {
            return io_Result(0, io_EOF)
        }
        let avail = this.s.length() - at
        let mut count = n
        if count > avail {
            count = avail
        }
        let mut k = 0
        while k < count {
            p[off + k] = this.s[at + k]
            k = k + 1
        }
        if count < n {
            return io_Result(count, io_EOF)
        }
        return io_Result(count, null)
    }

    /// read_byte reads and returns the next byte.
    public function read_byte() -> io_ByteResult {
        this.prev_rune = -1
        if this.i >= this.s.length() {
            return io_ByteResult(0, io_EOF)
        }
        let ch = bytes_at(this.s, this.i)
        this.i = this.i + 1
        return io_ByteResult(ch, null)
    }

    /// unread_byte steps back one byte.
    public function unread_byte() -> errors_Error {
        if this.i <= 0 {
            return errors.new_error("bytes.Reader.UnreadByte: at beginning of slice")
        }
        this.prev_rune = -1
        this.i = this.i - 1
        return null
    }

    /// read_rune reads and returns the next UTF-8 code point.
    public function read_rune() -> bytes_RuneResult {
        if this.i >= this.s.length() {
            this.prev_rune = -1
            return bytes_RuneResult(0, 0, io_EOF)
        }
        this.prev_rune = this.i
        let width: [integer] = [0]
        let r = bytes_decode_rune(this.s, this.i, width)
        let w = width[0]
        if w <= 0 {
            return bytes_RuneResult(0, 0, io_EOF)
        }
        this.i = this.i + w
        return bytes_RuneResult(r, w, null)
    }

    /// unread_rune undoes the last read_rune.
    public function unread_rune() -> errors_Error {
        if this.i <= 0 {
            return errors.new_error("bytes.Reader.UnreadRune: at beginning of slice")
        }
        if this.prev_rune < 0 {
            return errors.new_error("bytes.Reader.UnreadRune: previous operation was not ReadRune")
        }
        this.i = this.prev_rune
        this.prev_rune = -1
        return null
    }

    /// seek sets the reading index.
    public function seek(offset: integer, whence: integer) -> io_SeekResult {
        this.prev_rune = -1
        let mut abs = 0
        if whence == 0 {
            abs = offset
        } else if whence == 1 {
            abs = this.i + offset
        } else if whence == 2 {
            abs = this.s.length() + offset
        } else {
            return io_SeekResult(0, errors.new_error("bytes.Reader.Seek: invalid whence"))
        }
        if abs < 0 {
            return io_SeekResult(0, errors.new_error("bytes.Reader.Seek: negative position"))
        }
        this.i = abs
        return io_SeekResult(abs, null)
    }

    /// write_to writes the unread portion to w.
    public function write_to(w: io_Writer) -> io_CopyResult {
        this.prev_rune = -1
        if this.i >= this.s.length() {
            return io_CopyResult(0, null)
        }
        let avail = this.s.length() - this.i
        let m = w.write(this.s, this.i, avail)
        let mut written = m.n
        if written > avail {
            written = avail
        }
        this.i = this.i + written
        if m.err != null {
            return io_CopyResult(written, m.err)
        }
        if written != avail {
            return io_CopyResult(written, io_ErrShortWrite)
        }
        return io_CopyResult(written, null)
    }

    /// reset switches the Reader to read from b.
    public function reset(b: [integer]) {
        this.s = bytes_clone(b)
        this.i = 0
        this.prev_rune = -1
    }
}

function bytes_reader_read(ctx: *(), p: [integer], off: integer, n: integer) -> io_Result {
    let r = ctx as bytes_Reader
    return r.read(p, off, n)
}

function bytes_reader_write_to(ctx: *(), w: io_Writer) -> io_CopyResult {
    let r = ctx as bytes_Reader
    return r.write_to(w)
}

function bytes_reader_read_at(ctx: *(), p: [integer], off: integer, n: integer, at: integer) -> io_Result {
    let r = ctx as bytes_Reader
    return r.read_at(p, off, n, at)
}

function bytes_reader_read_byte(ctx: *()) -> io_ByteResult {
    let r = ctx as bytes_Reader
    return r.read_byte()
}

/// new_reader returns a new Reader reading from b.
export function bytes_new_reader(b: [integer]) -> bytes_Reader {
    let r = bytes_Reader()
    r.reset(b)
    return r
}

/// reader_as_reader presents a Reader as an io.Reader that advertises
/// WriterTo.
export function bytes_reader_as_reader(r: bytes_Reader) -> io_Reader {
    let w = io_Reader(r as *(), bytes_reader_read)
    w.has_write_to = true
    w.write_to_fn = bytes_reader_write_to
    return w
}

/// reader_as_reader_at presents a Reader as an io.ReaderAt.
export function bytes_reader_as_reader_at(r: bytes_Reader) -> io_ReaderAt {
    return io_ReaderAt(r as *(), bytes_reader_read_at)
}

/// reader_as_byte_reader presents a Reader as an io.ByteReader.
export function bytes_reader_as_byte_reader(r: bytes_Reader) -> io_ByteReader {
    return io_ByteReader(r as *(), bytes_reader_read_byte)
}
