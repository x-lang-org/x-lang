// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package bytes implements functions for the manipulation of byte slices.
// It is analogous to the facilities of the [strings] package.

// Translated from go1.27.5 src/bytes/bytes.go
module bytes

import internal.bytealg
import math.bits
import unicode
import unicode.utf8
import unsafe as _

//go:linkname equal bytes.Equal
// equal reports whether a and b
// are the same length and contain the same bytes.
// A nil argument is equivalent to an empty slice.
export function equal(a: [byte], b: [byte]) -> boolean {
    return a as string == b as string
}

//go:linkname compare bytes.Compare
// compare returns an integer comparing two byte slices lexicographically.
// The result will be 0 if a == b, -1 if a < b, and +1 if a > b.
// A nil argument is equivalent to an empty slice.
export function compare(a: [byte], b: [byte]) -> integer {
    return bytealg::compare(a, b)
}

// explode splits s into a slice of UTF-8 sequences, one per Unicode code point (still slices of bytes),
// up to a maximum of n byte slices. Invalid UTF-8 sequences are chopped into individual bytes.
function explode(mutable s: [byte], mutable n: integer) -> [[byte]] {
    if n <= 0 or n > s.length() {
        n = s.length()
    }
    let mutable a = ([[byte]])::with_length(n)
    let mutable size: integer = 0
    let mutable na = 0
    while s.length() > 0 {
        if na + 1 >= n {
            a[na] = s
            na += 1
            break
        }
        (_, size) = utf8::decode_rune(s)
        a[na] = s[0..<size].clip()
        s = s[size..]
        na += 1
    }
    return a[0..<na]
}

//go:linkname count bytes.Count
// count counts the number of non-overlapping instances of sep in s.
// If sep is an empty slice, Count returns 1 + the number of UTF-8-encoded code points in s.
export function count(mutable s: [byte], sep: [byte]) -> integer {
    if sep.length() == 0 {
        return utf8::rune_count(s) + 1
    }
    if sep.length() == 1 {
        return bytealg::count(s, sep[0])
    }
    let mutable n = 0
    loop {
        let i = index(s, sep)
        if i == -1 {
            return n
        }
        n += 1
        s = s[i + sep.length()..]
    }
}

//go:linkname contains bytes.Contains
// contains reports whether subslice is within b.
export function contains(b: [byte], subslice: [byte]) -> boolean {
    return index(b, subslice) != -1
}

//go:linkname contains_any bytes.ContainsAny
// contains_any reports whether any of the UTF-8-encoded code points in chars are within b.
export function contains_any(b: [byte], chars: string) -> boolean {
    return index_any(b, chars) >= 0
}

//go:linkname contains_rune bytes.ContainsRune
// contains_rune reports whether the character is contained in the UTF-8-encoded byte slice b.
export function contains_rune(b: [byte], r: character) -> boolean {
    return index_rune(b, r) >= 0
}

//go:linkname contains_func bytes.ContainsFunc
// contains_func reports whether any of the UTF-8-encoded code points r within b satisfy f(r).
// It stops as soon as a call to f returns true.
export function contains_func(b: [byte], f: (character) -> boolean) -> boolean {
    return index_func(b, f) >= 0
}

//go:linkname index_byte bytes.IndexByte
// index_byte returns the index of the first instance of c in b, or -1 if c is not present in b.
export function index_byte(b: [byte], c: byte) -> integer {
    return bytealg::index_byte(b, c)
}

//go:linkname last_index bytes.LastIndex
// last_index returns the index of the last instance of sep in s, or -1 if sep is not present in s.
export function last_index(s: [byte], sep: [byte]) -> integer {
    let n = sep.length()
    when {
        n == 0 => {
            return s.length()
        }
        n == 1 => {
            return bytealg::last_index_byte(s, sep[0])
        }
        n == s.length() => {
            if equal(s, sep) {
                return 0
            }
            return -1
        }
        n > s.length() => {
            return -1
        }
    }
    return bytealg::last_index_rabin_karp(s, sep)
}

//go:linkname last_index_byte bytes.LastIndexByte
// last_index_byte returns the index of the last instance of c in s, or -1 if c is not present in s.
export function last_index_byte(s: [byte], c: byte) -> integer {
    return bytealg::last_index_byte(s, c)
}

//go:linkname index_rune bytes.IndexRune
// index_rune interprets s as a sequence of UTF-8-encoded code points.
// It returns the byte index of the first occurrence in s of the given character.
// It returns -1 if character is not present in s.
// If r is `utf8::RUNE_ERROR`, it returns the first instance of any
// invalid UTF-8 byte sequence.
export function index_rune(s: [byte], r: character) -> integer {
    const HAVE_FAST_INDEX = bytealg::MAX_BRUTE_FORCE > 0
    when {
        0 <= r and r < utf8::RUNE_SELF => {
            return index_byte(s, r as byte)
        }
        r == utf8::RUNE_ERROR => {
            {
                let mutable i = 0
                while i < s.length() {
                    let (r1, n) = utf8::decode_rune(s[i..])
                    if r1 == utf8::RUNE_ERROR {
                        return i
                    }
                    i += n
                }
            }
            return -1
        }
        not utf8::valid_rune(r) => {
            return -1
        }
        _ => {
            let b: [byte; utf8::UTF_MAX] = ([byte; 4])::zero()
            let n = utf8::encode_rune(b[..], r)
            let last = n - 1
            let mutable i = last
            let mutable fails = 0
            while i < s.length() {
                if s[i] != b[last] {
                    let o = index_byte(s[i + 1..], b[last])
                    if o < 0 {
                        return -1
                    }
                    i += o + 1
                }
                {
                    let mutable j = 1
                    while j < n {
                        if s[i - j] != b[last - j] {
                            jump 'next
                        }
                        j += 1
                    }
                }
                return i - last
                label 'next:
                fails += 1
                i += 1
                if (HAVE_FAST_INDEX and fails > bytealg::cutover(i) and i < s.length()) or (not HAVE_FAST_INDEX and fails >= 4 + (i >> 4) and i < s.length()) {
                    jump 'fallback
                }
            }
            return -1
            label 'fallback:
            if HAVE_FAST_INDEX {
                {
                    let j = bytealg::index(s[i - last..], b[..<n])
                    if j >= 0 {
                        return i + j - last
                    }
                }
            } else {
                let c0 = b[last]
                let c1 = b[last - 1]
                label 'loop:
                while i < s.length() {
                    if s[i] == c0 and s[i - 1] == c1 {
                        {
                            let mutable k = 2
                            while k < n {
                                if s[i - k] != b[last - k] {
                                    i += 1
                                    continue 'loop
                                }
                                k += 1
                            }
                        }
                        return i - last
                    }
                    i += 1
                }
            }
            return -1
        }
    }
}

//go:linkname index_any bytes.IndexAny
// index_any interprets s as a sequence of UTF-8-encoded Unicode code points.
// It returns the byte index of the first occurrence in s of any of the Unicode
// code points in chars. It returns -1 if chars is empty or if there is no code
// point in common.
export function index_any(s: [byte], chars: string) -> integer {
    if chars == "" {
        return -1
    }
    if s.length() == 1 {
        let mutable r = s[0] as character
        if r >= utf8::RUNE_SELF {
            for _range_v in chars {
                r = _range_v
                if r == utf8::RUNE_ERROR {
                    return 0
                }
            }
            return -1
        }
        if bytealg::index_byte_string(chars, s[0]) >= 0 {
            return 0
        }
        return -1
    }
    if chars.length() == 1 {
        let mutable r = chars[0] as character
        if r >= utf8::RUNE_SELF {
            r = utf8::RUNE_ERROR
        }
        return index_rune(s, r)
    }
    if should_use_ascii_set(s.length()) {
        {
            let (mutable as, is_ascii) = make_ascii_set(chars)
            if is_ascii {
                for (i, c) in s {
                    if as.contains(c) {
                        return i
                    }
                }
                return -1
            }
        }
    }
    let mutable width: integer = 0
    {
        let mutable i = 0
        while i < s.length() {
            let mutable r = s[i] as character
            if r < utf8::RUNE_SELF {
                if bytealg::index_byte_string(chars, s[i]) >= 0 {
                    return i
                }
                width = 1
                i += width
                continue
            }
            (r, width) = utf8::decode_rune(s[i..])
            if r != utf8::RUNE_ERROR {
                if chars.length() == width {
                    if chars == r as string {
                        return i
                    }
                    i += width
                    continue
                }
                if bytealg::max_len >= width {
                    if bytealg::index_string(chars, r as string) >= 0 {
                        return i
                    }
                    i += width
                    continue
                }
            }
            for ch in chars {
                if r == ch {
                    return i
                }
            }
            i += width
        }
    }
    return -1
}

//go:linkname last_index_any bytes.LastIndexAny
// last_index_any interprets s as a sequence of UTF-8-encoded Unicode code
// points. It returns the byte index of the last occurrence in s of any of
// the Unicode code points in chars. It returns -1 if chars is empty or if
// there is no code point in common.
export function last_index_any(s: [byte], chars: string) -> integer {
    if chars == "" {
        return -1
    }
    if should_use_ascii_set(s.length()) {
        {
            let (mutable as, is_ascii) = make_ascii_set(chars)
            if is_ascii {
                {
                    let mutable i = s.length() - 1
                    while i >= 0 {
                        if as.contains(s[i]) {
                            return i
                        }
                        i -= 1
                    }
                }
                return -1
            }
        }
    }
    if s.length() == 1 {
        let mutable r = s[0] as character
        if r >= utf8::RUNE_SELF {
            for _range_v in chars {
                r = _range_v
                if r == utf8::RUNE_ERROR {
                    return 0
                }
            }
            return -1
        }
        if bytealg::index_byte_string(chars, s[0]) >= 0 {
            return 0
        }
        return -1
    }
    if chars.length() == 1 {
        let mutable cr = chars[0] as character
        if cr >= utf8::RUNE_SELF {
            cr = utf8::RUNE_ERROR
        }
        {
            let mutable i = s.length()
            while i > 0 {
                let (r, size) = utf8::decode_last_rune(s[..<i])
                i -= size
                if r == cr {
                    return i
                }
            }
        }
        return -1
    }
    {
        let mutable i = s.length()
        while i > 0 {
            let mutable r = s[i - 1] as character
            if r < utf8::RUNE_SELF {
                if bytealg::index_byte_string(chars, s[i - 1]) >= 0 {
                    return i - 1
                }
                i -= 1
                continue
            }
            let mutable size: integer = 0
            (r, size) = utf8::decode_last_rune(s[..<i])
            i -= size
            if r != utf8::RUNE_ERROR {
                if chars.length() == size {
                    if chars == r as string {
                        return i
                    }
                    continue
                }
                if bytealg::max_len >= size {
                    if bytealg::index_string(chars, r as string) >= 0 {
                        return i
                    }
                    continue
                }
            }
            for ch in chars {
                if r == ch {
                    return i
                }
            }
        }
    }
    return -1
}

//go:linkname gen_split bytes.genSplit
// Generic split: splits after each instance of sep,
// including sepSave bytes of sep in the subslices.
function gen_split(mutable s: [byte], sep: [byte], sep_save: integer, mutable n: integer) -> [[byte]] {
    if n == 0 {
        return nil
    }
    if sep.length() == 0 {
        return explode(s, n)
    }
    if n < 0 {
        n = count(s, sep) + 1
    }
    n = min(n, s.length() + 1)
    let mutable a = ([[byte]])::with_length(n)
    n -= 1
    let mutable i = 0
    while i < n {
        let m = index(s, sep)
        if m < 0 {
            break
        }
        a[i] = s[..<m + sep_save].clip()
        s = s[m + sep.length()..]
        i += 1
    }
    a[i] = s
    return a[..<i + 1]
}

//go:linkname split_n bytes.SplitN
// split_n slices s into subslices separated by sep and returns a slice of
// the subslices between those separators.
// If sep is empty, SplitN splits after each UTF-8 sequence.
// The count determines the number of subslices to return:
// - n > 0: at most n subslices; the last subslice will be the unsplit remainder;
// - n == 0: the result is nil (zero subslices);
// - n < 0: all subslices.
// To split around the first instance of a separator, see `cut`.
export function split_n(s: [byte], sep: [byte], n: integer) -> [[byte]] {
    return gen_split(s, sep, 0, n)
}

//go:linkname split_after_n bytes.SplitAfterN
// split_after_n slices s into subslices after each instance of sep and
// returns a slice of those subslices.
// If sep is empty, SplitAfterN splits after each UTF-8 sequence.
// The count determines the number of subslices to return:
// - n > 0: at most n subslices; the last subslice will be the unsplit remainder;
// - n == 0: the result is nil (zero subslices);
// - n < 0: all subslices.
export function split_after_n(s: [byte], sep: [byte], n: integer) -> [[byte]] {
    return gen_split(s, sep, sep.length(), n)
}

//go:linkname split bytes.Split
// split slices s into all subslices separated by sep and returns a slice of
// the subslices between those separators.
// If sep is empty, Split splits after each UTF-8 sequence.
// It is equivalent to SplitN with a count of -1.
// To split around the first instance of a separator, see `cut`.
export function split(s: [byte], sep: [byte]) -> [[byte]] {
    return gen_split(s, sep, 0, -1)
}

//go:linkname split_after bytes.SplitAfter
// split_after slices s into all subslices after each instance of sep and
// returns a slice of those subslices.
// If sep is empty, SplitAfter splits after each UTF-8 sequence.
// It is equivalent to SplitAfterN with a count of -1.
export function split_after(s: [byte], sep: [byte]) -> [[byte]] {
    return gen_split(s, sep, sep.length(), -1)
}

//go:linkname ascii_space bytes.asciiSpace
let ascii_space = ([uint8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

//go:linkname fields bytes.Fields
// fields interprets s as a sequence of UTF-8-encoded code points.
// It splits the slice s around each instance of one or more consecutive white space
// characters, as defined by `unicode::is_space`, returning a slice of subslices of s or an
// empty slice if s contains only white space. Every element of the returned slice is
// non-empty. Unlike `split`, leading and trailing runs of white space characters
// are discarded.
export function fields(s: [byte]) -> [[byte]] {
    let mutable n = 0
    let mutable was_space = 1
    let mutable set_bits = 0 as uint8
    {
        let mutable i = 0
        while i < s.length() {
            let r = s[i]
            set_bits |= r
            let is_space = ascii_space[r] as integer
            n += was_space & ~is_space
            was_space = is_space
            i += 1
        }
    }
    if set_bits >= utf8::RUNE_SELF {
        return fields_func(s, unicode::is_space)
    }
    let mutable a = ([[byte]])::with_length(n)
    let mutable na = 0
    let mutable field_start = 0
    let mutable i = 0
    while i < s.length() and ascii_space[s[i]] != 0 {
        i += 1
    }
    field_start = i
    while i < s.length() {
        if ascii_space[s[i]] == 0 {
            i += 1
            continue
        }
        a[na] = s[field_start..<i].clip()
        na += 1
        i += 1
        while i < s.length() and ascii_space[s[i]] != 0 {
            i += 1
        }
        field_start = i
    }
    if field_start < s.length() {
        a[na] = s[field_start..<s.length()].clip()
    }
    return a
}

//go:linkname fields_func bytes.FieldsFunc
// fields_func interprets s as a sequence of UTF-8-encoded code points.
// It splits the slice s at each run of code points c satisfying f(c) and
// returns a slice of subslices of s. If all code points in s satisfy f(c), or
// s.length() == 0, an empty slice is returned. Every element of the returned slice is
// non-empty. Unlike `split`, leading and trailing runs of code points
// satisfying f(c) are discarded.
// FieldsFunc makes no guarantees about the order in which it calls f(c)
// and assumes that f always returns the same value for a given c.
export function fields_func(s: [byte], f: (character) -> boolean) -> [[byte]] {
    // A span is used to record a slice of s of the form s[start:end].
    // The start index is inclusive and the end index is exclusive.
    struct Span {
        start: integer,
        end: integer,
    }
    let mutable spans = ([Span])::with_capacity(32)
    let mutable start = -1
    {
        let mutable i = 0
        while i < s.length() {
            let (r, size) = utf8::decode_rune(s[i..])
            if f(r) {
                if start >= 0 {
                    spans = spans.appending(Span { start: start, end: i })
                    start = -1
                }
            } else {
                if start < 0 {
                    start = i
                }
            }
            i += size
        }
    }
    if start >= 0 {
        spans = spans.appending(Span { start: start, end: s.length() })
    }
    let mutable a = ([[byte]])::with_length(spans.length())
    for (i, span) in spans {
        a[i] = s[span.start..<span.end].clip()
    }
    return a
}

//go:linkname join bytes.Join
// join concatenates the elements of s to create a new byte slice. The separator
// sep is placed between elements in the resulting slice.
export function join(s: [[byte]], sep: [byte]) -> [byte] {
    if s.length() == 0 {
        return []
    }
    if s.length() == 1 {
        return (nil as [byte]).extend(s[0])
    }
    let mutable n: integer = 0
    if sep.length() > 0 {
        if sep.length() >= MAX_INT / (s.length() - 1) {
            panic("bytes: Join output length overflow")
        }
        n += sep.length() * (s.length() - 1)
    }
    for v in s {
        if v.length() > MAX_INT - n {
            panic("bytes: Join output length overflow")
        }
        n += v.length()
    }
    let b = bytealg::make_no_zero(n)[..<n].clip()
    let mutable bp = b.copy_from(s[0])
    for v in s[1..] {
        bp += b[bp..].copy_from(sep)
        bp += b[bp..].copy_from(v)
    }
    return b
}

//go:linkname has_prefix bytes.HasPrefix
// has_prefix reports whether the byte slice s begins with prefix.
export function has_prefix(s: [byte], prefix: [byte]) -> boolean {
    return s.length() >= prefix.length() and equal(s[..<prefix.length()], prefix)
}

//go:linkname has_suffix bytes.HasSuffix
// has_suffix reports whether the byte slice s ends with suffix.
export function has_suffix(s: [byte], suffix: [byte]) -> boolean {
    return s.length() >= suffix.length() and equal(s[s.length() - suffix.length()..], suffix)
}

//go:linkname map bytes.Map
// map returns a copy of the byte slice s with all its characters modified
// according to the mapping function. If mapping returns a negative value, the character is
// dropped from the byte slice with no replacement. The characters in s and the
// output are interpreted as UTF-8-encoded code points.
export function map(mapping: (character) -> character, s: [byte]) -> [byte] {
    let mutable b = ([byte])::with_capacity(s.length())
    {
        let mutable i = 0
        while i < s.length() {
            let (mutable r, wid) = utf8::decode_rune(s[i..])
            r = mapping(r)
            if r >= 0 {
                b = utf8::append_rune(b, r)
            }
            i += wid
        }
    }
    return b
}

// repeat returns a new byte slice consisting of count copies of b.
// It panics if count is negative or if the result of (b.length() * count)
// overflows.
export function repeat(b: [byte], count: integer) -> [byte] {
    if count == 0 {
        return []
    }
    if count < 0 {
        panic("bytes: negative Repeat count")
    }
    let (hi, lo) = bits::mul(b.length() as uint, count as uint)
    if hi > 0 or lo > MAX_INT as uint {
        panic("bytes: Repeat output length overflow")
    }
    let n = lo as integer
    if b.length() == 0 {
        return []
    }
    // Past a certain chunk size it is counterproductive to use
    // larger chunks as the source of the write, as when the source
    // is too large we are basically just thrashing the CPU D-cache.
    // So if the result length is larger than an empirically-found
    // limit (8KB), we stop growing the source string once the limit
    // is reached and keep reusing the same source string - that
    // should therefore be always resident in the L1 cache - until we
    // have completed the construction of the result.
    // This yields significant speedups (up to +100%) in cases where
    // the result length is large (roughly, over L2 cache size).
    const CHUNK_LIMIT = 8 * 1024
    let mutable chunk_max = n
    if chunk_max > CHUNK_LIMIT {
        chunk_max = CHUNK_LIMIT / b.length() * b.length()
        if chunk_max == 0 {
            chunk_max = b.length()
        }
    }
    let nb = bytealg::make_no_zero(n)[..<n].clip()
    let mutable bp = nb.copy_from(b)
    while bp < n {
        let chunk = min(bp, chunk_max)
        bp += nb[bp..].copy_from(nb[..<chunk])
    }
    return nb
}

//go:linkname to_upper bytes.ToUpper
// to_upper returns a copy of the byte slice s with all Unicode letters mapped to
// their upper case.
export function to_upper(s: [byte]) -> [byte] {
    let mutable is_ascii = true
    let mutable has_lower = false
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if c >= utf8::RUNE_SELF {
                is_ascii = false
                break
            }
            has_lower = has_lower or ('a' <= c and c <= 'z')
            i += 1
        }
    }
    if is_ascii {
        if not has_lower {
            return ("" as [byte]).extend(s)
        }
        let mutable b = bytealg::make_no_zero(s.length())[..<s.length()].clip()
        {
            let mutable i = 0
            while i < s.length() {
                let mutable c = s[i]
                if 'a' <= c and c <= 'z' {
                    c -= 'a' - 'A'
                }
                b[i] = c
                i += 1
            }
        }
        return b
    }
    return map(unicode::to_upper, s)
}

//go:linkname to_lower bytes.ToLower
// to_lower returns a copy of the byte slice s with all Unicode letters mapped to
// their lower case.
export function to_lower(s: [byte]) -> [byte] {
    let mutable is_ascii = true
    let mutable has_upper = false
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if c >= utf8::RUNE_SELF {
                is_ascii = false
                break
            }
            has_upper = has_upper or ('A' <= c and c <= 'Z')
            i += 1
        }
    }
    if is_ascii {
        if not has_upper {
            return ("" as [byte]).extend(s)
        }
        let mutable b = bytealg::make_no_zero(s.length())[..<s.length()].clip()
        {
            let mutable i = 0
            while i < s.length() {
                let mutable c = s[i]
                if 'A' <= c and c <= 'Z' {
                    c += 'a' - 'A'
                }
                b[i] = c
                i += 1
            }
        }
        return b
    }
    return map(unicode::to_lower, s)
}

//go:linkname to_title bytes.ToTitle
// to_title treats s as UTF-8-encoded bytes and returns a copy with all the Unicode letters mapped to their title case.
export function to_title(s: [byte]) -> [byte] {
    return map(unicode::to_title, s)
}

//go:linkname to_upper_special bytes.ToUpperSpecial
// to_upper_special treats s as UTF-8-encoded bytes and returns a copy with all the Unicode letters mapped to their
// upper case, giving priority to the special casing rules.
export function to_upper_special(c: unicode::SpecialCase, s: [byte]) -> [byte] {
    return map(c.to_upper, s)
}

//go:linkname to_lower_special bytes.ToLowerSpecial
// to_lower_special treats s as UTF-8-encoded bytes and returns a copy with all the Unicode letters mapped to their
// lower case, giving priority to the special casing rules.
export function to_lower_special(c: unicode::SpecialCase, s: [byte]) -> [byte] {
    return map(c.to_lower, s)
}

//go:linkname to_title_special bytes.ToTitleSpecial
// to_title_special treats s as UTF-8-encoded bytes and returns a copy with all the Unicode letters mapped to their
// title case, giving priority to the special casing rules.
export function to_title_special(c: unicode::SpecialCase, s: [byte]) -> [byte] {
    return map(c.to_title, s)
}

//go:linkname to_valid_utf8 bytes.ToValidUTF8
// to_valid_utf8 treats s as UTF-8-encoded bytes and returns a copy with each run of bytes
// representing invalid UTF-8 replaced with the bytes in replacement, which may be empty.
export function to_valid_utf8(s: [byte], replacement: [byte]) -> [byte] {
    let mutable b = ([byte])::with_capacity(s.length() + replacement.length())
    let mutable invalid = false
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if c < utf8::RUNE_SELF {
                i += 1
                invalid = false
                b = b.appending(c)
                continue
            }
            let (_, wid) = utf8::decode_rune(s[i..])
            if wid == 1 {
                i += 1
                if not invalid {
                    invalid = true
                    b = b.extend(replacement)
                }
                continue
            }
            invalid = false
            b = b.extend(s[i..<i + wid])
            i += wid
        }
    }
    return b
}

//go:linkname is_separator bytes.isSeparator
// is_separator reports whether the character could mark a word boundary.
// TODO: update when package unicode captures more of the properties.
function is_separator(r: character) -> boolean {
    if r <= 0x7F {
        when {
            '0' <= r and r <= '9' => {
                return false
            }
            'a' <= r and r <= 'z' => {
                return false
            }
            'A' <= r and r <= 'Z' => {
                return false
            }
            r == '_' => {
                return false
            }
        }
        return true
    }
    if unicode::is_letter(r) or unicode::is_digit(r) {
        return false
    }
    return unicode::is_space(r)
}

//go:linkname title bytes.Title
// title treats s as UTF-8-encoded bytes and returns a copy with all Unicode letters that begin
// words mapped to their title case.
// Deprecated: The rule Title uses for word boundaries does not handle Unicode
// punctuation properly. Use golang.org/x/text/cases instead.
export function title(s: [byte]) -> [byte] {
    let mutable prev = ' '
    return map(function(r: character) -> character {
        if is_separator(prev) {
            prev = r
            return unicode::to_title(r)
        }
        prev = r
        return r
    }, s)
}

//go:linkname trim_left_func bytes.TrimLeftFunc
// trim_left_func treats s as UTF-8-encoded bytes and returns a subslice of s by slicing off
// all leading UTF-8-encoded code points c that satisfy f(c).
export function trim_left_func(s: [byte], f: (character) -> boolean) -> [byte] {
    let i = index_func_inner(s, f, false)
    if i == -1 {
        return nil
    }
    return s[i..]
}

//go:linkname trim_right_func bytes.TrimRightFunc
// trim_right_func returns a subslice of s by slicing off all trailing
// UTF-8-encoded code points c that satisfy f(c).
export function trim_right_func(s: [byte], f: (character) -> boolean) -> [byte] {
    let mutable i = last_index_func_inner(s, f, false)
    if i >= 0 and s[i] >= utf8::RUNE_SELF {
        let (_, wid) = utf8::decode_rune(s[i..])
        i += wid
    } else {
        i += 1
    }
    return s[0..<i]
}

//go:linkname trim_func bytes.TrimFunc
// trim_func returns a subslice of s by slicing off all leading and trailing
// UTF-8-encoded code points c that satisfy f(c).
export function trim_func(s: [byte], f: (character) -> boolean) -> [byte] {
    return trim_right_func(trim_left_func(s, f), f)
}

//go:linkname trim_prefix bytes.TrimPrefix
// trim_prefix returns s without the provided leading prefix string.
// If s doesn't start with prefix, s is returned unchanged.
export function trim_prefix(s: [byte], prefix: [byte]) -> [byte] {
    if has_prefix(s, prefix) {
        return s[prefix.length()..]
    }
    return s
}

//go:linkname trim_suffix bytes.TrimSuffix
// trim_suffix returns s without the provided trailing suffix string.
// If s doesn't end with suffix, s is returned unchanged.
export function trim_suffix(s: [byte], suffix: [byte]) -> [byte] {
    if has_suffix(s, suffix) {
        return s[..<s.length() - suffix.length()]
    }
    return s
}

//go:linkname index_func bytes.IndexFunc
// index_func interprets s as a sequence of UTF-8-encoded code points.
// It returns the byte index in s of the first Unicode
// code point satisfying f(c), or -1 if none do.
export function index_func(s: [byte], f: (character) -> boolean) -> integer {
    return index_func_inner(s, f, true)
}

//go:linkname last_index_func bytes.LastIndexFunc
// last_index_func interprets s as a sequence of UTF-8-encoded code points.
// It returns the byte index in s of the last Unicode
// code point satisfying f(c), or -1 if none do.
export function last_index_func(s: [byte], f: (character) -> boolean) -> integer {
    return last_index_func_inner(s, f, true)
}

//go:linkname index_func_inner bytes.indexFunc
// index_func_inner is the same as IndexFunc except that if
// truth==false, the sense of the predicate function is
// inverted.
function index_func_inner(s: [byte], f: (character) -> boolean, truth: boolean) -> integer {
    let mutable start = 0
    while start < s.length() {
        let (r, wid) = utf8::decode_rune(s[start..])
        if f(r) == truth {
            return start
        }
        start += wid
    }
    return -1
}

//go:linkname last_index_func_inner bytes.lastIndexFunc
// last_index_func_inner is the same as LastIndexFunc except that if
// truth==false, the sense of the predicate function is
// inverted.
function last_index_func_inner(s: [byte], f: (character) -> boolean, truth: boolean) -> integer {
    {
        let mutable i = s.length()
        while i > 0 {
            let mutable r = s[i - 1] as character
            let mutable size = 1
            if r >= utf8::RUNE_SELF {
                (r, size) = utf8::decode_last_rune(s[0..<i])
            }
            i -= size
            if f(r) == truth {
                return i
            }
        }
    }
    return -1
}

// AsciiSet is a 256-byte lookup table for fast ASCII character membership testing.
// Each element corresponds to an ASCII character value, with true indicating the
// character is in the set. Using bool instead of byte allows the compiler to
// eliminate the comparison instruction, as bool values are guaranteed to be 0 or 1.
// The full 256-element table is used rather than a 128-element table to avoid
// additional operations in the lookup path. Alternative approaches were tested:
// - [128]bool with explicit bounds check (if c >= 128): introduces branches
// that cause pipeline stalls, resulting in ~70% slower performance
// - [128]bool with masking (c&0x7f): eliminates bounds checks but the AND
// operation still costs ~10% performance compared to direct indexing
// The 256-element array allows direct indexing with no bounds checks, no branches,
// and no masking operations, providing optimal performance. The additional 128 bytes
// of memory is a worthwhile tradeoff for the simpler, faster code.
type AsciiSet = [boolean; 256]

//go:linkname make_ascii_set bytes.makeASCIISet
// make_ascii_set creates a set of ASCII characters and reports whether all
// characters in chars are ASCII.
function make_ascii_set(chars: string) -> (AsciiSet, boolean) {
    let mutable as: AsciiSet = AsciiSet::zero()
    {
        let mutable i = 0
        while i < chars.length() {
            let c = chars[i]
            if c >= utf8::RUNE_SELF {
                return (as, false)
            }
            as[c] = true
            i += 1
        }
    }
    return (as, true)
}

// AsciiSet.contains reports whether c is inside the set.
function (as: &AsciiSet).contains(c: byte) -> boolean {
    return as[c]
}

//go:linkname should_use_ascii_set bytes.shouldUseASCIISet
// should_use_ascii_set returns whether to use the lookup table optimization.
// The threshold of 8 bytes balances initialization cost against per-byte
// search cost, performing well across all charset sizes.
// More complex heuristics (e.g., different thresholds per charset size)
// add branching overhead that eats away any theoretical improvements.
function should_use_ascii_set(buf_len: integer) -> boolean {
    return buf_len > 8
}

//go:linkname contains_rune_inner bytes.containsRune
// contains_rune_inner is a simplified version of strings.ContainsRune
// to avoid importing the strings package.
// We avoid bytes.ContainsRune to avoid allocating a temporary copy of s.
function contains_rune_inner(s: string, r: character) -> boolean {
    for c in s {
        if c == r {
            return true
        }
    }
    return false
}

//go:linkname trim bytes.Trim
// trim returns a subslice of s by slicing off all leading and
// trailing UTF-8-encoded code points contained in cutset.
export function trim(s: [byte], cutset: string) -> [byte] {
    if s.length() == 0 {
        return nil
    }
    if cutset == "" {
        return s
    }
    if cutset.length() == 1 and cutset[0] < utf8::RUNE_SELF {
        return trim_left_byte(trim_right_byte(s, cutset[0]), cutset[0])
    }
    {
        let (mutable as, ok) = make_ascii_set(cutset)
        if ok {
            return trim_left_ascii(trim_right_ascii(s, &as), &as)
        }
    }
    return trim_left_unicode(trim_right_unicode(s, cutset), cutset)
}

//go:linkname trim_left bytes.TrimLeft
// trim_left returns a subslice of s by slicing off all leading
// UTF-8-encoded code points contained in cutset.
export function trim_left(s: [byte], cutset: string) -> [byte] {
    if s.length() == 0 {
        return nil
    }
    if cutset == "" {
        return s
    }
    if cutset.length() == 1 and cutset[0] < utf8::RUNE_SELF {
        return trim_left_byte(s, cutset[0])
    }
    {
        let (mutable as, ok) = make_ascii_set(cutset)
        if ok {
            return trim_left_ascii(s, &as)
        }
    }
    return trim_left_unicode(s, cutset)
}

//go:linkname trim_left_byte bytes.trimLeftByte
function trim_left_byte(mutable s: [byte], c: byte) -> [byte] {
    while s.length() > 0 and s[0] == c {
        s = s[1..]
    }
    if s.length() == 0 {
        return nil
    }
    return s
}

//go:linkname trim_left_ascii bytes.trimLeftASCII
function trim_left_ascii(mutable s: [byte], mutable as: &AsciiSet) -> [byte] {
    while s.length() > 0 {
        if not as.contains(s[0]) {
            break
        }
        s = s[1..]
    }
    if s.length() == 0 {
        return nil
    }
    return s
}

//go:linkname trim_left_unicode bytes.trimLeftUnicode
function trim_left_unicode(mutable s: [byte], cutset: string) -> [byte] {
    while s.length() > 0 {
        let (r, n) = utf8::decode_rune(s)
        if not contains_rune_inner(cutset, r) {
            break
        }
        s = s[n..]
    }
    if s.length() == 0 {
        return nil
    }
    return s
}

//go:linkname trim_right bytes.TrimRight
// trim_right returns a subslice of s by slicing off all trailing
// UTF-8-encoded code points that are contained in cutset.
export function trim_right(s: [byte], cutset: string) -> [byte] {
    if s.length() == 0 or cutset == "" {
        return s
    }
    if cutset.length() == 1 and cutset[0] < utf8::RUNE_SELF {
        return trim_right_byte(s, cutset[0])
    }
    {
        let (mutable as, ok) = make_ascii_set(cutset)
        if ok {
            return trim_right_ascii(s, &as)
        }
    }
    return trim_right_unicode(s, cutset)
}

//go:linkname trim_right_byte bytes.trimRightByte
function trim_right_byte(mutable s: [byte], c: byte) -> [byte] {
    while s.length() > 0 and s[s.length() - 1] == c {
        s = s[..<s.length() - 1]
    }
    return s
}

//go:linkname trim_right_ascii bytes.trimRightASCII
function trim_right_ascii(mutable s: [byte], mutable as: &AsciiSet) -> [byte] {
    while s.length() > 0 {
        if not as.contains(s[s.length() - 1]) {
            break
        }
        s = s[..<s.length() - 1]
    }
    return s
}

//go:linkname trim_right_unicode bytes.trimRightUnicode
function trim_right_unicode(mutable s: [byte], cutset: string) -> [byte] {
    while s.length() > 0 {
        let mutable r = s[s.length() - 1] as character
        let mutable n = 1
        if r >= utf8::RUNE_SELF {
            (r, n) = utf8::decode_last_rune(s)
        }
        if not contains_rune_inner(cutset, r) {
            break
        }
        s = s[..<s.length() - n]
    }
    return s
}

//go:linkname trim_space bytes.TrimSpace
// trim_space returns a subslice of s by slicing off all leading and
// trailing white space, as defined by Unicode.
export function trim_space(mutable s: [byte]) -> [byte] {
    for (lo, c) in s {
        if c >= utf8::RUNE_SELF {
            return trim_func(s[lo..], unicode::is_space)
        }
        if ascii_space[c] != 0 {
            continue
        }
        s = s[lo..]
        {
            let mutable hi = s.length() - 1
            while hi >= 0 {
                let c = s[hi]
                if c >= utf8::RUNE_SELF {
                    return trim_func(s[..<hi + 1], unicode::is_space)
                }
                if ascii_space[c] == 0 {
                    return s[..<hi + 1]
                }
                hi -= 1
            }
        }
    }
    return nil
}

//go:linkname runes bytes.Runes
// characters interprets s as a sequence of UTF-8-encoded code points.
// It returns a slice of characters (Unicode code points) equivalent to s.
export function runes(mutable s: [byte]) -> [character] {
    let mutable t = ([character])::with_length(utf8::rune_count(s))
    let mutable i = 0
    while s.length() > 0 {
        let (r, l) = utf8::decode_rune(s)
        t[i] = r
        i += 1
        s = s[l..]
    }
    return t
}

//go:linkname replace bytes.Replace
// replace returns a copy of the slice s with the first n
// non-overlapping instances of old replaced by new.
// If old is empty, it matches at the beginning of the slice
// and after each UTF-8 sequence, yielding up to k+1 replacements
// for a k-character slice.
// If n < 0, there is no limit on the number of replacements.
export function replace(s: [byte], old: [byte], new: [byte], mutable n: integer) -> [byte] {
    let mutable m = 0
    if n != 0 {
        m = count(s, old)
    }
    if m == 0 {
        return (nil as [byte]).extend(s)
    }
    if n < 0 or m < n {
        n = m
    }
    let t = ([byte])::with_length(s.length() + n * (new.length() - old.length()))
    let mutable w = 0
    let mutable start = 0
    if old.length() > 0 {
        for _ in 0..<n {
            let j = start + index(s[start..], old)
            w += t[w..].copy_from(s[start..<j])
            w += t[w..].copy_from(new)
            start = j + old.length()
        }
    } else {
        w += t[w..].copy_from(new)
        for _ in 0..<n - 1 {
            let (_, wid) = utf8::decode_rune(s[start..])
            let j = start + wid
            w += t[w..].copy_from(s[start..<j])
            w += t[w..].copy_from(new)
            start = j
        }
    }
    w += t[w..].copy_from(s[start..])
    return t[0..<w]
}

//go:linkname replace_all bytes.ReplaceAll
// replace_all returns a copy of the slice s with all
// non-overlapping instances of old replaced by new.
// If old is empty, it matches at the beginning of the slice
// and after each UTF-8 sequence, yielding up to k+1 replacements
// for a k-character slice.
export function replace_all(s: [byte], old: [byte], new: [byte]) -> [byte] {
    return replace(s, old, new, -1)
}

//go:linkname equal_fold bytes.EqualFold
// equal_fold reports whether s and t, interpreted as UTF-8 strings,
// are equal under simple Unicode case-folding, which is a more general
// form of case-insensitivity.
export function equal_fold(mutable s: [byte], mutable t: [byte]) -> boolean {
    let mutable i = 0
    {
        let n = min(s.length(), t.length())
        while i < n {
            let mutable sr = s[i]
            let mutable tr = t[i]
            if sr | tr >= utf8::RUNE_SELF {
                jump 'has_unicode
            }
            if tr == sr {
                i += 1
                continue
            }
            if tr < sr {
                (tr, sr) = (sr, tr)
            }
            if 'A' <= sr and sr <= 'Z' and tr == sr + 'a' - 'A' {
                i += 1
                continue
            }
            return false
            i += 1
        }
    }
    return s.length() == t.length()
    label 'has_unicode:
    s = s[i..]
    t = t[i..]
    while s.length() != 0 and t.length() != 0 {
        let (mutable sr, mutable size) = utf8::decode_rune(s)
        s = s[size..]
        let mutable tr: int32 = '\0'
        (tr, size) = utf8::decode_rune(t)
        t = t[size..]
        if tr == sr {
            continue
        }
        if tr < sr {
            (tr, sr) = (sr, tr)
        }
        if tr < utf8::RUNE_SELF {
            if 'A' <= sr and sr <= 'Z' and tr == sr + 'a' - 'A' {
                continue
            }
            return false
        }
        let mutable r = unicode::simple_fold(sr)
        while r != sr and r < tr {
            r = unicode::simple_fold(r)
        }
        if r == tr {
            continue
        }
        return false
    }
    return s.length() == t.length()
}

//go:linkname index bytes.Index
// index returns the index of the first instance of sep in s, or -1 if sep is not present in s.
export function index(s: [byte], sep: [byte]) -> integer {
    let n = sep.length()
    when {
        n == 0 => {
            return 0
        }
        n == 1 => {
            return index_byte(s, sep[0])
        }
        n == s.length() => {
            if equal(sep, s) {
                return 0
            }
            return -1
        }
        n > s.length() => {
            return -1
        }
        n <= bytealg::max_len => {
            if s.length() <= bytealg::MAX_BRUTE_FORCE {
                return bytealg::index(s, sep)
            }
            let c0 = sep[0]
            let c1 = sep[1]
            let mutable i = 0
            let t = s.length() - n + 1
            let mutable fails = 0
            while i < t {
                if s[i] != c0 {
                    let o = index_byte(s[i + 1..<t], c0)
                    if o < 0 {
                        return -1
                    }
                    i += o + 1
                }
                if s[i + 1] == c1 and equal(s[i..<i + n], sep) {
                    return i
                }
                fails += 1
                i += 1
                if fails > bytealg::cutover(i) {
                    let r = bytealg::index(s[i..], sep)
                    if r >= 0 {
                        return r + i
                    }
                    return -1
                }
            }
            return -1
        }
    }
    let c0 = sep[0]
    let c1 = sep[1]
    let mutable i = 0
    let mutable fails = 0
    let t = s.length() - n + 1
    while i < t {
        if s[i] != c0 {
            let o = index_byte(s[i + 1..<t], c0)
            if o < 0 {
                break
            }
            i += o + 1
        }
        if s[i + 1] == c1 and equal(s[i..<i + n], sep) {
            return i
        }
        i += 1
        fails += 1
        if fails >= 4 + (i >> 4) and i < t {
            let j = bytealg::index_rabin_karp(s[i..], sep)
            if j < 0 {
                return -1
            }
            return i + j
        }
    }
    return -1
}

//go:linkname cut bytes.Cut
// cut slices s around the first instance of sep,
// returning the text before and after sep.
// The found result reports whether sep appears in s.
// If sep does not appear in s, cut returns s, nil, false.
// Cut returns slices of the original slice s, not copies.
export function cut(s: [byte], sep: [byte]) -> ([byte], [byte], boolean) {
    {
        let i = index(s, sep)
        if i >= 0 {
            return (s[..<i], s[i + sep.length()..], true)
        }
    }
    return (s, nil, false)
}

//go:linkname clone bytes.Clone
// clone returns a copy of b[:b.length()].
// The result may have additional unused capacity.
// Clone(nil) returns nil.
export function clone(b: [byte]) -> [byte] {
    if b == nil {
        return nil
    }
    return (nil as [byte]).extend(b)
}

//go:linkname cut_prefix bytes.CutPrefix
// cut_prefix returns s without the provided leading prefix byte slice
// and reports whether it found the prefix.
// If s doesn't start with prefix, CutPrefix returns s, false.
// If prefix is the empty byte slice, CutPrefix returns s, true.
// CutPrefix returns slices of the original slice s, not copies.
export function cut_prefix(s: [byte], prefix: [byte]) -> ([byte], boolean) {
    if not has_prefix(s, prefix) {
        return (s, false)
    }
    return (s[prefix.length()..], true)
}

//go:linkname cut_suffix bytes.CutSuffix
// cut_suffix returns s without the provided ending suffix byte slice
// and reports whether it found the suffix.
// If s doesn't end with suffix, CutSuffix returns s, false.
// If suffix is the empty byte slice, CutSuffix returns s, true.
// CutSuffix returns slices of the original slice s, not copies.
export function cut_suffix(s: [byte], suffix: [byte]) -> ([byte], boolean) {
    if not has_suffix(s, suffix) {
        return (s, false)
    }
    return (s[..<s.length() - suffix.length()], true)
}

//go:linkname cut_last bytes.CutLast
// cut_last slices s around the last instance of sep,
// returning the text before and after sep.
// The found result reports whether sep appears in s.
// If sep does not appear in s, CutLast returns s, nil, false.
// CutLast returns slices of the original slice s, not copies.
export function cut_last(s: [byte], sep: [byte]) -> ([byte], [byte], boolean) {
    {
        let i = last_index(s, sep)
        if i >= 0 {
            return (s[..<i], s[i + sep.length()..], true)
        }
    }
    return (s, nil, false)
}

//go:linkname repeat bytes.Repeat
