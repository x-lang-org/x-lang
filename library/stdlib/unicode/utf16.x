module std.unicode.utf16

// Package utf16 implements encoding and decoding of UTF-16 sequences.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/unicode/utf16/utf16.go
// API map:
//   IsSurrogate     -> utf16.is_surrogate
//   DecodeRune      -> utf16.decode_rune
//   EncodeRune      -> utf16.encode_rune        (returns utf16_PairResult)
//   RuneLen         -> utf16.rune_len
//   Encode          -> utf16.encode             ([rune] -> [uint16])
//   AppendRune      -> utf16.append_rune
//   Decode          -> utf16.decode             ([uint16] -> [rune])
//
// Deviations:
//   * Go's []rune and []uint16 are [integer] arrays in X.  Code points and
//     surrogate units both fit an integer; the encoder masks to 16 bits where
//     Go's implicit uint16 conversion would.
//   * Go returns (r1, r2) from EncodeRune; X has no tuples, so it returns
//     utf16_PairResult with `r1` and `r2` fields.
//   * The unexported constants (surr1, surr2, surr3, surrSelf, replacementChar,
//     maxRune) stay unexported here as they do in Go.  The Go test-only aliases
//     from export_test.go (Surr1 …) are not part of the public API, so the
//     acceptance test spells the same numbers literally.

const utf16_replacement_char: integer = 0xFFFD
const utf16_max_rune: integer = 0x10FFFF

const utf16_surr1: integer = 0xD800
const utf16_surr2: integer = 0xDC00
const utf16_surr3: integer = 0xE000
const utf16_surr_self: integer = 0x10000

/// The two UTF-16 code units of a surrogate pair.
export class utf16_PairResult {
    public let mutable r1: integer
    public let mutable r2: integer
    public new(a: integer, b: integer) {
        this.r1 = a
        this.r2 = b
    }
}

/// Reports whether the code point can appear in a surrogate pair.
export function utf16_is_surrogate(r: integer) -> boolean {
    if utf16_surr1 <= r {
        if r < utf16_surr3 {
            return true
        }
    }
    return false
}

/// Returns the code point of a valid surrogate pair, or U+FFFD.
export function utf16_decode_rune(r1: integer, r2: integer) -> integer {
    if utf16_surr1 <= r1 {
        if r1 < utf16_surr2 {
            if utf16_surr2 <= r2 {
                if r2 < utf16_surr3 {
                    return (((r1 - utf16_surr1) << 10) | (r2 - utf16_surr2)) + utf16_surr_self
                }
            }
        }
    }
    return utf16_replacement_char
}

/// Returns the surrogate pair for a code point, or U+FFFD twice.
export function utf16_encode_rune(r: integer) -> utf16_PairResult {
    if r < utf16_surr_self {
        return utf16_PairResult(utf16_replacement_char, utf16_replacement_char)
    }
    if r > utf16_max_rune {
        return utf16_PairResult(utf16_replacement_char, utf16_replacement_char)
    }
    let x = r - utf16_surr_self
    return utf16_PairResult(utf16_surr1 + ((x >> 10) & 0x3FF), utf16_surr2 + (x & 0x3FF))
}

/// Number of 16-bit words in the UTF-16 encoding of r, or -1 if invalid.
export function utf16_rune_len(r: integer) -> integer {
    if 0 <= r {
        if r < utf16_surr1 {
            return 1
        }
    }
    if utf16_surr3 <= r {
        if r < utf16_surr_self {
            return 1
        }
    }
    if utf16_surr_self <= r {
        if r <= utf16_max_rune {
            return 2
        }
    }
    return -1
}

/// UTF-16 encoding of a code point sequence.
export function utf16_encode(s: [integer]) -> [integer] {
    let out: [integer] = []
    let i = 0
    while i < s.length() {
        let v = s[i]
        let kind = utf16_rune_len(v)
        if kind == 1 {
            out.push(v & 0xFFFF)
        } else if kind == 2 {
            let p = utf16_encode_rune(v)
            out.push(p.r1)
            out.push(p.r2)
        } else {
            out.push(utf16_replacement_char)
        }
        i = i + 1
    }
    return out
}

/// Appends the UTF-16 encoding of r to a and returns the extended buffer.
export function utf16_append_rune(a: [integer], r: integer) -> [integer] {
    let kind = utf16_rune_len(r)
    if kind == 1 {
        a.push(r & 0xFFFF)
    } else if kind == 2 {
        let p = utf16_encode_rune(r)
        a.push(p.r1)
        a.push(p.r2)
    } else {
        a.push(utf16_replacement_char)
    }
    return a
}

/// Code point sequence represented by a UTF-16 encoding.
export function utf16_decode(s: [integer]) -> [integer] {
    let out: [integer] = []
    let i = 0
    let n = s.length()
    while i < n {
        let r = s[i] & 0xFFFF
        let ar = utf16_replacement_char
        if r < utf16_surr1 {
            // ordinary rune
            ar = r
        } else if utf16_surr3 <= r {
            // ordinary rune
            ar = r
        } else if r < utf16_surr2 {
            // High surrogate: consume the following unit only if it is a low
            // surrogate.  The bounds check comes first so s[i+1] is never read
            // past the end.
            let paired = false
            if i + 1 < n {
                let r2 = s[i + 1] & 0xFFFF
                if utf16_surr2 <= r2 {
                    if r2 < utf16_surr3 {
                        paired = true
                    }
                }
            }
            if paired {
                ar = utf16_decode_rune(r, s[i + 1] & 0xFFFF)
                i = i + 1
            }
        }
        // A lone low surrogate, or a high surrogate with no low follower,
        // keeps ar = U+FFFD, matching Go's default branch.
        out.push(ar)
        i = i + 1
    }
    return out
}
