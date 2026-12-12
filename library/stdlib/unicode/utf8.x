module std.unicode.utf8

// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c src/unicode/utf8/utf8.go
// API map:
//   RuneError, RuneSelf, MaxRune, UTFMax           -> utf8_RuneError, utf8_RuneSelf,
//                                                    utf8_MaxRune, utf8_UTFMax
//   RuneLen, RuneCountInString, ValidString, ValidRune
//                                                 -> utf8_rune_len, utf8_rune_count_in_string,
//                                                    utf8_valid_string, utf8_valid_rune
//   DecodeRuneInString, DecodeLastRuneInString    -> utf8_decode_rune_in_string,
//                                                    utf8_decode_last_rune_in_string
//   EncodeRune, RuneStart, FullRuneInString       -> utf8_encode_rune,
//                                                    utf8_rune_start, utf8_full_rune_in_string
// Deviations:
//   * Go returns (rune, size); X has no tuples in this toolchain, so the decoders
//     return the code point and write the byte width through a [integer] out
//     parameter (`out[0]`), the same convention the io package uses for counts.
//   * The []byte entry points (DecodeRune, Valid, RuneCount, AppendRune) are
//     deferred: X byte slices are [integer] arrays and the package does not want
//     to make an array/string copy policy decision before bytes.x lands.

export const utf8_RuneError: integer = 0xFFFD
export const utf8_RuneSelf: integer = 0x80
export const utf8_MaxRune: integer = 0x10FFFF
export const utf8_UTFMax: integer = 4

const utf8_surrogate_min: integer = 0xD800
const utf8_surrogate_max: integer = 0xDFFF

export function utf8_rune_len(r: integer) -> integer {
    if r < 0 {
        return -1
    }
    if r <= 0x7F {
        return 1
    }
    if r <= 0x7FF {
        return 2
    }
    if r >= utf8_surrogate_min && r <= utf8_surrogate_max {
        return -1
    }
    if r <= 0xFFFF {
        return 3
    }
    if r <= utf8_MaxRune {
        return 4
    }
    return -1
}

export function utf8_valid_rune(r: integer) -> boolean {
    if r < 0 {
        return false
    }
    if r < utf8_surrogate_min {
        return true
    }
    if r > utf8_surrogate_max && r <= utf8_MaxRune {
        return true
    }
    return false
}

export function utf8_rune_start(b: integer) -> boolean {
    return (b & 0xC0) != 0x80
}

// utf8_byte reads byte `i` of `s` as an unsigned value.  String indexing in
// this toolchain sign-extends bytes, so every byte read is masked here.
function utf8_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

export function utf8_full_rune_in_string(s: string) -> boolean {
    let n = string_length(s)
    if n == 0 {
        return false
    }
    let b0 = utf8_byte(s, 0)
    if b0 < 0x80 {
        return true
    }
    if b0 < 0xC0 {
        return true
    }
    if b0 < 0xE0 {
        if n < 2 {
            return false
        }
        return utf8_byte(s, 1) >= 0x80 && utf8_byte(s, 1) <= 0xBF
    }
    if b0 < 0xF0 {
        if n < 3 {
            return false
        }
        return utf8_byte(s, 1) >= 0x80 && utf8_byte(s, 1) <= 0xBF &&
            utf8_byte(s, 2) >= 0x80 && utf8_byte(s, 2) <= 0xBF
    }
    if b0 < 0xF8 {
        if n < 4 {
            return false
        }
        return utf8_byte(s, 1) >= 0x80 && utf8_byte(s, 1) <= 0xBF &&
            utf8_byte(s, 2) >= 0x80 && utf8_byte(s, 2) <= 0xBF &&
            utf8_byte(s, 3) >= 0x80 && utf8_byte(s, 3) <= 0xBF
    }
    return true
}

// utf8_decode_at decodes the UTF-8 sequence starting at `i` in `s`.
// It returns the code point and stores the consumed byte width in out[0].
// Invalid encodings yield (RuneError, 1); an index at or past the end yields
// (RuneError, 0).
export function utf8_decode_at(s: string, i: integer, out: [integer]) -> integer {
    let n = string_length(s)
    if i < 0 || i >= n {
        out[0] = 0
        return utf8_RuneError
    }
    let b0 = utf8_byte(s, i)
    if b0 < 0x80 {
        out[0] = 1
        return b0
    }
    if b0 < 0xC2 {
        out[0] = 1
        return utf8_RuneError
    }
    if b0 < 0xE0 {
        if i + 1 >= n {
            out[0] = 1
            return utf8_RuneError
        }
        let b1 = utf8_byte(s, i + 1)
        if (b1 & 0xC0) != 0x80 {
            out[0] = 1
            return utf8_RuneError
        }
        out[0] = 2
        return ((b0 & 0x1F) << 6) | (b1 & 0x3F)
    }
    if b0 < 0xF0 {
        if i + 2 >= n {
            out[0] = 1
            return utf8_RuneError
        }
        let b1 = utf8_byte(s, i + 1)
        let b2 = utf8_byte(s, i + 2)
        if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
            out[0] = 1
            return utf8_RuneError
        }
        if b0 == 0xE0 && b1 < 0xA0 {
            out[0] = 1
            return utf8_RuneError
        }
        if b0 == 0xED && b1 >= 0xA0 {
            out[0] = 1
            return utf8_RuneError
        }
        out[0] = 3
        return ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
    }
    if b0 < 0xF5 {
        if i + 3 >= n {
            out[0] = 1
            return utf8_RuneError
        }
        let b1 = utf8_byte(s, i + 1)
        let b2 = utf8_byte(s, i + 2)
        let b3 = utf8_byte(s, i + 3)
        if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
            out[0] = 1
            return utf8_RuneError
        }
        if b0 == 0xF0 && b1 < 0x90 {
            out[0] = 1
            return utf8_RuneError
        }
        if b0 == 0xF4 && b1 >= 0x90 {
            out[0] = 1
            return utf8_RuneError
        }
        out[0] = 4
        return ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
    }
    out[0] = 1
    return utf8_RuneError
}

export function utf8_decode_rune_in_string(s: string, out: [integer]) -> integer {
    return utf8_decode_at(s, 0, out)
}

// utf8_decode_last_rune_in_string decodes the last rune in s, writing the
// width in out[0].  Empty input yields (RuneError, 0); a trailing byte that
// cannot end an encoding yields (RuneError, 1).
export function utf8_decode_last_rune_in_string(s: string, out: [integer]) -> integer {
    let n = string_length(s)
    if n == 0 {
        out[0] = 0
        return utf8_RuneError
    }
    let b0 = utf8_byte(s, n - 1)
    if b0 < 0x80 {
        out[0] = 1
        return b0
    }
    // Walk back over continuation bytes to the lead byte of the last sequence.
    let mut start = n - 1
    while start > 0 && (utf8_byte(s, start) & 0xC0) == 0x80 {
        start = start - 1
    }
    let width = n - start
    let mut probe: [integer] = [] as [integer]
    probe.push(0)
    let r = utf8_decode_at(s, start, probe)
    if probe[0] != width {
        // The candidate start does not form a whole sequence ending at n, so
        // the final byte is an encoding error.
        out[0] = 1
        return utf8_RuneError
    }
    out[0] = width
    return r
}

// utf8_rune_count_in_string mirrors RuneCountInString: invalid bytes count as
// one rune each (RuneError, size 1).
export function utf8_rune_count_in_string(s: string) -> integer {
    let n = string_length(s)
    let mut count = 0
    let mut width: [integer] = [] as [integer]
    width.push(0)
    let mut i = 0
    while i < n {
        utf8_decode_at(s, i, width)
        if width[0] == 0 {
            i = i + 1
        } else {
            i = i + width[0]
        }
        count = count + 1
    }
    return count
}

export function utf8_valid_string(s: string) -> boolean {
    let n = string_length(s)
    let mut width: [integer] = [] as [integer]
    width.push(0)
    let mut i = 0
    while i < n {
        let b0 = utf8_byte(s, i)
        if b0 < 0x80 {
            i = i + 1
            continue
        }
        utf8_decode_at(s, i, width)
        if width[0] <= 1 {
            return false
        }
        i = i + width[0]
    }
    return true
}

// utf8_encode_rune writes the UTF-8 encoding of r into the [integer] byte
// buffer `p` starting at `offset` and returns the number of bytes written.
// Out-of-range runes encode as RuneError, matching Go.
export function utf8_encode_rune(p: [integer], offset: integer, r: integer) -> integer {
    if r < 0 || r > utf8_MaxRune || (r >= utf8_surrogate_min && r <= utf8_surrogate_max) {
        r = utf8_RuneError
    }
    if r < 0x80 {
        p[offset] = r
        return 1
    }
    if r < 0x800 {
        p[offset] = 0xC0 | (r >> 6)
        p[offset + 1] = 0x80 | (r & 0x3F)
        return 2
    }
    if r < 0x10000 {
        p[offset] = 0xE0 | (r >> 12)
        p[offset + 1] = 0x80 | ((r >> 6) & 0x3F)
        p[offset + 2] = 0x80 | (r & 0x3F)
        return 3
    }
    p[offset] = 0xF0 | (r >> 18)
    p[offset + 1] = 0x80 | ((r >> 12) & 0x3F)
    p[offset + 2] = 0x80 | ((r >> 6) & 0x3F)
    p[offset + 3] = 0x80 | (r & 0x3F)
    return 4
}
