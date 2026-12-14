// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package utf8 implements functions and constants to support text encoded in
// UTF-8. It includes functions to translate between runes and UTF-8 byte sequences.
// See https://en.wikipedia.org/wiki/UTF-8

// Translated from go1.27.5 src/unicode/utf8/utf8.go
module utf8

export const RUNE_ERROR = '\uFFFD'

export const RUNE_SELF = 0x80

export const MAX_RUNE = '\U0010FFFF'

export const UTF_MAX = 4

const SURROGATE_MIN = 0xD800

const SURROGATE_MAX = 0xDFFF

const T1 = 0b00000000

const TX = 0b10000000

const T2 = 0b11000000

const T3 = 0b11100000

const T4 = 0b11110000

const T5 = 0b11111000

const MASKX = 0b00111111

const MASK2 = 0b00011111

const MASK3 = 0b00001111

const MASK4 = 0b00000111

const RUNE1_MAX = (1 << 7) - 1

const RUNE2_MAX = (1 << 11) - 1

const RUNE3_MAX = (1 << 16) - 1

// The default lowest and highest continuation byte.
const LOCB = 0b10000000

const HICB = 0b10111111

// These names of these constants are chosen to give nice alignment in the
// table below. The first nibble is an index into acceptRanges or F for
// special one-byte cases. The second nibble is the Rune length or the
// Status for the special one-byte case.
const XX = 0xF1

const AS = 0xF0

const S1 = 0x02

const S2 = 0x13

const S3 = 0x03

const S4 = 0x23

const S5 = 0x34

const S6 = 0x04

const S7 = 0x44

const RUNE_ERROR_BYTE0 = T3 | (RUNE_ERROR >> 12)

const RUNE_ERROR_BYTE1 = TX | ((RUNE_ERROR >> 6) & MASKX)

const RUNE_ERROR_BYTE2 = TX | (RUNE_ERROR & MASKX)

// first is information about the first byte in a UTF-8 sequence.
let first: [uint8; 256] = [
    AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS,
    AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS,
    AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS,
    AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS,
    AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS,
    AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, AS, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX,
    XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX,
    XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, XX,
    XX, XX, XX, XX, XX, XX, XX, XX, XX, XX, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1,
    S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S1, S2, S3, S3, S3, S3, S3,
    S3, S3, S3, S3, S3, S3, S3, S4, S3, S3, S5, S6, S6, S6, S7, XX, XX, XX, XX, XX, XX, XX, XX,
    XX, XX, XX
]

// AcceptRange gives the range of valid values for the second byte in a UTF-8
// sequence.
struct AcceptRange {
    lo: uint8,
    hi: uint8,
}

// accept_ranges has size 16 to avoid bounds checks in the code that uses it.
let accept_ranges: [AcceptRange; 16] = [
    AcceptRange { lo: LOCB, hi: HICB }, AcceptRange { lo: 0xA0, hi: HICB },
    AcceptRange { lo: LOCB, hi: 0x9F }, AcceptRange { lo: 0x90, hi: HICB },
    AcceptRange { lo: LOCB, hi: 0x8F }, AcceptRange {}, AcceptRange {}, AcceptRange {},
    AcceptRange {}, AcceptRange {}, AcceptRange {}, AcceptRange {}, AcceptRange {},
    AcceptRange {}, AcceptRange {}, AcceptRange {}
]

// full_rune reports whether the bytes in p begin with a full UTF-8 encoding of a character.
// An invalid encoding is considered a full Rune since it will convert as a width-1 error character.
export function full_rune(p: [byte]) -> boolean {
    let n = p.length()
    if n == 0 {
        return false
    }
    let x = first[p[0]]
    if n >= (x & 7) as integer {
        return true
    }
    let accept = accept_ranges[x >> 4]
    if n > 1 and (p[1] < accept.lo or accept.hi < p[1]) {
        return true
    } else if n > 2 and (p[2] < LOCB or HICB < p[2]) {
        return true
    }
    return false
}

// full_rune_in_string is like FullRune but its input is a string.
export function full_rune_in_string(s: string) -> boolean {
    let n = s.length()
    if n == 0 {
        return false
    }
    let x = first[s[0]]
    if n >= (x & 7) as integer {
        return true
    }
    let accept = accept_ranges[x >> 4]
    if n > 1 and (s[1] < accept.lo or accept.hi < s[1]) {
        return true
    } else if n > 2 and (s[2] < LOCB or HICB < s[2]) {
        return true
    }
    return false
}

// decode_rune unpacks the first UTF-8 encoding in p and returns the character and
// its width in bytes. If p is empty it returns (`RUNE_ERROR`, 0). Otherwise, if
// the encoding is invalid, it returns (RuneError, 1). Both are impossible
// results for correct, non-empty UTF-8.
// An encoding is invalid if it is incorrect UTF-8, encodes a character that is
// out of range, or is not the shortest possible UTF-8 encoding for the
// value. No other validation is performed.
export function decode_rune(p: [byte]) -> (character, integer) {
    let mutable r: character = '\0'
    let mutable size: integer = 0
    for b in p {
        if b < RUNE_SELF {
            return (b as character, 1)
        }
        break
    }
    (r, size) = decode_rune_slow(p)
    return (r, size)
}

function decode_rune_slow(p: [byte]) -> (character, integer) {
    let n = p.length()
    if n < 1 {
        return (RUNE_ERROR, 0)
    }
    let p0 = p[0]
    let x = first[p0]
    if x >= AS {
        let mask = ((x as character) << 31) >> 31
        return (((p[0] as character) & ~mask) | (RUNE_ERROR & mask), 1)
    }
    let sz = (x & 7) as integer
    let accept = accept_ranges[x >> 4]
    if n < sz {
        return (RUNE_ERROR, 1)
    }
    let b1 = p[1]
    if b1 < accept.lo or accept.hi < b1 {
        return (RUNE_ERROR, 1)
    }
    if sz <= 2 {
        return ((((p0 & MASK2) as character) << 6) | ((b1 & MASKX) as character), 2)
    }
    let b2 = p[2]
    if b2 < LOCB or HICB < b2 {
        return (RUNE_ERROR, 1)
    }
    if sz <= 3 {
        return ((((p0 & MASK3) as character) << 12) | (((b1 & MASKX) as character) << 6) | ((b2 & MASKX) as character), 3)
    }
    let b3 = p[3]
    if b3 < LOCB or HICB < b3 {
        return (RUNE_ERROR, 1)
    }
    return ((((p0 & MASK4) as character) << 18) | (((b1 & MASKX) as character) << 12) | (((b2 & MASKX) as character) << 6) | ((b3 & MASKX) as character), 4)
}

// decode_rune_in_string is like `decode_rune` but its input is a string. If s is
// empty it returns (`RUNE_ERROR`, 0). Otherwise, if the encoding is invalid, it
// returns (RuneError, 1). Both are impossible results for correct, non-empty
// UTF-8.
// An encoding is invalid if it is incorrect UTF-8, encodes a character that is
// out of range, or is not the shortest possible UTF-8 encoding for the
// value. No other validation is performed.
export function decode_rune_in_string(s: string) -> (character, integer) {
    let mutable r: character = '\0'
    let mutable size: integer = 0
    if s != "" and s[0] < RUNE_SELF {
        return (s[0] as character, 1)
    } else {
        (r, size) = decode_rune_in_string_slow(s)
    }
    return (r, size)
}

function decode_rune_in_string_slow(s: string) -> (character, integer) {
    let n = s.length()
    if n < 1 {
        return (RUNE_ERROR, 0)
    }
    let s0 = s[0]
    let x = first[s0]
    if x >= AS {
        let mask = ((x as character) << 31) >> 31
        return (((s[0] as character) & ~mask) | (RUNE_ERROR & mask), 1)
    }
    let sz = (x & 7) as integer
    let accept = accept_ranges[x >> 4]
    if n < sz {
        return (RUNE_ERROR, 1)
    }
    let s1 = s[1]
    if s1 < accept.lo or accept.hi < s1 {
        return (RUNE_ERROR, 1)
    }
    if sz <= 2 {
        return ((((s0 & MASK2) as character) << 6) | ((s1 & MASKX) as character), 2)
    }
    let s2 = s[2]
    if s2 < LOCB or HICB < s2 {
        return (RUNE_ERROR, 1)
    }
    if sz <= 3 {
        return ((((s0 & MASK3) as character) << 12) | (((s1 & MASKX) as character) << 6) | ((s2 & MASKX) as character), 3)
    }
    let s3 = s[3]
    if s3 < LOCB or HICB < s3 {
        return (RUNE_ERROR, 1)
    }
    return ((((s0 & MASK4) as character) << 18) | (((s1 & MASKX) as character) << 12) | (((s2 & MASKX) as character) << 6) | ((s3 & MASKX) as character), 4)
}

// decode_last_rune unpacks the last UTF-8 encoding in p and returns the character and
// its width in bytes. If p is empty it returns (`RUNE_ERROR`, 0). Otherwise, if
// the encoding is invalid, it returns (RuneError, 1). Both are impossible
// results for correct, non-empty UTF-8.
// An encoding is invalid if it is incorrect UTF-8, encodes a character that is
// out of range, or is not the shortest possible UTF-8 encoding for the
// value. No other validation is performed.
export function decode_last_rune(p: [byte]) -> (character, integer) {
    let mutable r: character = '\0'
    let mutable size: integer = 0
    let end = p.length()
    if end == 0 {
        return (RUNE_ERROR, 0)
    }
    let mutable start = end - 1
    r = p[start] as character
    if r < RUNE_SELF {
        return (r, 1)
    }
    let lim = max(end - UTF_MAX, 0)
    {
        start -= 1
        while start >= lim {
            if rune_start(p[start]) {
                break
            }
            start -= 1
        }
    }
    if start < 0 {
        start = 0
    }
    (r, size) = decode_rune(p[start..<end])
    if start + size != end {
        return (RUNE_ERROR, 1)
    }
    return (r, size)
}

// decode_last_rune_in_string is like `decode_last_rune` but its input is a string. If
// s is empty it returns (`RUNE_ERROR`, 0). Otherwise, if the encoding is invalid,
// it returns (RuneError, 1). Both are impossible results for correct,
// non-empty UTF-8.
// An encoding is invalid if it is incorrect UTF-8, encodes a character that is
// out of range, or is not the shortest possible UTF-8 encoding for the
// value. No other validation is performed.
export function decode_last_rune_in_string(s: string) -> (character, integer) {
    let mutable r: character = '\0'
    let mutable size: integer = 0
    let end = s.length()
    if end == 0 {
        return (RUNE_ERROR, 0)
    }
    let mutable start = end - 1
    r = s[start] as character
    if r < RUNE_SELF {
        return (r, 1)
    }
    let lim = max(end - UTF_MAX, 0)
    {
        start -= 1
        while start >= lim {
            if rune_start(s[start]) {
                break
            }
            start -= 1
        }
    }
    if start < 0 {
        start = 0
    }
    (r, size) = decode_rune_in_string(s[start..<end])
    if start + size != end {
        return (RUNE_ERROR, 1)
    }
    return (r, size)
}

// rune_len returns the number of bytes in the UTF-8 encoding of the character.
// It returns -1 if the character is not a valid value to encode in UTF-8.
export function rune_len(r: character) -> integer {
    when {
        r < 0 => {
            return -1
        }
        r <= RUNE1_MAX => {
            return 1
        }
        r <= RUNE2_MAX => {
            return 2
        }
        SURROGATE_MIN <= r and r <= SURROGATE_MAX => {
            return -1
        }
        r <= RUNE3_MAX => {
            return 3
        }
        r <= MAX_RUNE => {
            return 4
        }
    }
    return -1
}

// encode_rune writes into p (which must be large enough) the UTF-8 encoding of the character.
// If the character is out of range, it writes the encoding of `RUNE_ERROR`.
// It returns the number of bytes written.
export function encode_rune(mutable p: [byte], r: character) -> integer {
    if r as uint32 <= RUNE1_MAX {
        p[0] = r as byte
        return 1
    }
    return encode_rune_non_ascii(p, r)
}

function encode_rune_non_ascii(mutable p: [byte], r: character) -> integer {
    {
        let i = r as uint32
        when {
            i <= RUNE2_MAX => {
                _ = p[1]
                p[0] = T2 | ((r >> 6) as byte)
                p[1] = TX | ((r as byte) & MASKX)
                return 2
            }
            i < SURROGATE_MIN | SURROGATE_MAX < i and i <= RUNE3_MAX => {
                _ = p[2]
                p[0] = T3 | ((r >> 12) as byte)
                p[1] = TX | (((r >> 6) as byte) & MASKX)
                p[2] = TX | ((r as byte) & MASKX)
                return 3
            }
            i > RUNE3_MAX and i <= MAX_RUNE => {
                _ = p[3]
                p[0] = T4 | ((r >> 18) as byte)
                p[1] = TX | (((r >> 12) as byte) & MASKX)
                p[2] = TX | (((r >> 6) as byte) & MASKX)
                p[3] = TX | ((r as byte) & MASKX)
                return 4
            }
            _ => {
                _ = p[2]
                p[0] = RUNE_ERROR_BYTE0
                p[1] = RUNE_ERROR_BYTE1
                p[2] = RUNE_ERROR_BYTE2
                return 3
            }
        }
    }
}

// append_rune appends the UTF-8 encoding of r to the end of p and
// returns the extended buffer. If the character is out of range,
// it appends the encoding of `RUNE_ERROR`.
export function append_rune(p: [byte], r: character) -> [byte] {
    if r as uint32 <= RUNE1_MAX {
        return p.appending(r as byte)
    }
    return append_rune_non_ascii(p, r)
}

function append_rune_non_ascii(p: [byte], r: character) -> [byte] {
    {
        let i = r as uint32
        when {
            i <= RUNE2_MAX => {
                return p.appending_all([T2 | ((r >> 6) as byte), TX | ((r as byte) & MASKX)])
            }
            i < SURROGATE_MIN | SURROGATE_MAX < i and i <= RUNE3_MAX => {
                return p.appending_all([T3 | ((r >> 12) as byte), TX | (((r >> 6) as byte) & MASKX), TX | ((r as byte) & MASKX)])
            }
            i > RUNE3_MAX and i <= MAX_RUNE => {
                return p.appending_all([T4 | ((r >> 18) as byte), TX | (((r >> 12) as byte) & MASKX), TX | (((r >> 6) as byte) & MASKX), TX | ((r as byte) & MASKX)])
            }
            _ => {
                return p.appending_all([RUNE_ERROR_BYTE0, RUNE_ERROR_BYTE1, RUNE_ERROR_BYTE2])
            }
        }
    }
}

// rune_count returns the number of characters in p. Erroneous and short
// encodings are treated as single characters of width 1 byte.
export function rune_count(p: [byte]) -> integer {
    let np = p.length()
    let mutable n: integer = 0
    while n < np {
        {
            let c = p[n]
            if c >= RUNE_SELF {
                return n + rune_count_in_string(p[n..] as string)
            }
        }
        n += 1
    }
    return n
}

// rune_count_in_string is like `rune_count` but its input is a string.
export function rune_count_in_string(s: string) -> integer {
    let mutable n: integer = 0
    for _ in s {
        n += 1
    }
    return n
}

// rune_start reports whether the byte could be the first byte of an encoded,
// possibly invalid character. Second and subsequent bytes always have the top two
// bits set to 10.
export function rune_start(b: byte) -> boolean {
    return b & 0xC0 != 0x80
}

const PTR_SIZE = 4 << (~(0 as uintptr) >> 63)

const HI_BITS = 0x8080808080808080 >> (64 - 8 * PTR_SIZE)

function word<T: string | [byte]>(s: T) -> uintptr {
    if PTR_SIZE == 4 {
        return (s[0] as uintptr) | ((s[1] as uintptr) << 8) | ((s[2] as uintptr) << 16) | ((s[3] as uintptr) << 24)
    }
    return ((s[0] as uint64) | ((s[1] as uint64) << 8) | ((s[2] as uint64) << 16) | ((s[3] as uint64) << 24) | ((s[4] as uint64) << 32) | ((s[5] as uint64) << 40) | ((s[6] as uint64) << 48) | ((s[7] as uint64) << 56)) as uintptr
}

// valid reports whether p consists entirely of valid UTF-8-encoded characters.
export function valid(mutable p: [byte]) -> boolean {
    p = p[..<p.length()].clip()
    while p.length() > 0 {
        let p0 = p[0]
        if p0 < RUNE_SELF {
            p = p[1..]
            if p.length() > PTR_SIZE and word(p) & HI_BITS == 0 {
                p = p[PTR_SIZE..]
                if p.length() > 2 * PTR_SIZE and (word(p) | word(p[PTR_SIZE..])) & HI_BITS == 0 {
                    p = p[2 * PTR_SIZE..]
                    while p.length() > 4 * PTR_SIZE and (word(p) | word(p[PTR_SIZE..]) | (word(p[2 * PTR_SIZE..]) | word(p[3 * PTR_SIZE..]))) & HI_BITS == 0 {
                        p = p[4 * PTR_SIZE..]
                    }
                }
            }
            continue
        }
        let x = first[p0]
        let size = (x & 7) as integer
        let accept = accept_ranges[x >> 4]
        when size is {
            2 => {
                if p.length() < 2 or p[1] < accept.lo or accept.hi < p[1] {
                    return false
                }
                p = p[2..]
            }
            3 => {
                if p.length() < 3 or p[1] < accept.lo or accept.hi < p[1] or p[2] < LOCB or HICB < p[2] {
                    return false
                }
                p = p[3..]
            }
            4 => {
                if p.length() < 4 or p[1] < accept.lo or accept.hi < p[1] or p[2] < LOCB or HICB < p[2] or p[3] < LOCB or HICB < p[3] {
                    return false
                }
                p = p[4..]
            }
            _ => {
                return false
            }
        }
    }
    return true
}

// valid_string reports whether s consists entirely of valid UTF-8-encoded characters.
export function valid_string(mutable s: string) -> boolean {
    while s.length() > 0 {
        let s0 = s[0]
        if s0 < RUNE_SELF {
            s = s[1..]
            if s.length() > PTR_SIZE and word(s) & HI_BITS == 0 {
                s = s[PTR_SIZE..]
                if s.length() > 2 * PTR_SIZE and (word(s) | word(s[PTR_SIZE..])) & HI_BITS == 0 {
                    s = s[2 * PTR_SIZE..]
                    while s.length() > 4 * PTR_SIZE and (word(s) | word(s[PTR_SIZE..]) | (word(s[2 * PTR_SIZE..]) | word(s[3 * PTR_SIZE..]))) & HI_BITS == 0 {
                        s = s[4 * PTR_SIZE..]
                    }
                }
            }
            continue
        }
        let x = first[s0]
        let size = (x & 7) as integer
        let accept = accept_ranges[x >> 4]
        when size is {
            2 => {
                if s.length() < 2 or s[1] < accept.lo or accept.hi < s[1] {
                    return false
                }
                s = s[2..]
            }
            3 => {
                if s.length() < 3 or s[1] < accept.lo or accept.hi < s[1] or s[2] < LOCB or HICB < s[2] {
                    return false
                }
                s = s[3..]
            }
            4 => {
                if s.length() < 4 or s[1] < accept.lo or accept.hi < s[1] or s[2] < LOCB or HICB < s[2] or s[3] < LOCB or HICB < s[3] {
                    return false
                }
                s = s[4..]
            }
            _ => {
                return false
            }
        }
    }
    return true
}

// valid_rune reports whether r can be legally encoded as UTF-8.
// Code points that are out of range or a surrogate half are illegal.
export function valid_rune(r: character) -> boolean {
    when {
        0 <= r and r < SURROGATE_MIN => {
            return true
        }
        SURROGATE_MAX < r and r <= MAX_RUNE => {
            return true
        }
    }
    return false
}
