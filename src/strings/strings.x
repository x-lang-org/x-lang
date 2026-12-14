// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package strings implements simple functions to manipulate UTF-8 encoded strings.
//
// For information about UTF-8 strings in Go, see https://blog.golang.org/strings.

// Translated from go1.27.5 src/strings/strings.go
module strings

import internal.bytealg
import internal.stringslite
import math.bits
import unicode
import unicode.utf8

const MAX_INT = (~(0 as uint) >> 1) as integer

// explode splits s into a slice of UTF-8 strings,
// one string per Unicode character up to a maximum of n (n < 0 means no limit).
// Invalid UTF-8 bytes are sliced individually.
function explode(mutable s: string, mutable n: integer) -> [string] {
    let l = utf8::rune_count_in_string(s)
    if n < 0 or n > l {
        n = l
    }
    let mutable a = ([string])::with_length(n)
    {
        let mutable i = 0
        while i < n - 1 {
            let (_, size) = utf8::decode_rune_in_string(s)
            a[i] = s[..<size]
            s = s[size..]
            i += 1
        }
    }
    if n > 0 {
        a[n - 1] = s
    }
    return a
}

// count counts the number of non-overlapping instances of substr in s.
// If substr is an empty string, Count returns 1 + the number of Unicode code points in s.
export function count(mutable s: string, substr: string) -> integer {
    if substr.length() == 0 {
        return utf8::rune_count_in_string(s) + 1
    }
    if substr.length() == 1 {
        return bytealg::count_string(s, substr[0])
    }
    let mutable n = 0
    loop {
        let i = index(s, substr)
        if i == -1 {
            return n
        }
        n += 1
        s = s[i + substr.length()..]
    }
}

// contains reports whether substr is within s.
export function contains(s: string, substr: string) -> boolean {
    return index(s, substr) >= 0
}

// contains_any reports whether any Unicode code points in chars are within s.
export function contains_any(s: string, chars: string) -> boolean {
    return index_any(s, chars) >= 0
}

// contains_rune reports whether the Unicode code point r is within s.
export function contains_rune(s: string, r: character) -> boolean {
    return index_rune(s, r) >= 0
}

// contains_func reports whether any Unicode code points r within s satisfy f(r).
// It stops as soon as a call to f returns true.
export function contains_func(s: string, f: (character) -> boolean) -> boolean {
    return index_func(s, f) >= 0
}

// last_index returns the index of the last instance of substr in s, or -1 if substr is not present in s.
export function last_index(s: string, substr: string) -> integer {
    let n = substr.length()
    when {
        n == 0 => {
            return s.length()
        }
        n == 1 => {
            return bytealg::last_index_byte_string(s, substr[0])
        }
        n == s.length() => {
            if substr == s {
                return 0
            }
            return -1
        }
        n > s.length() => {
            return -1
        }
    }
    return bytealg::last_index_rabin_karp(s, substr)
}

// index_byte returns the index of the first instance of c in s, or -1 if c is not present in s.
export function index_byte(s: string, c: byte) -> integer {
    return stringslite::index_byte(s, c)
}

// index_rune returns the index of the first instance of the Unicode code point
// r, or -1 if character is not present in s.
// If r is `utf8::RUNE_ERROR`, it returns the first instance of any
// invalid UTF-8 byte sequence.
export function index_rune(s: string, r: character) -> integer {
    const HAVE_FAST_INDEX = bytealg::MAX_BRUTE_FORCE > 0
    when {
        0 <= r and r < utf8::RUNE_SELF => {
            return index_byte(s, r as byte)
        }
        r == utf8::RUNE_ERROR => {
            for (i, r) in s {
                if r == utf8::RUNE_ERROR {
                    return i
                }
            }
            return -1
        }
        not utf8::valid_rune(r) => {
            return -1
        }
        _ => {
            let rs = r as string
            let last = rs.length() - 1
            let mutable i = last
            let mutable fails = 0
            while i < s.length() {
                if s[i] != rs[last] {
                    let o = index_byte(s[i + 1..], rs[last])
                    if o < 0 {
                        return -1
                    }
                    i += o + 1
                }
                {
                    let mutable j = 1
                    while j < rs.length() {
                        if s[i - j] != rs[last - j] {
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
                    let j = bytealg::index_string(s[i - last..], r as string)
                    if j >= 0 {
                        return i + j - last
                    }
                }
            } else {
                let c0 = rs[last]
                let c1 = rs[last - 1]
                label 'loop:
                while i < s.length() {
                    if s[i] == c0 and s[i - 1] == c1 {
                        {
                            let mutable k = 2
                            while k < rs.length() {
                                if s[i - k] != rs[last - k] {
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

// index_any returns the index of the first instance of any Unicode code point
// from chars in s, or -1 if no Unicode code point from chars is present in s.
export function index_any(s: string, chars: string) -> integer {
    if chars == "" {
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
                {
                    let mutable i = 0
                    while i < s.length() {
                        if as.contains(s[i]) {
                            return i
                        }
                        i += 1
                    }
                }
                return -1
            }
        }
    }
    for (i, c) in s {
        if index_rune(chars, c) >= 0 {
            return i
        }
    }
    return -1
}

// last_index_any returns the index of the last instance of any Unicode code
// point from chars in s, or -1 if no Unicode code point from chars is
// present in s.
export function last_index_any(s: string, chars: string) -> integer {
    if chars == "" {
        return -1
    }
    if s.length() == 1 {
        let mutable rc = s[0] as character
        if rc >= utf8::RUNE_SELF {
            rc = utf8::RUNE_ERROR
        }
        if index_rune(chars, rc) >= 0 {
            return 0
        }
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
    if chars.length() == 1 {
        let mutable rc = chars[0] as character
        if rc >= utf8::RUNE_SELF {
            rc = utf8::RUNE_ERROR
        }
        {
            let mutable i = s.length()
            while i > 0 {
                let (r, size) = utf8::decode_last_rune_in_string(s[..<i])
                i -= size
                if rc == r {
                    return i
                }
            }
        }
        return -1
    }
    {
        let mutable i = s.length()
        while i > 0 {
            let (r, size) = utf8::decode_last_rune_in_string(s[..<i])
            i -= size
            if index_rune(chars, r) >= 0 {
                return i
            }
        }
    }
    return -1
}

// last_index_byte returns the index of the last instance of c in s, or -1 if c is not present in s.
export function last_index_byte(s: string, c: byte) -> integer {
    return bytealg::last_index_byte_string(s, c)
}

// Generic split: splits after each instance of sep,
// including sepSave bytes of sep in the subarrays.
function gen_split(mutable s: string, sep: string, sep_save: integer, mutable n: integer) -> [string] {
    if n == 0 {
        return nil
    }
    if sep == "" {
        return explode(s, n)
    }
    if n < 0 {
        n = count(s, sep) + 1
    }
    n = min(n, s.length() + 1)
    let mutable a = ([string])::with_length(n)
    n -= 1
    let mutable i = 0
    while i < n {
        let m = index(s, sep)
        if m < 0 {
            break
        }
        a[i] = s[..<m + sep_save]
        s = s[m + sep.length()..]
        i += 1
    }
    a[i] = s
    return a[..<i + 1]
}

// split_n slices s into substrings separated by sep and returns a slice of
// the substrings between those separators.
// The count determines the number of substrings to return:
// - n > 0: at most n substrings; the last substring will be the unsplit remainder;
// - n == 0: the result is nil (zero substrings);
// - n < 0: all substrings.
// Edge cases for s and sep (for example, empty strings) are handled
// as described in the documentation for `split`.
// To split around the first instance of a separator, see `cut`.
export function split_n(s: string, sep: string, n: integer) -> [string] {
    return gen_split(s, sep, 0, n)
}

// split_after_n slices s into substrings after each instance of sep and
// returns a slice of those substrings.
// The count determines the number of substrings to return:
// - n > 0: at most n substrings; the last substring will be the unsplit remainder;
// - n == 0: the result is nil (zero substrings);
// - n < 0: all substrings.
// Edge cases for s and sep (for example, empty strings) are handled
// as described in the documentation for `split_after`.
export function split_after_n(s: string, sep: string, n: integer) -> [string] {
    return gen_split(s, sep, sep.length(), n)
}

// split slices s into all substrings separated by sep and returns a slice of
// the substrings between those separators.
// If s does not contain sep and sep is not empty, Split returns a
// slice of length 1 whose only element is s.
// If sep is empty, Split splits after each UTF-8 sequence. If both s
// and sep are empty, Split returns an empty slice.
// It is equivalent to `split_n` with a count of -1.
// To split around the first instance of a separator, see `cut`.
export function split(s: string, sep: string) -> [string] {
    return gen_split(s, sep, 0, -1)
}

// split_after slices s into all substrings after each instance of sep and
// returns a slice of those substrings.
// If s does not contain sep and sep is not empty, SplitAfter returns
// a slice of length 1 whose only element is s.
// If sep is empty, SplitAfter splits after each UTF-8 sequence. If
// both s and sep are empty, SplitAfter returns an empty slice.
// It is equivalent to `split_after_n` with a count of -1.
export function split_after(s: string, sep: string) -> [string] {
    return gen_split(s, sep, sep.length(), -1)
}

let ascii_space = ([uint8; 256]) { 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

// fields splits the string s around each instance of one or more consecutive white space
// characters, as defined by `unicode::is_space`, returning a slice of substrings of s or an
// empty slice if s contains only white space. Every element of the returned slice is
// non-empty. Unlike `split`, leading and trailing runs of white space characters
// are discarded.
export function fields(s: string) -> [string] {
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
    let mutable a = ([string])::with_length(n)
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
        a[na] = s[field_start..<i]
        na += 1
        i += 1
        while i < s.length() and ascii_space[s[i]] != 0 {
            i += 1
        }
        field_start = i
    }
    if field_start < s.length() {
        a[na] = s[field_start..]
    }
    return a
}

// fields_func splits the string s at each run of Unicode code points c satisfying f(c)
// and returns an array of slices of s. If all code points in s satisfy f(c) or the
// string is empty, an empty slice is returned. Every element of the returned slice is
// non-empty. Unlike `split`, leading and trailing runs of code points satisfying f(c)
// are discarded.
// FieldsFunc makes no guarantees about the order in which it calls f(c)
// and assumes that f always returns the same value for a given c.
export function fields_func(s: string, f: (character) -> boolean) -> [string] {
    // A span is used to record a slice of s of the form s[start:end].
    // The start index is inclusive and the end index is exclusive.
    struct Span {
        start: integer,
        end: integer,
    }
    let mutable spans = ([Span])::with_capacity(32)
    let mutable start = -1
    for (end, rune_val) in s {
        if f(rune_val) {
            if start >= 0 {
                spans = spans.appending(Span { start: start, end: end })
                start = ~start
            }
        } else {
            if start < 0 {
                start = end
            }
        }
    }
    if start >= 0 {
        spans = spans.appending(Span { start: start, end: s.length() })
    }
    let mutable a = ([string])::with_length(spans.length())
    for (i, span) in spans {
        a[i] = s[span.start..<span.end]
    }
    return a
}

// join concatenates the elements of its first argument to create a single string. The separator
// string sep is placed between elements in the resulting string.
export function join(elems: [string], sep: string) -> string {
    when elems.length() is {
        0 => {
            return ""
        }
        1 => {
            return elems[0]
        }
    }
    let mutable n: integer = 0
    if sep.length() > 0 {
        if sep.length() >= MAX_INT / (elems.length() - 1) {
            panic("strings: Join output length overflow")
        }
        n += sep.length() * (elems.length() - 1)
    }
    for elem in elems {
        if elem.length() > MAX_INT - n {
            panic("strings: Join output length overflow")
        }
        n += elem.length()
    }
    let mutable b = Builder {}
    b.grow(n)
    b.write_string(elems[0])
    for s in elems[1..] {
        b.write_string(sep)
        b.write_string(s)
    }
    return b.string()
}

// has_prefix reports whether the string s begins with prefix.
export function has_prefix(s: string, prefix: string) -> boolean {
    return stringslite::has_prefix(s, prefix)
}

// has_suffix reports whether the string s ends with suffix.
export function has_suffix(s: string, suffix: string) -> boolean {
    return stringslite::has_suffix(s, suffix)
}

// map returns a copy of the string s with all its characters modified
// according to the mapping function. If mapping returns a negative value, the character is
// dropped from the string with no replacement.
export function map(mapping: (character) -> character, mutable s: string) -> string {
    let mutable b = Builder {}
    for (i, c) in s {
        let r = mapping(c)
        if r == c and c != utf8::RUNE_ERROR {
            continue
        }
        let mutable width: integer = 0
        if c == utf8::RUNE_ERROR {
            (c, width) = utf8::decode_rune_in_string(s[i..])
            if width != 1 and r == c {
                continue
            }
        } else {
            width = utf8::rune_len(c)
        }
        b.grow(s.length() + utf8::UTF_MAX)
        b.write_string(s[..<i])
        if r >= 0 {
            b.write_rune(r)
        }
        s = s[i + width..]
        break
    }
    if b.cap() == 0 {
        return s
    }
    for c in s {
        let r = mapping(c)
        if r >= 0 {
            if r < utf8::RUNE_SELF {
                b.write_byte(r as byte)
            } else {
                b.write_rune(r)
            }
        }
    }
    return b.string()
}

const REPEATED_SPACES = "" + "                                                                " + "                                                                "

const REPEATED_DASHES = "" + "----------------------------------------------------------------" + "----------------------------------------------------------------"

const REPEATED_ZEROES = "" + "0000000000000000000000000000000000000000000000000000000000000000"

const REPEATED_EQUALS = "" + "================================================================" + "================================================================"

const REPEATED_TABS = "" + "\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t" + "\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t"

// repeat returns a new string consisting of count copies of the string s.
// It panics if count is negative or if the result of (s.length() * count)
// overflows.
export function repeat(s: string, count: integer) -> string {
    when count is {
        0 => {
            return ""
        }
        1 => {
            return s
        }
    }
    if count < 0 {
        panic("strings: negative Repeat count")
    }
    let (hi, lo) = bits::mul(s.length() as uint, count as uint)
    if hi > 0 or lo > MAX_INT as uint {
        panic("strings: Repeat output length overflow")
    }
    let n = lo as integer
    if s.length() == 0 {
        return ""
    }
    when s[0] is {
        ' ' | '-' | '0' | '=' | '\t' => {
            when {
                n <= REPEATED_SPACES.length() and has_prefix(REPEATED_SPACES, s) => {
                    return REPEATED_SPACES[..<n]
                }
                n <= REPEATED_DASHES.length() and has_prefix(REPEATED_DASHES, s) => {
                    return REPEATED_DASHES[..<n]
                }
                n <= REPEATED_ZEROES.length() and has_prefix(REPEATED_ZEROES, s) => {
                    return REPEATED_ZEROES[..<n]
                }
                n <= REPEATED_EQUALS.length() and has_prefix(REPEATED_EQUALS, s) => {
                    return REPEATED_EQUALS[..<n]
                }
                n <= REPEATED_TABS.length() and has_prefix(REPEATED_TABS, s) => {
                    return REPEATED_TABS[..<n]
                }
            }
        }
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
    if n > CHUNK_LIMIT {
        chunk_max = CHUNK_LIMIT / s.length() * s.length()
        if chunk_max == 0 {
            chunk_max = s.length()
        }
    }
    let mutable b = Builder {}
    b.grow(n)
    b.write_string(s)
    while b.len() < n {
        let chunk = min(n - b.len(), b.len(), chunk_max)
        b.write_string(b.string()[..<chunk])
    }
    return b.string()
}

// to_upper returns s with all Unicode letters mapped to their upper case.
export function to_upper(s: string) -> string {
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
            return s
        }
        let mutable b = Builder {}
        let mutable pos: integer = 0
        b.grow(s.length())
        {
            let mutable i = 0
            while i < s.length() {
                let mutable c = s[i]
                if 'a' <= c and c <= 'z' {
                    c -= 'a' - 'A'
                    if pos < i {
                        b.write_string(s[pos..<i])
                    }
                    b.write_byte(c)
                    pos = i + 1
                }
                i += 1
            }
        }
        if pos < s.length() {
            b.write_string(s[pos..])
        }
        return b.string()
    }
    return map(unicode::to_upper, s)
}

// to_lower returns s with all Unicode letters mapped to their lower case.
export function to_lower(s: string) -> string {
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
            return s
        }
        let mutable b = Builder {}
        let mutable pos: integer = 0
        b.grow(s.length())
        {
            let mutable i = 0
            while i < s.length() {
                let mutable c = s[i]
                if 'A' <= c and c <= 'Z' {
                    c += 'a' - 'A'
                    if pos < i {
                        b.write_string(s[pos..<i])
                    }
                    b.write_byte(c)
                    pos = i + 1
                }
                i += 1
            }
        }
        if pos < s.length() {
            b.write_string(s[pos..])
        }
        return b.string()
    }
    return map(unicode::to_lower, s)
}

// to_title returns a copy of the string s with all Unicode letters mapped to
// their Unicode title case.
export function to_title(s: string) -> string {
    return map(unicode::to_title, s)
}

// to_upper_special returns a copy of the string s with all Unicode letters mapped to their
// upper case using the case mapping specified by c.
export function to_upper_special(c: unicode::SpecialCase, s: string) -> string {
    return map(c.to_upper, s)
}

// to_lower_special returns a copy of the string s with all Unicode letters mapped to their
// lower case using the case mapping specified by c.
export function to_lower_special(c: unicode::SpecialCase, s: string) -> string {
    return map(c.to_lower, s)
}

// to_title_special returns a copy of the string s with all Unicode letters mapped to their
// Unicode title case, giving priority to the special casing rules.
export function to_title_special(c: unicode::SpecialCase, s: string) -> string {
    return map(c.to_title, s)
}

// to_valid_utf8 returns a copy of the string s with each run of invalid UTF-8 byte sequences
// replaced by the replacement string, which may be empty.
export function to_valid_utf8(mutable s: string, replacement: string) -> string {
    let mutable b = Builder {}
    for (i, c) in s {
        if c != utf8::RUNE_ERROR {
            continue
        }
        let (_, wid) = utf8::decode_rune_in_string(s[i..])
        if wid == 1 {
            b.grow(s.length() + replacement.length())
            b.write_string(s[..<i])
            s = s[i..]
            break
        }
    }
    if b.cap() == 0 {
        return s
    }
    let mutable invalid = false
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            if c < utf8::RUNE_SELF {
                i += 1
                invalid = false
                b.write_byte(c)
                continue
            }
            let (_, wid) = utf8::decode_rune_in_string(s[i..])
            if wid == 1 {
                i += 1
                if not invalid {
                    invalid = true
                    b.write_string(replacement)
                }
                continue
            }
            invalid = false
            b.write_string(s[i..<i + wid])
            i += wid
        }
    }
    return b.string()
}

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

// title returns a copy of the string s with all Unicode letters that begin words
// mapped to their Unicode title case.
// Deprecated: The rule Title uses for word boundaries does not handle Unicode
// punctuation properly. Use golang.org/x/text/cases instead.
export function title(s: string) -> string {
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

// trim_left_func returns a slice of the string s with all leading
// Unicode code points c satisfying f(c) removed.
export function trim_left_func(s: string, f: (character) -> boolean) -> string {
    let i = index_func_inner(s, f, false)
    if i == -1 {
        return ""
    }
    return s[i..]
}

// trim_right_func returns a slice of the string s with all trailing
// Unicode code points c satisfying f(c) removed.
export function trim_right_func(s: string, f: (character) -> boolean) -> string {
    let mutable i = last_index_func_inner(s, f, false)
    if i >= 0 {
        let (_, wid) = utf8::decode_rune_in_string(s[i..])
        i += wid
    } else {
        i += 1
    }
    return s[0..<i]
}

// trim_func returns a slice of the string s with all leading
// and trailing Unicode code points c satisfying f(c) removed.
export function trim_func(s: string, f: (character) -> boolean) -> string {
    return trim_right_func(trim_left_func(s, f), f)
}

// index_func returns the index into s of the first Unicode
// code point satisfying f(c), or -1 if none do.
export function index_func(s: string, f: (character) -> boolean) -> integer {
    return index_func_inner(s, f, true)
}

// last_index_func returns the index into s of the last
// Unicode code point satisfying f(c), or -1 if none do.
export function last_index_func(s: string, f: (character) -> boolean) -> integer {
    return last_index_func_inner(s, f, true)
}

// index_func_inner is the same as IndexFunc except that if
// truth==false, the sense of the predicate function is
// inverted.
function index_func_inner(s: string, f: (character) -> boolean, truth: boolean) -> integer {
    for (i, r) in s {
        if f(r) == truth {
            return i
        }
    }
    return -1
}

// last_index_func_inner is the same as LastIndexFunc except that if
// truth==false, the sense of the predicate function is
// inverted.
function last_index_func_inner(s: string, f: (character) -> boolean, truth: boolean) -> integer {
    {
        let mutable i = s.length()
        while i > 0 {
            let (r, size) = utf8::decode_last_rune_in_string(s[0..<i])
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

// should_use_ascii_set returns whether to use the lookup table optimization.
// The threshold of 8 bytes balances initialization cost against per-byte
// search cost, performing well across all charset sizes.
// More complex heuristics (e.g., different thresholds per charset size)
// add branching overhead that eats away any theoretical improvements.
function should_use_ascii_set(buf_len: integer) -> boolean {
    return buf_len > 8
}

// trim returns a slice of the string s with all leading and
// trailing Unicode code points contained in cutset removed.
export function trim(s: string, cutset: string) -> string {
    if s == "" or cutset == "" {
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

// trim_left returns a slice of the string s with all leading
// Unicode code points contained in cutset removed.
// To remove a prefix, use `trim_prefix` instead.
export function trim_left(s: string, cutset: string) -> string {
    if s == "" or cutset == "" {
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

function trim_left_byte(mutable s: string, c: byte) -> string {
    while s.length() > 0 and s[0] == c {
        s = s[1..]
    }
    return s
}

function trim_left_ascii(mutable s: string, mutable as: &AsciiSet) -> string {
    while s.length() > 0 {
        if not as.contains(s[0]) {
            break
        }
        s = s[1..]
    }
    return s
}

function trim_left_unicode(mutable s: string, cutset: string) -> string {
    while s.length() > 0 {
        let (r, n) = utf8::decode_rune_in_string(s)
        if not contains_rune(cutset, r) {
            break
        }
        s = s[n..]
    }
    return s
}

// trim_right returns a slice of the string s, with all trailing
// Unicode code points contained in cutset removed.
// To remove a suffix, use `trim_suffix` instead.
export function trim_right(s: string, cutset: string) -> string {
    if s == "" or cutset == "" {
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

function trim_right_byte(mutable s: string, c: byte) -> string {
    while s.length() > 0 and s[s.length() - 1] == c {
        s = s[..<s.length() - 1]
    }
    return s
}

function trim_right_ascii(mutable s: string, mutable as: &AsciiSet) -> string {
    while s.length() > 0 {
        if not as.contains(s[s.length() - 1]) {
            break
        }
        s = s[..<s.length() - 1]
    }
    return s
}

function trim_right_unicode(mutable s: string, cutset: string) -> string {
    while s.length() > 0 {
        let mutable r = s[s.length() - 1] as character
        let mutable n = 1
        if r >= utf8::RUNE_SELF {
            (r, n) = utf8::decode_last_rune_in_string(s)
        }
        if not contains_rune(cutset, r) {
            break
        }
        s = s[..<s.length() - n]
    }
    return s
}

// trim_space returns a slice (substring) of the string s,
// with all leading and trailing white space removed,
// as defined by Unicode.
export function trim_space(mutable s: string) -> string {
    for (lo, c) in s as [byte] {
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
                    return trim_right_func(s[..<hi + 1], unicode::is_space)
                }
                if ascii_space[c] == 0 {
                    return s[..<hi + 1]
                }
                hi -= 1
            }
        }
    }
    return ""
}

// trim_prefix returns s without the provided leading prefix string.
// If s doesn't start with prefix, s is returned unchanged.
export function trim_prefix(s: string, prefix: string) -> string {
    return stringslite::trim_prefix(s, prefix)
}

// trim_suffix returns s without the provided trailing suffix string.
// If s doesn't end with suffix, s is returned unchanged.
export function trim_suffix(s: string, suffix: string) -> string {
    return stringslite::trim_suffix(s, suffix)
}

// replace returns a copy of the string s with the first n
// non-overlapping instances of old replaced by new.
// If old is empty, it matches at the beginning of the string
// and after each UTF-8 sequence, yielding up to k+1 replacements
// for a k-character string.
// If n < 0, there is no limit on the number of replacements.
export function replace(s: string, old: string, new: string, mutable n: integer) -> string {
    if old == new or n == 0 {
        return s
    }
    {
        let m = count(s, old)
        if m == 0 {
            return s
        } else if n < 0 or m < n {
            n = m
        }
    }
    let mutable b = Builder {}
    b.grow(s.length() + n * (new.length() - old.length()))
    let mutable start = 0
    if old.length() > 0 {
        for _ in 0..<n {
            let j = start + index(s[start..], old)
            b.write_string(s[start..<j])
            b.write_string(new)
            start = j + old.length()
        }
    } else {
        b.write_string(new)
        for _ in 0..<n - 1 {
            let (_, wid) = utf8::decode_rune_in_string(s[start..])
            let j = start + wid
            b.write_string(s[start..<j])
            b.write_string(new)
            start = j
        }
    }
    b.write_string(s[start..])
    return b.string()
}

// replace_all returns a copy of the string s with all
// non-overlapping instances of old replaced by new.
// If old is empty, it matches at the beginning of the string
// and after each UTF-8 sequence, yielding up to k+1 replacements
// for a k-character string.
export function replace_all(s: string, old: string, new: string) -> string {
    return replace(s, old, new, -1)
}

// equal_fold reports whether s and t, interpreted as UTF-8 strings,
// are equal under simple Unicode case-folding, which is a more general
// form of case-insensitivity.
export function equal_fold(mutable s: string, mutable t: string) -> boolean {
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
    for sr in s {
        if t.length() == 0 {
            return false
        }
        let (mutable tr, size) = utf8::decode_rune_in_string(t)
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
    return t.length() == 0
}

// index returns the index of the first instance of substr in s, or -1 if substr is not present in s.
export function index(s: string, substr: string) -> integer {
    return stringslite::index(s, substr)
}

// cut slices s around the first instance of sep,
// returning the text before and after sep.
// The found result reports whether sep appears in s.
// If sep does not appear in s, cut returns s, "", false.
export function cut(s: string, sep: string) -> (string, string, boolean) {
    return stringslite::cut(s, sep)
}

// cut_prefix returns s without the provided leading prefix string
// and reports whether it found the prefix.
// If s doesn't start with prefix, CutPrefix returns s, false.
// If prefix is the empty string, CutPrefix returns s, true.
export function cut_prefix(s: string, prefix: string) -> (string, boolean) {
    return stringslite::cut_prefix(s, prefix)
}

// cut_suffix returns s without the provided ending suffix string
// and reports whether it found the suffix.
// If s doesn't end with suffix, CutSuffix returns s, false.
// If suffix is the empty string, CutSuffix returns s, true.
export function cut_suffix(s: string, suffix: string) -> (string, boolean) {
    return stringslite::cut_suffix(s, suffix)
}

// cut_last slices s around the last instance of sep,
// returning the text before and after sep.
// The found result reports whether sep appears in s.
// If sep does not appear in s, CutLast returns s, "", false.
export function cut_last(s: string, sep: string) -> (string, string, boolean) {
    {
        let i = last_index(s, sep)
        if i >= 0 {
            return (s[..<i], s[i + sep.length()..], true)
        }
    }
    return (s, "", false)
}
