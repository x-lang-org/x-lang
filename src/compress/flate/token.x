// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/token.go
module flate

import math

// Token is a compound value:
// bits 0-16  xoffset = offset - MIN_OFFSET_SIZE, or literal - 16 bits
// bits 16-22 offset code - 5 bits
// bits 22-30 xlength = length - MIN_MATCH_LENGTH - 8 bits
// bits 30-32 type, 0 = literal  1=EOF  2=Match   3=Unused - 2 bits
const LENGTH_SHIFT = 22

const OFFSET_MASK = (1 << LENGTH_SHIFT) - 1

const TYPE_MASK = 3 << 30

const MATCH_TYPE = 1 << 30

const MATCH_OFFSET_ONLY_MASK = 0xffff

// The length code for length X (MIN_MATCH_LENGTH <= X <= MAX_MATCH_LENGTH)
// is lengthCodes[length - MIN_MATCH_LENGTH]
let length_codes: [uint8; 256] = [
    0, 1, 2, 3, 4, 5, 6, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 12, 12, 13, 13, 13, 13, 14, 14,
    14, 14, 15, 15, 15, 15, 16, 16, 16, 16, 16, 16, 16, 16, 17, 17, 17, 17, 17, 17, 17, 17, 18,
    18, 18, 18, 18, 18, 18, 18, 19, 19, 19, 19, 19, 19, 19, 19, 20, 20, 20, 20, 20, 20, 20, 20,
    20, 20, 20, 20, 20, 20, 20, 20, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21, 21,
    21, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 23, 23, 23, 23, 23, 23,
    23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24,
    24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 25, 25, 25, 25,
    25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25,
    25, 25, 25, 25, 25, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26,
    26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 27, 27, 27, 27, 27, 27, 27, 27, 27,
    27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 28
]

// length_codes1 is length codes, but starting at 1.
let length_codes1: [uint8; 256] = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 13, 13, 14, 14, 14, 14, 15,
    15, 15, 15, 16, 16, 16, 16, 17, 17, 17, 17, 17, 17, 17, 17, 18, 18, 18, 18, 18, 18, 18, 18,
    19, 19, 19, 19, 19, 19, 19, 19, 20, 20, 20, 20, 20, 20, 20, 20, 21, 21, 21, 21, 21, 21, 21,
    21, 21, 21, 21, 21, 21, 21, 21, 21, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22,
    22, 22, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 24, 24, 24, 24, 24,
    24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25,
    25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 26, 26, 26,
    26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26,
    26, 26, 26, 26, 26, 26, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27,
    27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 28, 28, 28, 28, 28, 28, 28, 28,
    28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
    29
]

let offset_codes: [uint32; 256] = [
    0, 1, 2, 3, 4, 4, 5, 5, 6, 6, 6, 6, 7, 7, 7, 7, 8, 8, 8, 8, 8, 8, 8, 8, 9, 9, 9, 9, 9, 9,
    9, 9, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 11, 11, 11, 11, 11,
    11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12,
    12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12, 13, 13, 13,
    13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13, 13,
    13, 13, 13, 13, 13, 13, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14,
    14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14,
    14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14,
    14, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15,
    15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15,
    15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15
]

// offset_codes14 are offsetCodes, but with 14 added.
let offset_codes14: [uint32; 256] = [
    14, 15, 16, 17, 18, 18, 19, 19, 20, 20, 20, 20, 21, 21, 21, 21, 22, 22, 22, 22, 22, 22, 22,
    22, 23, 23, 23, 23, 23, 23, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24,
    24, 24, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 26, 26, 26, 26, 26,
    26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26, 26,
    26, 26, 26, 26, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27,
    27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 27, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
    28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
    28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
    28, 28, 28, 28, 28, 28, 28, 28, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29,
    29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29,
    29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29, 29,
    29, 29, 29
]

// A token is a token that will be written to output stream.
// It is either a literal or a match with offset and length.
type Token = uint32

// Tokens are compound values as described above.
// Histograms are created as tokens are added.
// A full block is allocated.
struct Tokens {
    extra_hist: [uint16; 32],
    off_hist: [uint16; 32],
    lit_hist: [uint16; 256],
    n_filled: integer,
    n: uint16,
    tokens: [Token; 65536],
}

// Tokens.reset resets the tokens and histograms.
export function (mutable t: &Tokens).reset() {
    if t.n == 0 {
        return
    }
    t.n = 0
    t.n_filled = 0
    t.lit_hist[..].clear()
    t.extra_hist[..].clear()
    t.off_hist[..].clear()
}

// index_tokens creates tokens from a slice of unindexed tokens.
function index_tokens(in: [Token]) -> Tokens {
    let mutable t = Tokens {}
    t.index_tokens(in)
    return t
}

// Tokens.index_tokens clears and sets t from a slice of unindexed tokens.
function (mutable t: &Tokens).index_tokens(in: [Token]) {
    t.reset()
    for tok in in {
        if tok < MATCH_TYPE {
            t.add_literal(tok.literal())
            continue
        }
        t.add_match(tok.length() as uint32, tok.offset() & MATCH_OFFSET_ONLY_MASK)
    }
}

// emit_literals writes a literal chunk and returns the number of bytes written.
function emit_literals(mutable dst: &Tokens, lit: [byte]) {
    for v in lit {
        dst.tokens[dst.n] = v as Token
        dst.lit_hist[v] += 1
        dst.n += 1
    }
}

// Tokens.add_literal adds a single literal to the tokens.
export function (mutable t: &Tokens).add_literal(lit: byte) {
    t.tokens[t.n] = lit as Token
    t.lit_hist[lit] += 1
    t.n += 1
}

// m_fast_log2 returns a fast approximation of log2(val).
// From https://stackoverflow.com/a/28730362.
function m_fast_log2(val: float32) -> float32 {
    let mutable ux = math::float32bits(val) as int32
    let mutable log2 = (((ux >> 23) & 255) - 128) as float32
    ux &= -0x7f800001
    ux += 127 << 23
    let uval = math::float32frombits(ux as uint32)
    log2 += (-0.34484843 * uval + 2.02466578) * uval - 0.67487759
    return log2
}

// Tokens.estimated_bits returns an estimated minimum size for the
// optimal compression of t.
// Minimum 1 bit is assigned per symbol.
// Maximum 15 bits are assigned per symbol.
export function (t: &Tokens).estimated_bits() -> integer {
    let mutable shannon = 0 as float32
    let mutable bits = 0 as integer
    let mutable n_matches = 0
    let total = (t.n as integer) + t.n_filled
    if total > 0 {
        let inv_total = 1.0 / (total as float32)
        for v in t.lit_hist[..] {
            if v > 0 {
                let n = v as float32
                shannon += min(15, max(1, -m_fast_log2(n * inv_total))) * n
            }
        }
        shannon += 15
        for (i, v) in t.extra_hist[1..<LITERAL_COUNT - 256] {
            if v > 0 {
                let n = v as float32
                shannon += min(15, max(1, -m_fast_log2(n * inv_total))) * n
                bits += (length_extra_bits[i & 31] as integer) * (v as integer)
                n_matches += v as integer
            }
        }
    }
    if n_matches > 0 {
        let inv_total = 1.0 / (n_matches as float32)
        for (i, v) in t.off_hist[..<OFFSET_CODE_COUNT] {
            if v > 0 {
                let n = v as float32
                shannon += min(15, max(1, -m_fast_log2(n * inv_total))) * n
                bits += (offset_extra_bits[i & 31] as integer) * (v as integer)
            }
        }
    }
    return (shannon as integer) + bits
}

// Tokens.add_match adds a match to the tokens.
// This function is very sensitive to inlining and right on the border.
export function (mutable t: &Tokens).add_match(xlength: uint32, mutable xoffset: uint32) {
    let o_code = offset_code(xoffset)
    xoffset |= o_code << 16
    t.extra_hist[length_codes1[xlength as uint8]] += 1
    t.off_hist[o_code & 31] += 1
    t.tokens[t.n] = (MATCH_TYPE | (xlength << LENGTH_SHIFT) | xoffset) as Token
    t.n += 1
}

// Tokens.add_match_long adds a match to the tokens, potentially longer than max match length.
// Length should NOT have the base subtracted, only offset should.
export function (mutable t: &Tokens).add_match_long(mutable xlength: int32, mutable xoffset: uint32) {
    let oc = offset_code(xoffset)
    xoffset |= oc << 16
    while xlength > 0 {
        let mutable xl = xlength
        if xl > 258 {
            if xl > 258 + BASE_MATCH_LENGTH {
                xl = 258
            } else {
                xl = 258 - BASE_MATCH_LENGTH
            }
        }
        xlength -= xl
        xl -= BASE_MATCH_LENGTH
        t.extra_hist[length_codes1[xl as uint8]] += 1
        t.off_hist[oc & 31] += 1
        t.tokens[t.n] = (MATCH_TYPE | ((xl as uint32) << LENGTH_SHIFT) | xoffset) as Token
        t.n += 1
    }
}

// Tokens.add_eob adds an end of block marker to the tokens.
export function (mutable t: &Tokens).add_eob() {
    t.tokens[t.n] = END_BLOCK_MARKER as Token
    t.extra_hist[0] += 1
    t.n += 1
}

// Tokens.slice returns a slice of the tokens that references the tokens in t.
export function (t: &Tokens).slice() -> [Token] {
    return t.tokens[..<t.n]
}

// Token.typ returns the type of a token.
function (t: Token).typ() -> uint32 {
    return (t as uint32) & TYPE_MASK
}

// Token.literal returns the literal value of t.
function (t: Token).literal() -> uint8 {
    return t as uint8
}

// Token.offset returns the offset of a match token.
function (t: Token).offset() -> uint32 {
    return (t as uint32) & OFFSET_MASK
}

// Token.length returns the length of a match token.
function (t: Token).length() -> uint8 {
    return (t >> LENGTH_SHIFT) as uint8
}

// length_code converts a match length to its code.
function length_code(len: uint8) -> uint8 {
    return length_codes[len]
}

// offset_code returns the offset code corresponding to a specific offset.
function offset_code(off: uint32) -> uint32 {
    if off < offset_codes.length() as uint32 {
        return offset_codes[off as uint8]
    }
    return offset_codes14[(off >> 7) as uint8]
}
