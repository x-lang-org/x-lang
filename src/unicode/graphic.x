// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/graphic.go
module unicode

const P_C = 1

const P_P = 2

const P_N = 4

const P_S = 8

const P_Z = 16

const P_LU = 32

const P_LL = 64

const PP = 128

const PG = PP | P_Z

const P_LO = P_LL | P_LU

const P_LMASK = P_LO

// graphic_ranges defines the set of graphic characters according to Unicode.
export let graphic_ranges: [&RangeTable] = [l, m, n, p, s, zs]

// print_ranges defines the set of printable characters according to Go.
// ASCII space, U+0020, is handled separately.
export let print_ranges: [&RangeTable] = [l, m, n, p, s]

// is_graphic reports whether the character is defined as a Graphic by Unicode.
// Such characters include letters, marks, numbers, punctuation, symbols, and
// spaces, from categories `l`, `m`, `n`, `p`, `s`, `zs`.
export function is_graphic(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & PG != 0
    }
    return in(r, graphic_ranges...)
}

// is_print reports whether the character is defined as printable by Go. Such
// characters include letters, marks, numbers, punctuation, symbols, and the
// ASCII space character, from categories `l`, `m`, `n`, `p`, `s` and the ASCII space
// character. This categorization is the same as `is_graphic` except that the
// only spacing character is ASCII space, U+0020.
export function is_print(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & PP != 0
    }
    return in(r, print_ranges...)
}

// is_one_of reports whether the character is a member of one of the ranges.
// The function "In" provides a nicer signature and should be used in preference to IsOneOf.
export function is_one_of(ranges: [&RangeTable], r: character) -> boolean {
    for inside in ranges {
        if is(inside, r) {
            return true
        }
    }
    return false
}

// in reports whether the character is a member of one of the ranges.
export function in(r: character, ranges: [&RangeTable]...) -> boolean {
    for inside in ranges {
        if is(inside, r) {
            return true
        }
    }
    return false
}

// is_control reports whether the character is a control character.
// The `c` (`other`) Unicode category includes more code points
// such as surrogates; use [Is](C, r) to test for them.
export function is_control(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_C != 0
    }
    return false
}

// is_letter reports whether the character is a letter (category `l`).
export function is_letter(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_LMASK != 0
    }
    return is_excluding_latin(letter, r)
}

// is_mark reports whether the character is a mark character (category `m`).
export function is_mark(r: character) -> boolean {
    return is_excluding_latin(mark, r)
}

// is_number reports whether the character is a number (category `n`).
export function is_number(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_N != 0
    }
    return is_excluding_latin(number, r)
}

// is_punct reports whether the character is a Unicode punctuation character
// (category `p`).
export function is_punct(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_P != 0
    }
    return is(punct, r)
}

// is_space reports whether the character is a space character as defined
// by Unicode's White Space property; in the Latin-1 space
// this is
// '\t', '\n', '\v', '\f', '\r', ' ', U+0085 (NEL), U+00A0 (NBSP).
// Other definitions of spacing characters are set by category
// Z and property `pattern_white_space`.
export function is_space(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        when r is {
            '\t' | '\n' | '\v' | '\f' | '\r' | ' ' | 0x85 | 0xA0 => {
                return true
            }
        }
        return false
    }
    return is_excluding_latin(white_space, r)
}

// is_symbol reports whether the character is a symbolic character.
export function is_symbol(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_S != 0
    }
    return is_excluding_latin(symbol, r)
}
