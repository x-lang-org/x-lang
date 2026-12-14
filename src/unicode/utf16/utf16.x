// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package utf16 implements encoding and decoding of UTF-16 sequences.

// Translated from go1.27.5 src/unicode/utf16/utf16.go
module utf16

const REPLACEMENT_CHAR = '\uFFFD'

const MAX_RUNE = '\U0010FFFF'

// 0xd800-0xdc00 encodes the high 10 bits of a pair.
// 0xdc00-0xe000 encodes the low 10 bits of a pair.
// the value is those 20 bits plus 0x10000.
const SURR1 = 0xd800

const SURR2 = 0xdc00

const SURR3 = 0xe000

const SURR_SELF = 0x10000

// is_surrogate reports whether the specified Unicode code point
// can appear in a surrogate pair.
export function is_surrogate(r: character) -> boolean {
    return SURR1 <= r and r < SURR3
}

// decode_rune returns the UTF-16 decoding of a surrogate pair.
// If the pair is not a valid UTF-16 surrogate pair, DecodeRune returns
// the Unicode replacement code point U+FFFD.
export function decode_rune(r1: character, r2: character) -> character {
    if SURR1 <= r1 and r1 < SURR2 and SURR2 <= r2 and r2 < SURR3 {
        return (((r1 - SURR1) << 10) | (r2 - SURR2)) + SURR_SELF
    }
    return REPLACEMENT_CHAR
}

// encode_rune returns the UTF-16 surrogate pair r1, r2 for the given character.
// If the character is not a valid Unicode code point or does not need encoding,
// EncodeRune returns U+FFFD, U+FFFD.
export function encode_rune(mutable r: character) -> (character, character) {
    if r < SURR_SELF or r > MAX_RUNE {
        return (REPLACEMENT_CHAR, REPLACEMENT_CHAR)
    }
    r -= SURR_SELF
    return (SURR1 + ((r >> 10) & 0x3ff), SURR2 + (r & 0x3ff))
}

// rune_len returns the number of 16-bit words in the UTF-16 encoding of the character.
// It returns -1 if the character is not a valid value to encode in UTF-16.
export function rune_len(r: character) -> integer {
    when {
        0 <= r and r < SURR1 | SURR3 <= r and r < SURR_SELF => {
            return 1
        }
        SURR_SELF <= r and r <= MAX_RUNE => {
            return 2
        }
        _ => {
            return -1
        }
    }
}

// encode returns the UTF-16 encoding of the Unicode code point sequence s.
export function encode(s: [character]) -> [uint16] {
    let mutable n = s.length()
    for v in s {
        if v >= SURR_SELF {
            n += 1
        }
    }
    let mutable a = ([uint16])::with_length(n)
    n = 0
    for v in s {
        when rune_len(v) is {
            1 => {
                a[n] = v as uint16
                n += 1
            }
            2 => {
                let (r1, r2) = encode_rune(v)
                a[n] = r1 as uint16
                a[n + 1] = r2 as uint16
                n += 2
            }
            _ => {
                a[n] = REPLACEMENT_CHAR as uint16
                n += 1
            }
        }
    }
    return a[..<n]
}

// append_rune appends the UTF-16 encoding of the Unicode code point r
// to the end of p and returns the extended buffer. If the character is not
// a valid Unicode code point, it appends the encoding of U+FFFD.
export function append_rune(a: [uint16], r: character) -> [uint16] {
    when {
        0 <= r and r < SURR1 | SURR3 <= r and r < SURR_SELF => {
            return a.appending(r as uint16)
        }
        SURR_SELF <= r and r <= MAX_RUNE => {
            let (r1, r2) = encode_rune(r)
            return a.appending_all([r1 as uint16, r2 as uint16])
        }
    }
    return a.appending(REPLACEMENT_CHAR)
}

// decode returns the Unicode code point sequence represented
// by the UTF-16 encoding s.
export function decode(s: [uint16]) -> [character] {
    let buf = ([character])::with_capacity(64)
    return decode_inner(s, buf)
}

// decode_inner appends to buf the Unicode code point sequence represented
// by the UTF-16 encoding s and return the extended buffer.
function decode_inner(s: [uint16], mutable buf: [character]) -> [character] {
    {
        let mutable i = 0
        while i < s.length() {
            let mutable ar: character = '\0'
            {
                let r = s[i]
                when {
                    r < SURR1 | SURR3 <= r => {
                        ar = r as character
                    }
                    SURR1 <= r and r < SURR2 and i + 1 < s.length() and SURR2 <= s[i + 1] and s[i + 1] < SURR3 => {
                        ar = decode_rune(r as character, s[i + 1] as character)
                        i += 1
                    }
                    _ => {
                        ar = REPLACEMENT_CHAR
                    }
                }
            }
            buf = buf.appending(ar)
            i += 1
        }
    }
    return buf
}
