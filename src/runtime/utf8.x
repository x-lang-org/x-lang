// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/utf8.go
module runtime

const RUNE_ERROR = '\uFFFD'

const RUNE_SELF = 0x80

const MAX_RUNE = '\U0010FFFF'

const SURROGATE_MIN = 0xD800

const SURROGATE_MAX = 0xDFFF

const T1 = 0x00

const TX = 0x80

const T2 = 0xC0

const T3 = 0xE0

const T4 = 0xF0

const T5 = 0xF8

const MASKX = 0x3F

const MASK2 = 0x1F

const MASK3 = 0x0F

const MASK4 = 0x07

const RUNE1_MAX = (1 << 7) - 1

const RUNE2_MAX = (1 << 11) - 1

const RUNE3_MAX = (1 << 16) - 1

// The default lowest and highest continuation byte.
const LOCB = 0x80

const HICB = 0xBF

// countrunes returns the number of characters in s.
function countrunes(s: string) -> integer {
    let mutable n = 0
    for _ in s {
        n += 1
    }
    return n
}

// decoderune returns the non-ASCII character at the start of
// s[k:] and the index after the character in s.
// decoderune assumes that caller has checked that
// the to be decoded character is a non-ASCII character.
// If the string appears to be incomplete or decoding problems
// are encountered (runeerror, k + 1) is returned to ensure
// progress when decoderune is used to iterate over a string.
function decoderune(mutable s: string, k: uint) -> (character, uint) {
    let mutable r: character = '\0'
    let mutable pos: uint = 0
    pos = k
    if k >= s.length() as uint {
        return (RUNE_ERROR, k + 1)
    }
    s = s[k..]
    when {
        T2 <= s[0] and s[0] < T3 => {
            if s.length() > 1 and LOCB <= s[1] and s[1] <= HICB {
                r = (((s[0] & MASK2) as character) << 6) | ((s[1] & MASKX) as character)
                pos += 2
                if RUNE1_MAX < r {
                    return (r, pos)
                }
            }
        }
        T3 <= s[0] and s[0] < T4 => {
            if s.length() > 2 and LOCB <= s[1] and s[1] <= HICB and LOCB <= s[2] and s[2] <= HICB {
                r = (((s[0] & MASK3) as character) << 12) | (((s[1] & MASKX) as character) << 6) | ((s[2] & MASKX) as character)
                pos += 3
                if RUNE2_MAX < r and not (SURROGATE_MIN <= r and r <= SURROGATE_MAX) {
                    return (r, pos)
                }
            }
        }
        T4 <= s[0] and s[0] < T5 => {
            if s.length() > 3 and LOCB <= s[1] and s[1] <= HICB and LOCB <= s[2] and s[2] <= HICB and LOCB <= s[3] and s[3] <= HICB {
                r = (((s[0] & MASK4) as character) << 18) | (((s[1] & MASKX) as character) << 12) | (((s[2] & MASKX) as character) << 6) | ((s[3] & MASKX) as character)
                pos += 4
                if RUNE3_MAX < r and r <= MAX_RUNE {
                    return (r, pos)
                }
            }
        }
    }
    return (RUNE_ERROR, k + 1)
}

// encoderune writes into p (which must be large enough) the UTF-8 encoding of the character.
// It returns the number of bytes written.
function encoderune(mutable p: [byte], mutable r: character) -> integer {
    {
        let i = r as uint32
        when {
            i <= RUNE1_MAX => {
                p[0] = r as byte
                return 1
            }
            i <= RUNE2_MAX => {
                _ = p[1]
                p[0] = T2 | ((r >> 6) as byte)
                p[1] = TX | ((r as byte) & MASKX)
                return 2
            }
            i > MAX_RUNE | SURROGATE_MIN <= i and i <= SURROGATE_MAX => {
                r = RUNE_ERROR
                {
                    _ = p[2]
                    p[0] = T3 | ((r >> 12) as byte)
                    p[1] = TX | (((r >> 6) as byte) & MASKX)
                    p[2] = TX | ((r as byte) & MASKX)
                    return 3
                }
            }
            i <= RUNE3_MAX => {
                _ = p[2]
                p[0] = T3 | ((r >> 12) as byte)
                p[1] = TX | (((r >> 6) as byte) & MASKX)
                p[2] = TX | ((r as byte) & MASKX)
                return 3
            }
            _ => {
                _ = p[3]
                p[0] = T4 | ((r >> 18) as byte)
                p[1] = TX | (((r >> 12) as byte) & MASKX)
                p[2] = TX | (((r >> 6) as byte) & MASKX)
                p[3] = TX | ((r as byte) & MASKX)
                return 4
            }
        }
    }
}
