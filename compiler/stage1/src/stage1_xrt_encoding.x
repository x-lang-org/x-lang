// X stage1 runtime-core pure-X character encoding prototype
// (module stage1_xrt_encoding)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, pure-X prototype for a
// future X-implemented runtime's UTF-16/UTF-32/Latin-1/ASCII conversion
// substrate.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_encoding_smoke.x`.
//
// Design constraints:
//   - Pure X source only, zero third-party dependencies.  It imports only the
//     sibling prototype `stage1_xrt` (Stage1XrtError, Stage1XrtBuffer, strict
//     UTF-8 scalar decode/encode, string_to_bytes, i64/hex formatting) and
//     the stdlib `bytes` module for the Bytes boundary.  No `_runtime_*` or C
//     encoding helpers are called, and no built-in `string(...)` conversion is
//     used.
//   - Deterministic and locale-independent: no BOM handling, no locale, time,
//     or hash-map ordering dependencies.  All errors are deterministic
//     `Stage1XrtError` values prefixed "stage1_xrt_encoding: ".
//   - Strict UTF-8 input decoding (RFC 3629) via
//     stage1_xrt.utf8_decode_strict_at: overlong forms, surrogates, values
//     above U+10FFFF, truncated sequences, and stray continuations are
//     rejected.  Output is always valid UTF-8.
//   - All offset and size arithmetic is guarded against signed 64-bit
//     overflow; externally supplied offsets are range-checked before any
//     addition, and malformed input never indexes out of bounds or panics.
//
// Public API (qualified as stage1_xrt_encoding.<name>):
//
//   Exported constants:
//     REPLACEMENT = 65533                // U+FFFD
//     MAX_SCALAR = 1114111               // U+10FFFF
//     SURROGATE_MIN = 55296              // U+D800
//     SURROGATE_MAX = 57343              // U+DFFF
//     HIGH_SURROGATE_MAX = 56319         // U+DBFF
//     LOW_SURROGATE_MIN = 56320          // U+DC00
//     ASCII_MAX = 127                    // U+007F
//     LATIN1_MAX = 255                   // U+00FF
//     INT64_MAX = 9223372036854775807
//
//   Decoded scalar record:
//     record Stage1XrtEncodingDecoded {
//       codepoint: integer,              // Unicode scalar value
//       width: integer,                  // consumed bytes (2/4 UTF-16, 4 UTF-32)
//     }
//
//   Scalar validation:
//     is_valid_scalar(code) -> boolean           // 0..U+10FFFF minus surrogates
//     is_ascii_scalar(code) -> boolean           // 0..0x7F
//     is_latin1_scalar(code) -> boolean          // 0..0xFF
//     utf16_is_high_surrogate(unit) -> boolean   // 0xD800..0xDBFF
//     utf16_is_low_surrogate(unit) -> boolean    // 0xDC00..0xDFFF
//     utf16_is_surrogate(unit) -> boolean        // 0xD800..0xDFFF
//
//   UTF-16LE (identical BE surface with the utf16be_ prefix):
//     utf16le_encode_scalar(code) -> Result<Bytes, Stage1XrtError>
//     utf16le_encode_utf8(data) -> Result<Bytes, Stage1XrtError>
//     utf16le_encode_string(text) -> Result<Bytes, Stage1XrtError>
//     utf16le_decode_at(data, offset)
//       -> Result<Stage1XrtEncodingDecoded, Stage1XrtError>
//     utf16le_decode(data) -> Result<[integer], Stage1XrtError>
//     utf16le_decode_lossy(data) -> [integer]
//     utf16le_to_utf8(data) -> Result<Bytes, Stage1XrtError>
//     utf16le_to_string(data) -> Result<string, Stage1XrtError>
//     utf16le_to_utf8_lossy(data) -> Result<Bytes, Stage1XrtError>
//     utf16le_to_string_lossy(data) -> Result<string, Stage1XrtError>
//     utf16le_validate(data) -> Result<unit, Stage1XrtError>
//     utf16le_is_valid(data) -> boolean
//     utf16le_scalar_count(data) -> Result<integer, Stage1XrtError>
//     utf16le_code_unit_count(data) -> Result<integer, Stage1XrtError>
//
//   UTF-16 shared:
//     utf16_encoded_byte_length(data) -> Result<integer, Stage1XrtError>
//     utf16_scalar_byte_length(code) -> Result<integer, Stage1XrtError>
//
//   UTF-32LE (identical BE surface with the utf32be_ prefix):
//     utf32le_encode_scalar(code) -> Result<Bytes, Stage1XrtError>
//     utf32le_encode_utf8(data) -> Result<Bytes, Stage1XrtError>
//     utf32le_encode_string(text) -> Result<Bytes, Stage1XrtError>
//     utf32le_decode_at(data, offset)
//       -> Result<Stage1XrtEncodingDecoded, Stage1XrtError>
//     utf32le_decode(data) -> Result<[integer], Stage1XrtError>
//     utf32le_to_utf8(data) -> Result<Bytes, Stage1XrtError>
//     utf32le_to_string(data) -> Result<string, Stage1XrtError>
//     utf32le_validate(data) -> Result<unit, Stage1XrtError>
//     utf32le_is_valid(data) -> boolean
//     utf32le_scalar_count(data) -> Result<integer, Stage1XrtError>
//
//   UTF-32 shared:
//     utf32_encoded_byte_length(data) -> Result<integer, Stage1XrtError>
//
//   ASCII (UTF-8 <-> ASCII bytes):
//     ascii_encode_utf8(data) -> Result<Bytes, Stage1XrtError>
//     ascii_encode_string(text) -> Result<Bytes, Stage1XrtError>
//     ascii_decode(data) -> Result<[integer], Stage1XrtError>
//     ascii_to_utf8(data) -> Result<Bytes, Stage1XrtError>
//     ascii_to_string(data) -> Result<string, Stage1XrtError>
//     ascii_validate(data) -> Result<unit, Stage1XrtError>
//     ascii_is_valid(data) -> boolean
//     ascii_encoded_byte_length(data) -> Result<integer, Stage1XrtError>
//
//   Latin-1 (ISO/IEC 8859-1; U+0000..U+00FF <-> byte 0x00..0xFF):
//     latin1_encode_utf8(data) -> Result<Bytes, Stage1XrtError>
//     latin1_encode_string(text) -> Result<Bytes, Stage1XrtError>
//     latin1_decode(data) -> Result<[integer], Stage1XrtError>
//     latin1_to_utf8(data) -> Result<Bytes, Stage1XrtError>
//     latin1_to_string(data) -> Result<string, Stage1XrtError>
//     latin1_validate(data) -> Result<unit, Stage1XrtError>
//     latin1_is_valid(data) -> boolean
//     latin1_encoded_byte_length(data) -> Result<integer, Stage1XrtError>
//
//   Consistency / UTF-8 helpers:
//     utf8_scalar_count(data) -> Result<integer, Stage1XrtError>
//
// Semantics and rules:
//   - Endianness: LE writes the low byte first; BE writes the high byte
//     first.  No BOM is written or consumed; a leading U+FEFF is an ordinary
//     scalar.  UTF-16 and UTF-32 output lengths are always multiples of 2 and
//     4 bytes respectively.
//   - UTF-16 encode maps each Unicode scalar to one BMP code unit or a
//     surrogate pair (high 0xD800..0xDBFF, low 0xDC00..0xDFFF) for
//     U+10000..U+10FFFF.  Invalid scalars (negative, > U+10FFFF, surrogates)
//     return Result.error.
//   - UTF-16 strict decode rejects odd/truncated code units, truncated
//     surrogate pairs, unpaired high surrogates followed by a non-low unit,
//     and lone low surrogates with Result.error naming the byte offset.
//     decode_at consumes 2 bytes for BMP scalars and 4 for pairs; offsets are
//     byte offsets and are checked before any addition or indexing.
//   - UTF-16 lossy decode replaces each unpaired surrogate code unit with one
//     U+FFFD and advances 2 bytes (so a high surrogate followed by a non-low
//     unit yields U+FFFD and the next unit is processed normally), and
//     replaces a trailing odd byte with one U+FFFD.  It never fails.
//     to_utf8_lossy / to_string_lossy convert that scalar stream to valid
//     UTF-8 and only return Result.error on output-size overflow.
//   - UTF-32 encode maps each scalar to 4 bytes.  Strict decode rejects
//     truncated code units, surrogate code points U+D800..U+DFFF, and values
//     above U+10FFFF with Result.error.  There is no UTF-32 lossy mode.
//   - ASCII encode requires every scalar <= U+007F; decode/validate require
//     every byte <= 0x7F.  Violations return Result.error with the byte offset.
//   - Latin-1 encode requires every scalar <= U+00FF; higher scalars return
//     Result.error.  Every byte 0x00..0xFF is a valid Latin-1 character, so
//     latin1_decode, latin1_to_utf8, latin1_to_string, latin1_validate, and
//     latin1_is_valid are total and never fail (Result.ok / true).
//   - *_encoded_byte_length(data) takes strict UTF-8 Bytes and computes the
//     encoded output byte length without allocating (2/4 bytes per UTF-16
//     scalar, 4 per UTF-32 scalar, 1 per Latin-1/ASCII scalar); it errors on
//     invalid or non-encodable input and guards the accumulated size against
//     signed 64-bit overflow.
//   - utf16le_scalar_count / utf16be_scalar_count validate the UTF-16 byte
//     stream and count scalars (a surrogate pair counts once);
//     utf16le_code_unit_count / utf16be_code_unit_count validate and count
//     2-byte code units.
//   - utf8_scalar_count(data) strictly validates UTF-8 and returns the scalar
//     count, matching the scalar counts of the encoded UTF-16/UTF-32 forms.
//
// Explicit limitations:
//   - Wired into the pure-X runtime assembly (Round 3); not yet wired into the C runtime, compiler, or stdlib.
//   - No BOM detection/insertion, no stateful streaming encoder/decoder, no
//     lossy encoding from invalid scalar values, and no WTF-8/surrogatepass
//     mode.
//   - No UTF-32 lossy decode helpers (strict only, per scope).
//   - No CESU-8, UTF-7, UTF-1, Shift-JIS, GBK, or other legacy code pages.
//   - Strings are UTF-8 by construction; *_encode_string converts through
//     stage1_xrt.string_to_bytes (O(n) copy) and only fails on malformed
//     internal bytes or non-encodable scalars.
//   - The prototype buffer is list-backed; encoded sizes are checked for
//     signed 64-bit overflow but memory exhaustion is not recoverable.
//   - Single-threaded and stateless; every function is a pure function of its
//     arguments (no shared mutable state between calls).

module stage1_xrt_encoding

import bytes
import stage1_xrt

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_ENCODING_REPLACEMENT = 65533
constant STAGE1_XRT_ENCODING_MAX_SCALAR = 1114111
constant STAGE1_XRT_ENCODING_SURROGATE_MIN = 55296
constant STAGE1_XRT_ENCODING_SURROGATE_MAX = 57343
constant STAGE1_XRT_ENCODING_HIGH_SURROGATE_MAX = 56319
constant STAGE1_XRT_ENCODING_LOW_SURROGATE_MIN = 56320
constant STAGE1_XRT_ENCODING_ASCII_MAX = 127
constant STAGE1_XRT_ENCODING_LATIN1_MAX = 255
constant STAGE1_XRT_ENCODING_INT64_MAX = 9223372036854775807

// ---------------------------------------------------------------- types

record Stage1XrtEncodingDecoded {
    codepoint: integer,
    width: integer,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_encoding_internal_byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: byte_value) => { return byte_value & 255 }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_xrt_encoding_internal_error(detail: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_encoding: " + detail)
}

function stage1_xrt_encoding_internal_invalid_scalar_error(context: string, code: integer) -> Stage1XrtError {
    if code >= STAGE1_XRT_ENCODING_SURROGATE_MIN and code <= STAGE1_XRT_ENCODING_SURROGATE_MAX then {
        return stage1_xrt_encoding_internal_error(
            context + ": surrogate code point U+" + stage1_xrt.hex_u64(code, true, 4))
    }
    return stage1_xrt_encoding_internal_error(
        context + ": code point " + stage1_xrt.i64_to_string(code)
        + " is outside 0.." + stage1_xrt.i64_to_string(STAGE1_XRT_ENCODING_MAX_SCALAR))
}

function stage1_xrt_encoding_internal_invalid_utf8_error(offset: integer) -> Stage1XrtError {
    return stage1_xrt_encoding_internal_error(
        "invalid UTF-8 at byte " + stage1_xrt.i64_to_string(offset))
}

// Strict UTF-8 decode at a caller-validated offset (0 <= offset < length),
// mapping stage1_xrt's error to this module's deterministic prefix.
function stage1_xrt_encoding_internal_decode_utf8_at(data: Bytes, offset: integer) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError> {
    when stage1_xrt.utf8_decode_strict_at(data, offset) is {
        Result.ok(value: scalar) => { return Result.ok(value: scalar) }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_xrt_encoding_internal_invalid_utf8_error(offset))
        }
    }
    return Result.error(problem: stage1_xrt_encoding_internal_invalid_utf8_error(offset))
}

function stage1_xrt_encoding_internal_bytes_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    let mutable buf = stage1_xrt.buf_new(0)
    stage1_xrt.buf_append_bytes(buf, data)
    return stage1_xrt.buf_to_string(buf)
}

// ---------------------------------------------------------------- scalar validation

function stage1_xrt_encoding_is_valid_scalar(code: integer) -> boolean {
    if code < 0 or code > STAGE1_XRT_ENCODING_MAX_SCALAR then {
        return false
    }
    if code >= STAGE1_XRT_ENCODING_SURROGATE_MIN and code <= STAGE1_XRT_ENCODING_SURROGATE_MAX then {
        return false
    }
    return true
}

function stage1_xrt_encoding_is_ascii_scalar(code: integer) -> boolean {
    return code >= 0 and code <= STAGE1_XRT_ENCODING_ASCII_MAX
}

function stage1_xrt_encoding_is_latin1_scalar(code: integer) -> boolean {
    return code >= 0 and code <= STAGE1_XRT_ENCODING_LATIN1_MAX
}

function stage1_xrt_encoding_utf16_is_high_surrogate(unit: integer) -> boolean {
    return unit >= STAGE1_XRT_ENCODING_SURROGATE_MIN and unit <= STAGE1_XRT_ENCODING_HIGH_SURROGATE_MAX
}

function stage1_xrt_encoding_utf16_is_low_surrogate(unit: integer) -> boolean {
    return unit >= STAGE1_XRT_ENCODING_LOW_SURROGATE_MIN and unit <= STAGE1_XRT_ENCODING_SURROGATE_MAX
}

function stage1_xrt_encoding_utf16_is_surrogate(unit: integer) -> boolean {
    return unit >= STAGE1_XRT_ENCODING_SURROGATE_MIN and unit <= STAGE1_XRT_ENCODING_SURROGATE_MAX
}

// ---------------------------------------------------------------- endian primitives

// Callers guarantee offset >= 0 and offset + 1 < bytes.length(data).
function stage1_xrt_encoding_internal_read_u16(data: Bytes, offset: integer, big_endian: boolean) -> integer {
    let b0 = stage1_xrt_encoding_internal_byte_at(data, offset)
    let b1 = stage1_xrt_encoding_internal_byte_at(data, offset + 1)
    if big_endian then {
        return (b0 << 8) | b1
    }
    return b0 | (b1 << 8)
}

function stage1_xrt_encoding_internal_append_u16(mutable buf: Stage1XrtBuffer, unit: integer, big_endian: boolean) {
    if big_endian then {
        stage1_xrt.buf_append_byte(buf, (unit >> 8) & 255)
        stage1_xrt.buf_append_byte(buf, unit & 255)
    } else {
        stage1_xrt.buf_append_byte(buf, unit & 255)
        stage1_xrt.buf_append_byte(buf, (unit >> 8) & 255)
    }
    return
}

// Callers guarantee offset >= 0 and offset + 3 < bytes.length(data).
function stage1_xrt_encoding_internal_read_u32(data: Bytes, offset: integer, big_endian: boolean) -> integer {
    let b0 = stage1_xrt_encoding_internal_byte_at(data, offset)
    let b1 = stage1_xrt_encoding_internal_byte_at(data, offset + 1)
    let b2 = stage1_xrt_encoding_internal_byte_at(data, offset + 2)
    let b3 = stage1_xrt_encoding_internal_byte_at(data, offset + 3)
    if big_endian then {
        return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

function stage1_xrt_encoding_internal_append_u32(mutable buf: Stage1XrtBuffer, value: integer, big_endian: boolean) {
    if big_endian then {
        stage1_xrt.buf_append_byte(buf, (value >> 24) & 255)
        stage1_xrt.buf_append_byte(buf, (value >> 16) & 255)
        stage1_xrt.buf_append_byte(buf, (value >> 8) & 255)
        stage1_xrt.buf_append_byte(buf, value & 255)
    } else {
        stage1_xrt.buf_append_byte(buf, value & 255)
        stage1_xrt.buf_append_byte(buf, (value >> 8) & 255)
        stage1_xrt.buf_append_byte(buf, (value >> 16) & 255)
        stage1_xrt.buf_append_byte(buf, (value >> 24) & 255)
    }
    return
}

// ---------------------------------------------------------------- UTF-16 internals

function stage1_xrt_encoding_internal_utf16_append_scalar(mutable buf: Stage1XrtBuffer, code: integer, big_endian: boolean) {
    if code <= 65535 then {
        stage1_xrt_encoding_internal_append_u16(buf, code, big_endian)
    } else {
        let adjusted = code - 65536
        let high = STAGE1_XRT_ENCODING_SURROGATE_MIN + (adjusted >> 10)
        let low = STAGE1_XRT_ENCODING_LOW_SURROGATE_MIN + (adjusted & 1023)
        stage1_xrt_encoding_internal_append_u16(buf, high, big_endian)
        stage1_xrt_encoding_internal_append_u16(buf, low, big_endian)
    }
    return
}

function stage1_xrt_encoding_internal_utf16_encode_scalar(code: integer, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    if not stage1_xrt_encoding_is_valid_scalar(code) then {
        return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(label + " encode", code))
    }
    let mutable buf = stage1_xrt.buf_new(0)
    stage1_xrt_encoding_internal_utf16_append_scalar(buf, code, big_endian)
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf16_encode_utf8(data: Bytes, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if not stage1_xrt_encoding_is_valid_scalar(scalar.codepoint) then {
                    return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(label + " encode", scalar.codepoint))
                }
                let mutable width = 2
                if scalar.codepoint > 65535 then {
                    width = 4
                }
                if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - width then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " encode: output byte length overflow"))
                }
                stage1_xrt_encoding_internal_utf16_append_scalar(buf, scalar.codepoint, big_endian)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf16_decode_at(data: Bytes, offset: integer, big_endian: boolean, label: string) -> Result<Stage1XrtEncodingDecoded, Stage1XrtError> {
    let count = bytes.length(data)
    // Range-check the caller offset before any addition or indexing so
    // INT64_MIN / INT64_MAX cannot overflow.
    if offset < 0 or offset >= count then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: offset " + stage1_xrt.i64_to_string(offset)
            + " is out of range for byte length " + stage1_xrt.i64_to_string(count)))
    }
    if offset > count - 2 then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: truncated code unit at byte offset " + stage1_xrt.i64_to_string(offset)))
    }
    let first = stage1_xrt_encoding_internal_read_u16(data, offset, big_endian)
    if stage1_xrt_encoding_utf16_is_high_surrogate(first) then {
        if offset > count - 4 then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                label + " decode: truncated surrogate pair at byte offset " + stage1_xrt.i64_to_string(offset)))
        }
        let second = stage1_xrt_encoding_internal_read_u16(data, offset + 2, big_endian)
        if not stage1_xrt_encoding_utf16_is_low_surrogate(second) then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                label + " decode: unpaired high surrogate U+" + stage1_xrt.hex_u64(first, true, 4)
                + " followed by U+" + stage1_xrt.hex_u64(second, true, 4)
                + " at byte offset " + stage1_xrt.i64_to_string(offset)))
        }
        let code = 65536 + ((first - STAGE1_XRT_ENCODING_SURROGATE_MIN) << 10) + (second - STAGE1_XRT_ENCODING_LOW_SURROGATE_MIN)
        return Result.ok(value: Stage1XrtEncodingDecoded(codepoint: code, width: 4))
    }
    if stage1_xrt_encoding_utf16_is_low_surrogate(first) then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: unexpected low surrogate U+" + stage1_xrt.hex_u64(first, true, 4)
            + " at byte offset " + stage1_xrt.i64_to_string(offset)))
    }
    return Result.ok(value: Stage1XrtEncodingDecoded(codepoint: first, width: 2))
}

function stage1_xrt_encoding_internal_utf16_decode(data: Bytes, big_endian: boolean, label: string) -> Result<[integer], Stage1XrtError> {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf16_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                out.push(scalar.codepoint)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: out)
}

function stage1_xrt_encoding_internal_utf16_decode_lossy(data: Bytes, big_endian: boolean) -> [integer] {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable offset = 0
    while offset < count {
        if offset > count - 2 then {
            // Trailing odd byte: one replacement, consume the remainder.
            out.push(STAGE1_XRT_ENCODING_REPLACEMENT)
            offset = count
        } else {
            let first = stage1_xrt_encoding_internal_read_u16(data, offset, big_endian)
            if stage1_xrt_encoding_utf16_is_high_surrogate(first) then {
                if offset <= count - 4 then {
                    let second = stage1_xrt_encoding_internal_read_u16(data, offset + 2, big_endian)
                    if stage1_xrt_encoding_utf16_is_low_surrogate(second) then {
                        let code = 65536 + ((first - STAGE1_XRT_ENCODING_SURROGATE_MIN) << 10) + (second - STAGE1_XRT_ENCODING_LOW_SURROGATE_MIN)
                        out.push(code)
                        offset += 4
                    } else {
                        out.push(STAGE1_XRT_ENCODING_REPLACEMENT)
                        offset += 2
                    }
                } else {
                    out.push(STAGE1_XRT_ENCODING_REPLACEMENT)
                    offset += 2
                }
            } else if stage1_xrt_encoding_utf16_is_low_surrogate(first) then {
                out.push(STAGE1_XRT_ENCODING_REPLACEMENT)
                offset += 2
            } else {
                out.push(first)
                offset += 2
            }
        }
    }
    return out
}

function stage1_xrt_encoding_internal_utf16_validate(data: Bytes, big_endian: boolean, label: string) -> Result<unit, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf16_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => { offset += scalar.width }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: ())
}

function stage1_xrt_encoding_internal_utf16_scalar_count(data: Bytes, big_endian: boolean, label: string) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable scalars = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf16_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                if scalars >= STAGE1_XRT_ENCODING_INT64_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " scalar count: count overflow"))
                }
                scalars += 1
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: scalars)
}

function stage1_xrt_encoding_internal_utf16_code_unit_count(data: Bytes, big_endian: boolean, label: string) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable units = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf16_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                let width_units = scalar.width / 2
                if units > STAGE1_XRT_ENCODING_INT64_MAX - width_units then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " code unit count: count overflow"))
                }
                units += width_units
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: units)
}

function stage1_xrt_encoding_internal_utf16_to_utf8(data: Bytes, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf16_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                let width = stage1_xrt.utf8_encoded_width(scalar.codepoint)
                if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - width then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " to_utf8: output byte length overflow"))
                }
                stage1_xrt.utf8_encode_into(buf, scalar.codepoint)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf16_to_string(data: Bytes, big_endian: boolean, label: string) -> Result<string, Stage1XrtError> {
    when stage1_xrt_encoding_internal_utf16_to_utf8(data, big_endian, label) is {
        Result.ok(value: utf8_data) => { return stage1_xrt_encoding_internal_bytes_to_string(utf8_data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_encoding_internal_error(label + " to_string: unreachable"))
}

function stage1_xrt_encoding_internal_utf16_to_utf8_lossy(data: Bytes, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    let scalars = stage1_xrt_encoding_internal_utf16_decode_lossy(data, big_endian)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable index = 0
    while index < scalars.length() {
        let code = scalars[index]
        let width = stage1_xrt.utf8_encoded_width(code)
        if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - width then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                label + " to_utf8_lossy: output byte length overflow"))
        }
        stage1_xrt.utf8_encode_into(buf, code)
        index += 1
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf16_to_string_lossy(data: Bytes, big_endian: boolean, label: string) -> Result<string, Stage1XrtError> {
    when stage1_xrt_encoding_internal_utf16_to_utf8_lossy(data, big_endian, label) is {
        Result.ok(value: utf8_data) => { return stage1_xrt_encoding_internal_bytes_to_string(utf8_data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_encoding_internal_error(label + " to_string_lossy: unreachable"))
}

// ---------------------------------------------------------------- UTF-16LE public

function stage1_xrt_encoding_utf16le_encode_scalar(code: integer) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_encode_scalar(code, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_encode_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_encode_utf8(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_encode_string(text: string) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_encode_utf8(stage1_xrt.string_to_bytes(text), false, "utf16le")
}

function stage1_xrt_encoding_utf16le_decode_at(data: Bytes, offset: integer) -> Result<Stage1XrtEncodingDecoded, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_decode_at(data, offset, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_decode(data: Bytes) -> Result<[integer], Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_decode(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_decode_lossy(data: Bytes) -> [integer] {
    return stage1_xrt_encoding_internal_utf16_decode_lossy(data, false)
}

function stage1_xrt_encoding_utf16le_to_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_utf8(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_string(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_to_utf8_lossy(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_utf8_lossy(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_to_string_lossy(data: Bytes) -> Result<string, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_string_lossy(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_validate(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_is_valid(data: Bytes) -> boolean {
    when stage1_xrt_encoding_internal_utf16_validate(data, false, "utf16le") is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_xrt_encoding_utf16le_scalar_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_scalar_count(data, false, "utf16le")
}

function stage1_xrt_encoding_utf16le_code_unit_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_code_unit_count(data, false, "utf16le")
}

// ---------------------------------------------------------------- UTF-16BE public

function stage1_xrt_encoding_utf16be_encode_scalar(code: integer) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_encode_scalar(code, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_encode_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_encode_utf8(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_encode_string(text: string) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_encode_utf8(stage1_xrt.string_to_bytes(text), true, "utf16be")
}

function stage1_xrt_encoding_utf16be_decode_at(data: Bytes, offset: integer) -> Result<Stage1XrtEncodingDecoded, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_decode_at(data, offset, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_decode(data: Bytes) -> Result<[integer], Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_decode(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_decode_lossy(data: Bytes) -> [integer] {
    return stage1_xrt_encoding_internal_utf16_decode_lossy(data, true)
}

function stage1_xrt_encoding_utf16be_to_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_utf8(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_string(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_to_utf8_lossy(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_utf8_lossy(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_to_string_lossy(data: Bytes) -> Result<string, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_to_string_lossy(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_validate(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_is_valid(data: Bytes) -> boolean {
    when stage1_xrt_encoding_internal_utf16_validate(data, true, "utf16be") is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_xrt_encoding_utf16be_scalar_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_scalar_count(data, true, "utf16be")
}

function stage1_xrt_encoding_utf16be_code_unit_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf16_code_unit_count(data, true, "utf16be")
}

// ---------------------------------------------------------------- UTF-16 shared

// Encoded UTF-16 byte length of strict UTF-8 input (2 bytes per BMP scalar,
// 4 bytes per supplementary scalar), without allocating.  Endianness does not
// change the length.
function stage1_xrt_encoding_utf16_encoded_byte_length(data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable total = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if not stage1_xrt_encoding_is_valid_scalar(scalar.codepoint) then {
                    return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(
                        "utf16 encoded byte length", scalar.codepoint))
                }
                let mutable width = 2
                if scalar.codepoint > 65535 then {
                    width = 4
                }
                if total > STAGE1_XRT_ENCODING_INT64_MAX - width then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "utf16 encoded byte length: size overflow"))
                }
                total += width
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: total)
}

function stage1_xrt_encoding_utf16_scalar_byte_length(code: integer) -> Result<integer, Stage1XrtError> {
    if not stage1_xrt_encoding_is_valid_scalar(code) then {
        return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(
            "utf16 scalar byte length", code))
    }
    if code <= 65535 then {
        return Result.ok(value: 2)
    }
    return Result.ok(value: 4)
}

// ---------------------------------------------------------------- UTF-32 internals

function stage1_xrt_encoding_internal_utf32_encode_scalar(code: integer, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    if not stage1_xrt_encoding_is_valid_scalar(code) then {
        return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(label + " encode", code))
    }
    let mutable buf = stage1_xrt.buf_new(0)
    stage1_xrt_encoding_internal_append_u32(buf, code, big_endian)
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf32_encode_utf8(data: Bytes, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if not stage1_xrt_encoding_is_valid_scalar(scalar.codepoint) then {
                    return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(label + " encode", scalar.codepoint))
                }
                if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - 4 then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " encode: output byte length overflow"))
                }
                stage1_xrt_encoding_internal_append_u32(buf, scalar.codepoint, big_endian)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf32_decode_at(data: Bytes, offset: integer, big_endian: boolean, label: string) -> Result<Stage1XrtEncodingDecoded, Stage1XrtError> {
    let count = bytes.length(data)
    // Range-check the caller offset before any addition or indexing so
    // INT64_MIN / INT64_MAX cannot overflow.
    if offset < 0 or offset >= count then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: offset " + stage1_xrt.i64_to_string(offset)
            + " is out of range for byte length " + stage1_xrt.i64_to_string(count)))
    }
    if offset > count - 4 then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: truncated code unit at byte offset " + stage1_xrt.i64_to_string(offset)))
    }
    let code = stage1_xrt_encoding_internal_read_u32(data, offset, big_endian)
    if code >= STAGE1_XRT_ENCODING_SURROGATE_MIN and code <= STAGE1_XRT_ENCODING_SURROGATE_MAX then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: surrogate code point U+" + stage1_xrt.hex_u64(code, true, 4)
            + " at byte offset " + stage1_xrt.i64_to_string(offset)))
    }
    if code > STAGE1_XRT_ENCODING_MAX_SCALAR then {
        return Result.error(problem: stage1_xrt_encoding_internal_error(
            label + " decode: code point U+" + stage1_xrt.hex_u64(code, true, 4)
            + " above U+10FFFF at byte offset " + stage1_xrt.i64_to_string(offset)))
    }
    return Result.ok(value: Stage1XrtEncodingDecoded(codepoint: code, width: 4))
}

function stage1_xrt_encoding_internal_utf32_decode(data: Bytes, big_endian: boolean, label: string) -> Result<[integer], Stage1XrtError> {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf32_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                out.push(scalar.codepoint)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: out)
}

function stage1_xrt_encoding_internal_utf32_validate(data: Bytes, big_endian: boolean, label: string) -> Result<unit, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf32_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => { offset += scalar.width }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: ())
}

function stage1_xrt_encoding_internal_utf32_scalar_count(data: Bytes, big_endian: boolean, label: string) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable scalars = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf32_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                if scalars >= STAGE1_XRT_ENCODING_INT64_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " scalar count: count overflow"))
                }
                scalars += 1
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: scalars)
}

function stage1_xrt_encoding_internal_utf32_to_utf8(data: Bytes, big_endian: boolean, label: string) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_utf32_decode_at(data, offset, big_endian, label) is {
            Result.ok(value: scalar) => {
                let width = stage1_xrt.utf8_encoded_width(scalar.codepoint)
                if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - width then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        label + " to_utf8: output byte length overflow"))
                }
                stage1_xrt.utf8_encode_into(buf, scalar.codepoint)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_internal_utf32_to_string(data: Bytes, big_endian: boolean, label: string) -> Result<string, Stage1XrtError> {
    when stage1_xrt_encoding_internal_utf32_to_utf8(data, big_endian, label) is {
        Result.ok(value: utf8_data) => { return stage1_xrt_encoding_internal_bytes_to_string(utf8_data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_encoding_internal_error(label + " to_string: unreachable"))
}

// ---------------------------------------------------------------- UTF-32LE public

function stage1_xrt_encoding_utf32le_encode_scalar(code: integer) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_encode_scalar(code, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_encode_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_encode_utf8(data, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_encode_string(text: string) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_encode_utf8(stage1_xrt.string_to_bytes(text), false, "utf32le")
}

function stage1_xrt_encoding_utf32le_decode_at(data: Bytes, offset: integer) -> Result<Stage1XrtEncodingDecoded, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_decode_at(data, offset, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_decode(data: Bytes) -> Result<[integer], Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_decode(data, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_to_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_to_utf8(data, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_to_string(data, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_validate(data, false, "utf32le")
}

function stage1_xrt_encoding_utf32le_is_valid(data: Bytes) -> boolean {
    when stage1_xrt_encoding_internal_utf32_validate(data, false, "utf32le") is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_xrt_encoding_utf32le_scalar_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_scalar_count(data, false, "utf32le")
}

// ---------------------------------------------------------------- UTF-32BE public

function stage1_xrt_encoding_utf32be_encode_scalar(code: integer) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_encode_scalar(code, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_encode_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_encode_utf8(data, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_encode_string(text: string) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_encode_utf8(stage1_xrt.string_to_bytes(text), true, "utf32be")
}

function stage1_xrt_encoding_utf32be_decode_at(data: Bytes, offset: integer) -> Result<Stage1XrtEncodingDecoded, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_decode_at(data, offset, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_decode(data: Bytes) -> Result<[integer], Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_decode(data, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_to_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_to_utf8(data, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_to_string(data, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_validate(data, true, "utf32be")
}

function stage1_xrt_encoding_utf32be_is_valid(data: Bytes) -> boolean {
    when stage1_xrt_encoding_internal_utf32_validate(data, true, "utf32be") is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_xrt_encoding_utf32be_scalar_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    return stage1_xrt_encoding_internal_utf32_scalar_count(data, true, "utf32be")
}

// ---------------------------------------------------------------- UTF-32 shared

// Encoded UTF-32 byte length of strict UTF-8 input (4 bytes per scalar),
// without allocating.  Endianness does not change the length.
function stage1_xrt_encoding_utf32_encoded_byte_length(data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable total = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if not stage1_xrt_encoding_is_valid_scalar(scalar.codepoint) then {
                    return Result.error(problem: stage1_xrt_encoding_internal_invalid_scalar_error(
                        "utf32 encoded byte length", scalar.codepoint))
                }
                if total > STAGE1_XRT_ENCODING_INT64_MAX - 4 then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "utf32 encoded byte length: size overflow"))
                }
                total += 4
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: total)
}

// ---------------------------------------------------------------- ASCII

function stage1_xrt_encoding_ascii_encode_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if scalar.codepoint > STAGE1_XRT_ENCODING_ASCII_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "ascii encode: code point U+" + stage1_xrt.hex_u64(scalar.codepoint, true, 4)
                        + " at byte offset " + stage1_xrt.i64_to_string(offset)
                        + " is not ASCII"))
                }
                if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - 1 then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "ascii encode: output byte length overflow"))
                }
                stage1_xrt.buf_append_byte(buf, scalar.codepoint)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_ascii_encode_string(text: string) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_ascii_encode_utf8(stage1_xrt.string_to_bytes(text))
}

function stage1_xrt_encoding_ascii_decode(data: Bytes) -> Result<[integer], Stage1XrtError> {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        let byte_value = stage1_xrt_encoding_internal_byte_at(data, index)
        if byte_value > STAGE1_XRT_ENCODING_ASCII_MAX then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                "ascii decode: byte 0x" + stage1_xrt.hex_u64(byte_value, false, 2)
                + " at byte offset " + stage1_xrt.i64_to_string(index)
                + " is not ASCII"))
        }
        out.push(byte_value)
        index += 1
    }
    return Result.ok(value: out)
}

function stage1_xrt_encoding_ascii_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable index = 0
    while index < count {
        let byte_value = stage1_xrt_encoding_internal_byte_at(data, index)
        if byte_value > STAGE1_XRT_ENCODING_ASCII_MAX then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                "ascii validate: byte 0x" + stage1_xrt.hex_u64(byte_value, false, 2)
                + " at byte offset " + stage1_xrt.i64_to_string(index)
                + " is not ASCII"))
        }
        index += 1
    }
    return Result.ok(value: ())
}

function stage1_xrt_encoding_ascii_is_valid(data: Bytes) -> boolean {
    when stage1_xrt_encoding_ascii_validate(data) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_xrt_encoding_ascii_to_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    when stage1_xrt_encoding_ascii_validate(data) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable index = 0
    while index < count {
        if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - 1 then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                "ascii to_utf8: output byte length overflow"))
        }
        stage1_xrt.buf_append_byte(buf, stage1_xrt_encoding_internal_byte_at(data, index))
        index += 1
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_ascii_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    when stage1_xrt_encoding_ascii_to_utf8(data) is {
        Result.ok(value: utf8_data) => { return stage1_xrt_encoding_internal_bytes_to_string(utf8_data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_encoding_internal_error("ascii to_string: unreachable"))
}

function stage1_xrt_encoding_ascii_encoded_byte_length(data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable total = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if scalar.codepoint > STAGE1_XRT_ENCODING_ASCII_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "ascii encoded byte length: code point U+"
                        + stage1_xrt.hex_u64(scalar.codepoint, true, 4)
                        + " at byte offset " + stage1_xrt.i64_to_string(offset)
                        + " is not ASCII"))
                }
                if total > STAGE1_XRT_ENCODING_INT64_MAX - 1 then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "ascii encoded byte length: size overflow"))
                }
                total += 1
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: total)
}

// ---------------------------------------------------------------- Latin-1

function stage1_xrt_encoding_latin1_encode_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable offset = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if scalar.codepoint > STAGE1_XRT_ENCODING_LATIN1_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "latin1 encode: code point U+" + stage1_xrt.hex_u64(scalar.codepoint, true, 4)
                        + " at byte offset " + stage1_xrt.i64_to_string(offset)
                        + " is not encodable in Latin-1"))
                }
                if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - 1 then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "latin1 encode: output byte length overflow"))
                }
                stage1_xrt.buf_append_byte(buf, scalar.codepoint)
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_latin1_encode_string(text: string) -> Result<Bytes, Stage1XrtError> {
    return stage1_xrt_encoding_latin1_encode_utf8(stage1_xrt.string_to_bytes(text))
}

// Every byte 0x00..0xFF maps to the same Unicode scalar U+0000..U+00FF, so
// this conversion is total; the Result shape matches the other encodings.
function stage1_xrt_encoding_latin1_decode(data: Bytes) -> Result<[integer], Stage1XrtError> {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(stage1_xrt_encoding_internal_byte_at(data, index))
        index += 1
    }
    return Result.ok(value: out)
}

function stage1_xrt_encoding_latin1_to_utf8(data: Bytes) -> Result<Bytes, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(0)
    let mutable index = 0
    while index < count {
        let byte_value = stage1_xrt_encoding_internal_byte_at(data, index)
        let mutable width = 1
        if byte_value > 127 then {
            width = 2
        }
        if stage1_xrt.buf_length(buf) > STAGE1_XRT_ENCODING_INT64_MAX - width then {
            return Result.error(problem: stage1_xrt_encoding_internal_error(
                "latin1 to_utf8: output byte length overflow"))
        }
        stage1_xrt.utf8_encode_into(buf, byte_value)
        index += 1
    }
    return Result.ok(value: stage1_xrt.buf_to_bytes(buf))
}

function stage1_xrt_encoding_latin1_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    when stage1_xrt_encoding_latin1_to_utf8(data) is {
        Result.ok(value: utf8_data) => { return stage1_xrt_encoding_internal_bytes_to_string(utf8_data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_xrt_encoding_internal_error("latin1 to_string: unreachable"))
}

// Latin-1 accepts every byte value 0x00..0xFF, so validation is total.
function stage1_xrt_encoding_latin1_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    return Result.ok(value: ())
}

function stage1_xrt_encoding_latin1_is_valid(data: Bytes) -> boolean {
    return true
}

function stage1_xrt_encoding_latin1_encoded_byte_length(data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable total = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if scalar.codepoint > STAGE1_XRT_ENCODING_LATIN1_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "latin1 encoded byte length: code point U+"
                        + stage1_xrt.hex_u64(scalar.codepoint, true, 4)
                        + " at byte offset " + stage1_xrt.i64_to_string(offset)
                        + " is not encodable in Latin-1"))
                }
                if total > STAGE1_XRT_ENCODING_INT64_MAX - 1 then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "latin1 encoded byte length: size overflow"))
                }
                total += 1
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: total)
}

// ---------------------------------------------------------------- UTF-8 consistency

function stage1_xrt_encoding_utf8_scalar_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable scalars = 0
    while offset < count {
        when stage1_xrt_encoding_internal_decode_utf8_at(data, offset) is {
            Result.ok(value: scalar) => {
                if scalars >= STAGE1_XRT_ENCODING_INT64_MAX then {
                    return Result.error(problem: stage1_xrt_encoding_internal_error(
                        "utf8 scalar count: count overflow"))
                }
                scalars += 1
                offset += scalar.width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: scalars)
}
