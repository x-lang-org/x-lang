module std.encoding.hex

import std.platform.c
import std.errors

// Package hex implements hexadecimal encoding and decoding.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/encoding/hex/hex.go
// API map:
//   EncodedLen       -> hex.encoded_len
//   Encode           -> hex.encode          (dst, dst_offset, src)
//   AppendEncode     -> hex.append_encode
//   DecodedLen       -> hex.decoded_len
//   Decode           -> hex.decode          (dst, dst_offset, src)
//   AppendDecode     -> hex.append_decode
//   EncodeToString   -> hex.encode_to_string
//   DecodeString     -> hex.decode_string
//   Dump             -> hex.dump
//   ErrLength        -> hex.ErrLength
//   InvalidByteError -> hex.invalid_byte_error / hex.invalid_byte_message
//   NewEncoder, NewDecoder, Dumper
//                    -> deferred: they need io.Reader / io.Writer (see DEFERRED.md)
//
// Deviations:
//   * Go's []byte is an [integer] array in X (one element per byte, 0..255).
//     Arrays cannot be sliced without a copy, so Encode/Decode take a
//     destination offset instead of writing from dst[0].
//   * Go returns (int, error) / ([]byte, error); X has no tuples, so the
//     decoders return result classes (hex_DecodeResult, hex_StringResult)
//     whose `err` field is null on success.  The InvalidByteError payload is
//     exposed as the `bad` field (-1 when the failure is ErrLength) because
//     errors_Error is the only error class and cannot carry a byte.
//   * ErrLength is a package-level errors_Error, so `err == hex.ErrLength`
//     compares by identity, exactly like Go's sentinel.
//   * The error text matches Go's fmt verbs: InvalidByteError formats with
//     "%#U" ("encoding/hex: invalid byte: U+0067 'g'"), reproduced byte for
//     byte for the byte-sized inputs this package can report.

/// ErrLength reports an attempt to decode an odd-length input.
export let hex_ErrLength = errors_Error("encoding/hex: odd length hex string")

const hex_lower: string = "0123456789abcdef"
const hex_upper: string = "0123456789ABCDEF"

// ---- result classes -------------------------------------------------------

export class hex_DecodeResult {
    /// Number of bytes written to dst before stopping.
    public let mutable value: integer
    /// Null on success.
    public let mutable err: errors_Error
    /// The offending byte for an invalid-byte error, -1 otherwise.
    public let mutable bad: integer
    public new(n: integer, e: errors_Error, b: integer) {
        this.value = n
        this.err = e
        this.bad = b
    }
}

export class hex_StringResult {
    /// The decoded bytes, truncated to the bytes decoded before an error.
    public let mutable value: [integer]
    /// Null on success.
    public let mutable err: errors_Error
    /// The offending byte for an invalid-byte error, -1 otherwise.
    public let mutable bad: integer
    public new(v: [integer], e: errors_Error, b: integer) {
        this.value = v
        this.err = e
        this.bad = b
    }
}

// ---- byte helpers ---------------------------------------------------------

function hex_byte_at(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

// hex_digit_value returns 0..15 for a hexadecimal character and -1 otherwise,
// the equivalent of Go's reverseHexTable.
function hex_digit_value(b: integer) -> integer {
    if b >= 48 && b <= 57 {
        return b - 48
    }
    if b >= 97 && b <= 102 {
        return b - 87
    }
    if b >= 65 && b <= 70 {
        return b - 55
    }
    return -1
}

// hex_is_print matches strconv.IsPrint for the byte range only, which is all
// an InvalidByteError can report.
function hex_is_print(b: integer) -> boolean {
    if b >= 0x20 && b <= 0x7E {
        return true
    }
    if b >= 0xA1 && b <= 0xFF {
        return b != 0xAD
    }
    return false
}

function hex_hex4(v: integer) -> string {
    let out = ""
    let x = v
    if x == 0 {
        out = "0"
    }
    while x > 0 {
        let d = x & 0xF
        out = hex_upper.substring(d, d + 1) + out
        x = x >> 4
    }
    while string_length(out) < 4 {
        out = "0" + out
    }
    return out
}

function hex_offset(buffer: *(), n: integer) -> *() {
    return ((buffer as integer) + n) as *()
}

// hex_utf8_byte encodes a byte value 0..255 as UTF-8 (Latin-1 bytes become
// two-byte sequences).
function hex_utf8_byte(b: integer) -> string {
    let buffer = c.calloc(3, 1)
    if b < 0x80 {
        c.memset(hex_offset(buffer, 0), b & 0xFF, 1)
    } else {
        c.memset(hex_offset(buffer, 0), 0xC0 | (b >> 6), 1)
        c.memset(hex_offset(buffer, 1), 0x80 | (b & 0x3F), 1)
    }
    return buffer as string
}

/// invalid_byte_message returns the text of Go's
/// InvalidByteError(b): fmt.Sprintf("encoding/hex: invalid byte: %#U", b).
export function hex_invalid_byte_message(b: integer) -> string {
    let v = b & 0xFF
    let out = "encoding/hex: invalid byte: U+" + hex_hex4(v)
    if hex_is_print(v) {
        out = out + " '" + hex_utf8_byte(v) + "'"
    }
    return out
}

/// invalid_byte_error builds the errors_Error standing in for Go's
/// InvalidByteError(b); the offending byte is the result's `bad` field.
export function hex_invalid_byte_error(b: integer) -> errors_Error {
    return errors_Error(hex_invalid_byte_message(b))
}

// ---- encoding -------------------------------------------------------------

/// EncodedLen returns the length of an encoding of n source bytes: n * 2.
export function hex_encoded_len(n: integer) -> integer {
    return n * 2
}

/// DecodedLen returns the length of a decoding of x source bytes: x / 2.
export function hex_decoded_len(x: integer) -> integer {
    return x / 2
}

// hex_nibble_byte returns the ASCII code of the lowercase digit for v & 0xF.
function hex_nibble_byte(v: integer) -> integer {
    let d = v & 0x0F
    if d < 10 {
        return 48 + d
    }
    return 87 + d
}

/// Encode encodes src into 2*len(src) bytes of dst starting at dst_offset and
/// returns the number of bytes written (always EncodedLen(len(src))).
export function hex_encode(dst: [integer], dst_offset: integer, src: [integer]) -> integer {
    let n = src.length()
    let i = 0
    while i < n {
        let v = src[i] & 0xFF
        let at = dst_offset + i * 2
        dst[at] = hex_nibble_byte(v >> 4)
        dst[at + 1] = hex_nibble_byte(v)
        i = i + 1
    }
    return n * 2
}

/// AppendEncode appends the hexadecimal encoding of src to dst and returns the
/// extended buffer.
export function hex_append_encode(dst: [integer], src: [integer]) -> [integer] {
    let n = src.length()
    let i = 0
    while i < n {
        let v = src[i] & 0xFF
        dst.push(hex_nibble_byte(v >> 4))
        dst.push(hex_nibble_byte(v))
        i = i + 1
    }
    return dst
}

/// Decode decodes src into DecodedLen(len(src)) bytes of dst starting at
/// dst_offset.  On malformed input it returns the number of bytes decoded
/// before the error and the error itself (ErrLength or an invalid byte).
export function hex_decode(dst: [integer], dst_offset: integer, src: [integer]) -> hex_DecodeResult {
    let n = src.length()
    let i = 0
    let out = 0
    while i + 1 < n {
        let p = src[i] & 0xFF
        let q = src[i + 1] & 0xFF
        let a = hex_digit_value(p)
        if a < 0 {
            return hex_DecodeResult(out, hex_invalid_byte_error(p), p)
        }
        let b = hex_digit_value(q)
        if b < 0 {
            return hex_DecodeResult(out, hex_invalid_byte_error(q), q)
        }
        dst[dst_offset + out] = (a << 4) | b
        out = out + 1
        i = i + 2
    }
    if i == n - 1 {
        // Odd length: report an invalid final character before the length,
        // since the invalid character (if present) is the earlier problem.
        let p = src[i] & 0xFF
        if hex_digit_value(p) < 0 {
            return hex_DecodeResult(out, hex_invalid_byte_error(p), p)
        }
        return hex_DecodeResult(out, hex_ErrLength, -1)
    }
    return hex_DecodeResult(out, null, -1)
}

/// AppendDecode appends the decoding of the hex characters in src to dst and
/// returns the extended buffer together with any error.
export function hex_append_decode(dst: [integer], src: [integer]) -> hex_StringResult {
    let n = src.length()
    let i = 0
    while i + 1 < n {
        let p = src[i] & 0xFF
        let q = src[i + 1] & 0xFF
        let a = hex_digit_value(p)
        if a < 0 {
            return hex_StringResult(dst, hex_invalid_byte_error(p), p)
        }
        let b = hex_digit_value(q)
        if b < 0 {
            return hex_StringResult(dst, hex_invalid_byte_error(q), q)
        }
        dst.push((a << 4) | b)
        i = i + 2
    }
    if i == n - 1 {
        let p = src[i] & 0xFF
        if hex_digit_value(p) < 0 {
            return hex_StringResult(dst, hex_invalid_byte_error(p), p)
        }
        return hex_StringResult(dst, hex_ErrLength, -1)
    }
    return hex_StringResult(dst, null, -1)
}

/// EncodeToString returns the hexadecimal encoding of src.
export function hex_encode_to_string(src: [integer]) -> string {
    let n = src.length()
    let buffer = c.calloc(n * 2 + 1, 1)
    let i = 0
    while i < n {
        let v = src[i] & 0xFF
        c.memset(hex_offset(buffer, i * 2), hex_nibble_byte(v >> 4), 1)
        c.memset(hex_offset(buffer, i * 2 + 1), hex_nibble_byte(v), 1)
        i = i + 1
    }
    return buffer as string
}

/// DecodeString returns the bytes represented by the hexadecimal string s,
/// truncated to the bytes decoded before an error.
export function hex_decode_string(s: string) -> hex_StringResult {
    let n = string_length(s)
    let out: [integer] = []
    let i = 0
    while i + 1 < n {
        let p = hex_byte_at(s, i)
        let q = hex_byte_at(s, i + 1)
        let a = hex_digit_value(p)
        if a < 0 {
            return hex_StringResult(out, hex_invalid_byte_error(p), p)
        }
        let b = hex_digit_value(q)
        if b < 0 {
            return hex_StringResult(out, hex_invalid_byte_error(q), q)
        }
        out.push((a << 4) | b)
        i = i + 2
    }
    if i == n - 1 {
        let p = hex_byte_at(s, i)
        if hex_digit_value(p) < 0 {
            return hex_StringResult(out, hex_invalid_byte_error(p), p)
        }
        return hex_StringResult(out, hex_ErrLength, -1)
    }
    return hex_StringResult(out, null, -1)
}

// ---- dump -----------------------------------------------------------------

// hex_dump_char is Go's toChar: bytes outside the printable ASCII range
// print as '.' in the right-hand column.
function hex_dump_char(b: integer) -> integer {
    if b < 32 || b > 126 {
        return 46
    }
    return b
}

// hex_right_char appends to the builder the UTF-8 form of one right-hand
// column character (the column only ever holds bytes, so at most two units).
function hex_right_char(bld: hex_Builder, r: integer) {
    if r < 0x80 {
        bld.putb(r)
    } else {
        bld.putb(0xC0 | (r >> 6))
        bld.putb(0x80 | (r & 0x3F))
    }
}

/// Dump returns a string that contains a hex dump of the given data, matching
/// the output of `hexdump -C`: an offset, 16 bytes per line, and an ASCII
/// column.
///
/// Layout per complete line (Go's dumper): 8 offset digits, two spaces, the
/// 16 "%02x " bytes with an extra space after the 8th and a second space
/// before the bar after the 16th, then "|", the 16 ASCII characters and "|".
export function hex_dump(data: [integer]) -> string {
    let n = data.length()
    if n == 0 {
        return ""
    }
    let chunks = (n - 1) / 16 + 1
    let bld = hex_Builder(chunks * 80 + 16)
    let at = 0
    while at < n {
        // Offset field: the low 32 bits printed as eight lowercase digits.
        let sh = 24
        while sh >= 0 {
            let v = (at >> sh) & 0xFF
            bld.putb(hex_nibble_byte(v >> 4))
            bld.putb(hex_nibble_byte(v))
            sh = sh - 8
        }
        bld.puts("  ")
        let count = hex_line_len(n - at)
        let k = 0
        while k < count {
            let v = data[at + k] & 0xFF
            bld.putb(hex_nibble_byte(v >> 4))
            bld.putb(hex_nibble_byte(v))
            bld.puts(" ")
            if k == 7 {
                bld.puts(" ")
            } else if k == 15 {
                bld.puts(" |")
            }
            k = k + 1
        }
        // Close pads the short final line exactly as Go's Dumper.Close does:
        // three spaces per missing byte, four at the 8th column, and the
        // closing bar at the 16th.
        let pad = count
        while pad < 16 {
            bld.puts("   ")
            if pad == 7 {
                bld.puts(" ")
            } else if pad == 15 {
                bld.puts(" |")
            }
            pad = pad + 1
        }
        k = 0
        while k < count {
            hex_right_char(bld, hex_dump_char(data[at + k] & 0xFF))
            k = k + 1
        }
        bld.puts("|\n")
        at = at + count
    }
    return bld.text()
}

function hex_line_len(remaining: integer) -> integer {
    if remaining > 16 {
        return 16
    }
    return remaining
}

// ---- builder --------------------------------------------------------------

class hex_Builder {
    public let mutable data: *()
    public let mutable at: integer
    public let mutable cap: integer
    public new(capacity: integer) {
        if capacity < 16 {
            capacity = 16
        }
        this.data = c.calloc(capacity, 1)
        this.at = 0
        this.cap = capacity
    }
    function grow() {
        this.cap = this.cap * 2
        this.data = c.realloc(this.data, this.cap)
    }
    function putb(b: integer) {
        if this.at + 1 >= this.cap {
            this.grow()
        }
        c.memset(hex_offset(this.data, this.at), b & 0xFF, 1)
        this.at = this.at + 1
    }
    function puts(text: string) {
        let n = string_length(text)
        if n > 0 {
            while this.at + n + 1 > this.cap {
                this.grow()
            }
            c.memcpy(hex_offset(this.data, this.at), text as *(), n)
            this.at = this.at + n
        }
    }
    function text() -> string {
        if this.at + 1 > this.cap {
            this.grow()
        }
        c.memset(hex_offset(this.data, this.at), 0, 1)
        return this.data as string
    }
}
