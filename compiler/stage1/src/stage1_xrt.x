// X stage1 runtime-core pure-X helpers (module stage1_xrt)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone foundation for a future
// X-implemented runtime substrate (moving away from the embedded C runtime).
// Nothing in the compiler, stage1 self-hosting compiler, or stdlib imports it
// yet; it is only exercised by `compiler/stage1/tests/xrt_module_smoke.x`,
// `compiler/stage1/tests/xrt_ext_smoke.x`, and
// `compiler/stage1/tests/xrt_string_smoke.x`.
//
// Design constraints:
//   - Pure X source only (no C changes, no third-party dependencies).
//   - Uses the existing `bytes`/`math` stdlib surface for the Bytes boundary
//     and wrapping arithmetic; the growable buffer itself is backed by an
//     ordinary `[integer]` list with an explicit geometric capacity so a
//     future runtime can swap the backing store without changing callers.
//   - Deterministic and allocation-conscious: fixed growth policy (minimum 16,
//     then doubling) and no dependency on hash-map ordering, locale, or time.
//
// Public API (qualified as stage1_xrt.<name>):
//
//   UTF-8 scalars (0..0x10FFFF, surrogates rejected; invalid encode input is
//   normalized to U+FFFD, matching runtime x_utf8_encode):
//     utf8_is_continuation(byte) -> boolean
//     utf8_is_valid_scalar(code) -> boolean
//     utf8_normalize_scalar(code) -> integer
//     utf8_encoded_width(code) -> integer                    // 1..4 (normalized)
//     utf8_encode_scalar(code) -> [integer]                  // UTF-8 bytes
//     utf8_encode_into(mutable buf, code)                    // append bytes
//     utf8_decode_at(data, offset) -> Stage1XrtUtf8Decode    // runtime-shaped
//     utf8_decode_strict_at(data, offset) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError>
//     utf8_decode_lossy(data) -> [integer]                   // U+FFFD per bad group
//     utf8_validate(data) -> Result<unit, Stage1XrtError>
//     utf8_is_valid(data) -> boolean
//     utf8_count(data) -> integer                            // runtime x_utf8_len shape
//     utf8_valid_scalar_count(data) -> Result<integer, Stage1XrtError>
//     utf8_validation_error_offset(data) -> integer          // -1 when valid
//     utf8_scalar_at(data, scalar_index) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError>
//     utf8_scalar_length(data) -> integer                    // x_utf8_len shape
//     utf8_byte_offset(data, scalar_index) -> integer        // x_utf8_offset shape
//     utf8_byte_length_text(text) -> integer
//     string_to_bytes(text) -> Bytes
//
//   String primitives (X strings are immutable UTF-8; scalar indices count
//   Unicode scalar values, byte offsets count UTF-8 bytes, and Result errors
//   replace runtime panics):
//     string_byte_length(text) -> integer                    // no NUL terminator
//     string_scalar_length(text) -> integer
//     string_is_empty(text) -> boolean
//     string_byte_offset(text, scalar_index) -> integer      // x_utf8_offset shape
//     string_scalar_at(text, scalar_index) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError>
//     string_substring(text, start, end) -> Result<string, Stage1XrtError>
//                                                            // scalar [start, end)
//     string_byte_slice(text, start_byte, end_byte) -> Result<string, Stage1XrtError>
//     bytes_byte_slice(data, start_byte, end_byte) -> Result<string, Stage1XrtError>
//     bytes_substring(data, start, end) -> Result<string, Stage1XrtError>
//     string_concat(a, b) -> string
//     string_join(items, separator = "") -> string
//     string_repeat(text, count) -> Result<string, Stage1XrtError>
//     bytes_find(data, needle) -> Option<integer>            // byte offset
//     bytes_contains(data, needle) -> boolean
//     bytes_starts_with(data, prefix) -> boolean
//     bytes_ends_with(data, suffix) -> boolean
//     string_find(haystack, needle) -> Option<integer>       // scalar index
//     string_contains(haystack, needle) -> boolean
//     string_starts_with(text, prefix) -> boolean
//     string_ends_with(text, suffix) -> boolean
//     string_compare(a, b) -> integer                        // -1 / 0 / 1
//     string_equal(a, b) -> boolean
//
//   UTF-8 counting difference: utf8_count and utf8_scalar_length match runtime
//   x_utf8_len and count bytes whose top bits are not `10` (continuation
//   bytes).  For valid UTF-8 this equals the Unicode scalar count; for
//   malformed input it is only a structural estimate (lone 0x80 counts 0,
//   overlong C0 80 counts 1, truncated E2 82 counts 1).  The strict variant
//   utf8_valid_scalar_count validates first, returns an error on the first
//   malformed sequence, and otherwise returns the true scalar count.
//   utf8_scalar_at uses runtime x_utf8_offset scalar boundaries and then
//   strict-decodes that sequence; malformed sequences and out-of-range
//   indices return Result.error.
//
//   Growable byte buffer (record Stage1XrtBuffer):
//     buf_new(capacity = 0) -> Stage1XrtBuffer
//     buf_capacity(buf) / buf_length(buf) / buf_is_empty(buf)
//     buf_reserve(mutable buf, additional)
//     buf_clear(mutable buf)
//     buf_truncate(mutable buf, new_length) -> boolean       // false leaves intact
//     buf_append_byte(mutable buf, value)                    // value & 0xFF
//     buf_append_bytes(mutable buf, data: Bytes)
//     buf_append_string(mutable buf, text: string)           // UTF-8 bytes
//     buf_append_string_bytes(mutable buf, text: string)     // same, explicit name
//     buf_append_ascii(mutable buf, text: string) -> boolean // atomic; false if non-ASCII
//     buf_append_utf8_scalar(mutable buf, code)              // same as utf8_encode_into
//     buf_append_u64(mutable buf, value)                     // decimal ASCII, bit pattern
//     buf_append_i64(mutable buf, value)                     // decimal ASCII, signed
//     buf_append_hex(mutable buf, value, uppercase = false, min_width = 1)
//     buf_append_hex_u64(...) / buf_append_hex_i64(...)
//     buf_byte_at(buf, index) -> Option<integer>
//     buf_set_byte(mutable buf, index, value) -> boolean
//     buf_to_bytes(buf) -> Bytes
//     buf_to_string(buf) -> Result<string, Stage1XrtError>   // strict UTF-8
//     buf_append_i32_le / buf_append_i32_be
//     buf_append_i64_le / buf_append_i64_be
//
//   Endian integer reads from Bytes (Result error on short/out-of-range):
//     read_u32_le / read_u32_be / read_i32_le / read_i32_be
//     read_i64_le / read_i64_be
//
//   Decimal and hexadecimal text conversion:
//     i64_to_string(value) -> string                         // full signed range
//     u64_to_string(value) -> string                         // unsigned bit pattern
//     hex_u64(value, uppercase = false, min_width = 1) -> string
//     hex_i64(value, uppercase = false, min_width = 1) -> string
//     i64_parse(text) -> Result<integer, Stage1XrtError>     // strict decimal
//     u64_parse(text) -> Result<integer, Stage1XrtError>     // unsigned decimal
//
//   ASCII byte helpers:
//     ascii_to_lower(byte) -> integer                        // masks to 0..255
//     ascii_to_upper(byte) -> integer
//
//   Byte comparison and FNV-1a hashes (32-bit unsigned 0..0xFFFFFFFF, 64-bit
//   signed bit pattern to match runtime/hash conventions; streaming update
//   helpers included; existing `state` parameters are seeds):
//     bytes_equal(a, b) -> boolean
//     bytes_compare(a, b) -> integer                         // -1 / 0 / 1
//     fnv1a32_byte(state, byte) / fnv1a64_byte(state, byte)
//     fnv1a32_update(state, data) / fnv1a64_update(state, data)
//     fnv1a32_bytes_seed(seed, data) / fnv1a64_bytes_seed(seed, data)
//     fnv1a32_bytes(data) / fnv1a64_bytes(data)
//     fnv1a32_scalar(state, code) / fnv1a64_scalar(state, code)
//     fnv1a32_string_seed(seed, text) / fnv1a64_string_seed(seed, text)
//     fnv1a32_string(text) / fnv1a64_string(text)
//
// Unsigned 64-bit convention: X `integer` is signed 64-bit.  Functions whose
// name contains `u64` interpret the integer's two's-complement bit pattern as
// an unsigned 64-bit value, so -1 represents 0xFFFFFFFFFFFFFFFF (matching
// limits.UINT32_MAX/FNV64 conventions).  For example:
//   u64_to_string(-1) == "18446744073709551615"
//   u64_to_string(INT64_MIN) == "9223372036854775808"
//   i64_to_string(INT64_MIN) == "-9223372036854775808"
//   hex_u64(-1) == "ffffffffffffffff"; hex_u64(255, false, 4) == "00ff"
//   hex_i64(-1) == "-1"; hex_i64(-255, false, 4) == "-00ff"
//   hex_i64(INT64_MIN) == "-8000000000000000"
// Hex output is lowercase by default (uppercase = true selects A-F), minimal
// significant digits by default, left zero-padded to min_width (clamped to
// 1..16 digits), and has no `0x` prefix.  buf_append_hex is an alias for
// buf_append_hex_u64 (raw 64-bit bit pattern); buf_append_hex_i64 writes a
// leading '-' for negative values plus magnitude digits.  buf_append_u64 and
// buf_append_i64 are decimal ASCII; they are distinct from buf_append_i64_le
// and buf_append_i64_be, which write fixed-width binary integer fields.
//
// i64_parse / u64_parse accept an optional leading '+' or '-' (u64 rejects
// '-'), at least one ASCII decimal digit, and no whitespace, underscores, or
// base prefixes; leading zeros are accepted.  Out-of-range values and
// malformed input return Result.error with a deterministic message.
// u64_parse returns the two's-complement bit pattern in an integer.
//
// UTF-8 decode compatibility (observed in compiler/lib/runtime_source.ml):
//   runtime x_utf8_decode_at groups structurally looking sequences and falls
//   back to `(codepoint = b0, width = 1)` when the lead/continuation shape is
//   incomplete; it does not reject overlong forms, surrogates, or values above
//   U+10FFFF.  stage1_xrt.utf8_decode_at reproduces exactly those
//   (codepoint, width) results and adds `valid`, which is true only for a
//   minimal, scalar-valued UTF-8 sequence.  Callers that need strictness use
//   utf8_decode_strict_at / utf8_validate; utf8_decode_lossy replaces each
//   runtime-grouped malformed sequence with U+FFFD and advances by its width.
//   utf8_scalar_length / utf8_byte_offset match x_utf8_len / x_utf8_offset
//   byte-for-byte.
//
// String primitive semantics:
//   - Lengths and indices count Unicode scalars unless a name says `_byte`.
//     Byte lengths exclude any trailing NUL terminator; X strings may contain
//     embedded NULs and are never truncated at them.
//   - Slicing is half-open [start, end).  Scalar slices require
//     0 <= start <= end <= scalar count.  Byte slices require
//     0 <= start_byte <= end_byte <= byte length and both offsets must fall on
//     UTF-8 scalar boundaries; bytes_byte_slice also strict-validates the
//     selected range.  Reversed, negative, out-of-range, split-sequence,
//     malformed and oversized requests return Result.error with a deterministic
//     message.
//   - string_compare is unsigned byte-lexicographic (runtime x_compare_vals),
//     which for valid UTF-8 equals Unicode scalar code point order.
//     string_equal is content equality, matching runtime string equality.
//   - string_find returns a scalar index (Option.none when absent; an empty
//     needle yields Some(0)).  bytes_find returns a byte offset with the same
//     empty-needle rule.
//   - string_starts_with / string_ends_with / string_contains / string_find
//     operate on UTF-8 bytes; for valid UTF-8 this is equivalent to scalar
//     matching because a valid UTF-8 needle can only match at a scalar
//     boundary.
//   - string_repeat returns Result.error for negative counts and for results
//     above STAGE1_XRT_STRING_MAX_REPEAT_BYTES (16 MiB); a non-negative repeat
//     of the empty string always returns "" (even for huge counts).
//   - No Unicode normalization, case folding, or grapheme clustering is
//     performed: combining marks, emoji ZWJ sequences and embedded NULs are
//     ordinary scalar sequences.
//
// Explicit limitations:
//   - Buffer capacity is bounded by available memory/geometric doubling; there
//     is no shared-growth alias protection or thread safety (stage1 is
//     single-threaded).  Stage1XrtBuffer fields (data, length) are invariants
//     established by buf_new; callers must not construct or mutate them
//     outside this API.  A reservation whose length is at/above
//     INT64_HALF_MAX or cannot be represented in a signed 64-bit integer is
//     ignored as a no-op; memory exhaustion is not recoverable.
//   - buf_truncate keeps allocated capacity and does not zero discarded bytes;
//     bytes beyond the logical length are never exposed by buf_byte_at,
//     buf_to_bytes, or buf_to_string.
//   - The endian integer append helpers write the low 32/64 bits (two's
//     complement) and do not range-check; reads return Result errors on
//     insufficient bytes.
//   - Decimal/hex formatting and parsing are strict ASCII, locale-independent,
//     and do not accept whitespace, underscores, or prefixes.  Parse errors
//     and overflow return Result.error; formatting is total for every integer.
//   - No string reconstruction from arbitrary Bytes here except buf_to_string
//     (strict UTF-8 validated); string_to_bytes only encodes an existing valid
//     X string (see stdlib utf8 / bytes.to_string for more conversions).
//   - FNV-1 (non-1a) and 128-bit variants are intentionally omitted.
//   - String helpers convert through Bytes and the list-backed buffer, so
//     string operations are O(n) copies/allocs rather than zero-copy views.
//     bytes_byte_slice validates only the selected range (plus the boundary
//     checks against continuation bytes at the selected offsets), not the
//     whole input buffer.
//   - string_repeat caps output at STAGE1_XRT_STRING_MAX_REPEAT_BYTES (16 MiB)
//     because the prototype buffer is list-backed; larger repeats return
//     Result.error instead of risking memory exhaustion.

module stage1_xrt

import bytes
import math

// ---------------------------------------------------------------- types

record Stage1XrtError {
    message: string,
}

record Stage1XrtUtf8Decode {
    codepoint: integer,
    width: integer,
    valid: boolean,
}

record Stage1XrtUtf8Scalar {
    codepoint: integer,
    width: integer,
}

record Stage1XrtBuffer {
    data: [integer],
    length: integer,
}

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_UTF8_REPLACEMENT = 65533
constant STAGE1_XRT_BUF_MIN_CAPACITY = 16
constant STAGE1_XRT_INT64_MAX = 9223372036854775807
constant STAGE1_XRT_INT64_MIN = -9223372036854775807 - 1
constant STAGE1_XRT_INT64_HALF_MAX = 4611686018427387903
// 2^32, used to split 64-bit values into two 32-bit limbs.
constant STAGE1_XRT_U32_RANGE = 4294967296

// Upper bound for a single string_repeat result; the prototype buffer is
// list-backed, so larger results would be prohibitively expensive.
constant STAGE1_XRT_STRING_MAX_REPEAT_BYTES = 16777216

constant STAGE1_XRT_FNV_OFFSET_32 = 2166136261
constant STAGE1_XRT_FNV_PRIME_32 = 16777619
// 0xcbf29ce484222325 as a signed 64-bit pattern.
constant STAGE1_XRT_FNV_OFFSET_64 = -3750763034362895579
constant STAGE1_XRT_FNV_PRIME_64 = 1099511628211

// ---------------------------------------------------------------- byte access

// Reads one byte from Bytes after bounds have been checked, or returns 0.
function stage1_xrt_byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: byte_value) => {
            return byte_value & 255
        }
        Option.none => {
            return 0
        }
    }
    return 0
}

// ---------------------------------------------------------------- byte comparison

// Stable content equality over unsigned byte values (0..255).
function stage1_xrt_bytes_equal(a: Bytes, b: Bytes) -> boolean {
    let a_length = bytes.length(a)
    let b_length = bytes.length(b)
    if a_length != b_length then {
        return false
    }
    let mutable index = 0
    while index < a_length {
        if stage1_xrt_byte_at(a, index) != stage1_xrt_byte_at(b, index) then {
            return false
        }
        index += 1
    }
    return true
}

// Unsigned lexicographic comparison: -1 when a < b, 0 when equal, 1 when a > b.
function stage1_xrt_bytes_compare(a: Bytes, b: Bytes) -> integer {
    let a_length = bytes.length(a)
    let b_length = bytes.length(b)
    let mutable common = a_length
    if b_length < common then {
        common = b_length
    }
    let mutable index = 0
    while index < common {
        let left = stage1_xrt_byte_at(a, index)
        let right = stage1_xrt_byte_at(b, index)
        if left < right then {
            return -1
        }
        if left > right then {
            return 1
        }
        index += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

// ---------------------------------------------------------------- UTF-8 scalars

function stage1_xrt_utf8_is_continuation(byte: integer) -> boolean {
    return byte >= 128 and byte <= 191
}

// Valid Unicode scalar value: 0..0x10FFFF excluding UTF-16 surrogates.
function stage1_xrt_utf8_is_valid_scalar(code: integer) -> boolean {
    if code < 0 or code > 1114111 then {
        return false
    }
    if code >= 55296 and code <= 57343 then {
        return false
    }
    return true
}

// Invalid code points become U+FFFD, matching runtime x_utf8_encode.
function stage1_xrt_utf8_normalize_scalar(code: integer) -> integer {
    if stage1_xrt_utf8_is_valid_scalar(code) then {
        return code
    }
    return STAGE1_XRT_UTF8_REPLACEMENT
}

// UTF-8 byte width after normalization: 1, 2, 3 or 4.
function stage1_xrt_utf8_encoded_width(code: integer) -> integer {
    let cp = stage1_xrt_utf8_normalize_scalar(code)
    if cp < 128 then {
        return 1
    }
    if cp < 2048 then {
        return 2
    }
    if cp < 65536 then {
        return 3
    }
    return 4
}

// Encodes one scalar (or U+FFFD for invalid input) as a fresh byte list.
function stage1_xrt_utf8_encode_scalar(code: integer) -> [integer] {
    let cp = stage1_xrt_utf8_normalize_scalar(code)
    let mutable out: [integer] = []
    if cp < 128 then {
        out.push(cp)
    } else if cp < 2048 then {
        out.push(192 | (cp >> 6))
        out.push(128 | (cp & 63))
    } else if cp < 65536 then {
        out.push(224 | (cp >> 12))
        out.push(128 | ((cp >> 6) & 63))
        out.push(128 | (cp & 63))
    } else {
        out.push(240 | (cp >> 18))
        out.push(128 | ((cp >> 12) & 63))
        out.push(128 | ((cp >> 6) & 63))
        out.push(128 | (cp & 63))
    }
    return out
}

// ---------------------------------------------------------------- growable buffer

function stage1_xrt_buf_new(capacity: integer = 0) -> Stage1XrtBuffer {
    let mutable count = capacity
    if count < 0 then {
        count = 0
    }
    let mutable data: [integer] = []
    let mutable index = 0
    while index < count {
        data.push(0)
        index += 1
    }
    return Stage1XrtBuffer(data: data, length: 0)
}

function stage1_xrt_buf_capacity(buf: Stage1XrtBuffer) -> integer {
    return buf.data.length()
}

function stage1_xrt_buf_length(buf: Stage1XrtBuffer) -> integer {
    return buf.length
}

function stage1_xrt_buf_is_empty(buf: Stage1XrtBuffer) -> boolean {
    return buf.length == 0
}

// Ensures room for `additional` more bytes.  Capacity starts at 16 when it has
// to grow from zero and then doubles, so repeated single-byte appends are
// amortized O(1) instead of O(n^2).
function stage1_xrt_buf_reserve(mutable buf: Stage1XrtBuffer, additional: integer) {
    if additional <= 0 then {
        return
    }
    // Guard the length sum against signed 64-bit overflow.  Reservations that
    // cannot be represented (or are at/above the doubling limit) are left as
    // no-ops rather than wrapping; append helpers still grow incrementally.
    if additional >= STAGE1_XRT_INT64_HALF_MAX then {
        return
    }
    if buf.length < 0 or buf.length > STAGE1_XRT_INT64_MAX - additional then {
        return
    }
    let need = buf.length + additional
    if need >= STAGE1_XRT_INT64_HALF_MAX then {
        return
    }
    let current = buf.data.length()
    if need <= current then {
        return
    }
    let mutable next_capacity = current
    if next_capacity < STAGE1_XRT_BUF_MIN_CAPACITY then {
        next_capacity = STAGE1_XRT_BUF_MIN_CAPACITY
    }
    while next_capacity < need {
        if next_capacity > STAGE1_XRT_INT64_HALF_MAX then {
            next_capacity = need
        } else {
            next_capacity = next_capacity * 2
        }
    }
    let mutable index = current
    while index < next_capacity {
        buf.data.push(0)
        index += 1
    }
    return
}

// Drops logical contents but keeps the allocated capacity for reuse.
function stage1_xrt_buf_clear(mutable buf: Stage1XrtBuffer) {
    buf.length = 0
    return
}

// Shrinks the logical length to new_length without releasing capacity.  Fails
// with false and leaves the buffer unchanged unless 0 <= new_length <= length.
function stage1_xrt_buf_truncate(mutable buf: Stage1XrtBuffer, new_length: integer) -> boolean {
    if new_length < 0 or new_length > buf.length then {
        return false
    }
    buf.length = new_length
    return true
}

// Appends one byte; values are masked to 0..255.
function stage1_xrt_buf_append_byte(mutable buf: Stage1XrtBuffer, value: integer) {
    stage1_xrt_buf_reserve(buf, 1)
    let index = buf.length
    buf.data[index] = value & 255
    buf.length = index + 1
    return
}

function stage1_xrt_buf_append_bytes(mutable buf: Stage1XrtBuffer, data: Bytes) {
    let count = bytes.length(data)
    if count <= 0 then {
        return
    }
    stage1_xrt_buf_reserve(buf, count)
    let mutable index = 0
    while index < count {
        buf.data[buf.length] = stage1_xrt_byte_at(data, index) & 255
        buf.length += 1
        index += 1
    }
    return
}

function stage1_xrt_buf_byte_at(buf: Stage1XrtBuffer, index: integer) -> Option<integer> {
    if index < 0 or index >= buf.length then {
        return Option.none
    }
    return Option.some(value: buf.data[index] & 255)
}

function stage1_xrt_buf_set_byte(mutable buf: Stage1XrtBuffer, index: integer, value: integer) -> boolean {
    if index < 0 or index >= buf.length then {
        return false
    }
    buf.data[index] = value & 255
    return true
}

function stage1_xrt_buf_to_bytes(buf: Stage1XrtBuffer) -> Bytes {
    let out = bytes.new(buf.length)
    let data = buf.data
    let mutable index = 0
    while index < buf.length {
        bytes.append(out, data[index] & 255)
        index += 1
    }
    return out
}

// Converts buffer contents to a string, validating strict UTF-8 (no overlong
// forms, surrogates, or code points above U+10FFFF).  Result.error leaves the
// buffer untouched and reports a deterministic message.
function stage1_xrt_buf_to_string(buf: Stage1XrtBuffer) -> Result<string, Stage1XrtError> {
    let data = stage1_xrt_buf_to_bytes(buf)
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            return Result.ok(value: text)
        }
        Result.error(problem: _) => {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: buffer bytes are not valid UTF-8"))
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt: buffer bytes are not valid UTF-8"))
}

// ---------------------------------------------------------------- UTF-8 with buffers

function stage1_xrt_utf8_encode_into(mutable buf: Stage1XrtBuffer, code: integer) {
    let cp = stage1_xrt_utf8_normalize_scalar(code)
    if cp < 128 then {
        stage1_xrt_buf_append_byte(buf, cp)
    } else if cp < 2048 then {
        stage1_xrt_buf_append_byte(buf, 192 | (cp >> 6))
        stage1_xrt_buf_append_byte(buf, 128 | (cp & 63))
    } else if cp < 65536 then {
        stage1_xrt_buf_append_byte(buf, 224 | (cp >> 12))
        stage1_xrt_buf_append_byte(buf, 128 | ((cp >> 6) & 63))
        stage1_xrt_buf_append_byte(buf, 128 | (cp & 63))
    } else {
        stage1_xrt_buf_append_byte(buf, 240 | (cp >> 18))
        stage1_xrt_buf_append_byte(buf, 128 | ((cp >> 12) & 63))
        stage1_xrt_buf_append_byte(buf, 128 | ((cp >> 6) & 63))
        stage1_xrt_buf_append_byte(buf, 128 | (cp & 63))
    }
    return
}

// Same as utf8_encode_into: appends the UTF-8 bytes of one scalar, mapping
// invalid code points to U+FFFD.
function stage1_xrt_buf_append_utf8_scalar(mutable buf: Stage1XrtBuffer, code: integer) {
    stage1_xrt_utf8_encode_into(buf, code)
    return
}

function stage1_xrt_buf_append_string(mutable buf: Stage1XrtBuffer, text: string) {
    let count = text.length()
    let mutable index = 0
    while index < count {
        stage1_xrt_utf8_encode_into(buf, text[index] as integer)
        index += 1
    }
    return
}

// Explicit-name alias for buf_append_string: appends the UTF-8 bytes of text.
function stage1_xrt_buf_append_string_bytes(mutable buf: Stage1XrtBuffer, text: string) {
    stage1_xrt_buf_append_string(buf, text)
    return
}

function stage1_xrt_string_to_bytes(text: string) -> Bytes {
    let capacity = text.length()
    let mutable buf = stage1_xrt_buf_new(capacity)
    stage1_xrt_buf_append_string(buf, text)
    return stage1_xrt_buf_to_bytes(buf)
}

// ---------------------------------------------------------------- ASCII helpers

// Masks to a byte (0..255) and maps ASCII 'A'..'Z' (65..90) to 'a'..'z'.
function stage1_xrt_ascii_to_lower(byte: integer) -> integer {
    let value = byte & 255
    if value >= 65 and value <= 90 then {
        return value + 32
    }
    return value
}

// Masks to a byte (0..255) and maps ASCII 'a'..'z' (97..122) to 'A'..'Z'.
function stage1_xrt_ascii_to_upper(byte: integer) -> integer {
    let value = byte & 255
    if value >= 97 and value <= 122 then {
        return value - 32
    }
    return value
}

// Caller passes a nibble in 0..15.
function stage1_xrt_internal_hex_digit_code(nibble: integer, uppercase: boolean) -> integer {
    if nibble < 10 then {
        return 48 + nibble
    }
    if uppercase then {
        return 65 + nibble - 10
    }
    return 97 + nibble - 10
}

// Appends text as ASCII bytes.  Atomic: if any scalar is above 0x7F the buffer
// is left unchanged and false is returned; otherwise returns true.
function stage1_xrt_buf_append_ascii(mutable buf: Stage1XrtBuffer, text: string) -> boolean {
    let count = text.length()
    let mutable index = 0
    while index < count {
        if (text[index] as integer) > 127 then {
            return false
        }
        index += 1
    }
    index = 0
    while index < count {
        stage1_xrt_buf_append_byte(buf, text[index] as integer)
        index += 1
    }
    return true
}

// ---------------------------------------------------------------- decimal/hex append helpers

// Appends the decimal digits of the unsigned 64-bit value whose two's
// complement bit pattern is `value` (negative inputs represent 2^64 + value).
function stage1_xrt_buf_append_u64(mutable buf: Stage1XrtBuffer, value: integer) {
    let mutable hi = (value >> 32) & 4294967295
    let mutable lo = value & 4294967295
    if hi == 0 and lo == 0 then {
        stage1_xrt_buf_append_byte(buf, 48)
        return
    }
    let mutable digits: [integer] = []
    while hi != 0 or lo != 0 {
        // (hi * 2^32 + lo) / 10: rem fits in signed 64-bit (max < 10 * 2^32).
        let rem = (hi % 10) * STAGE1_XRT_U32_RANGE + lo
        let digit = rem % 10
        digits.push(48 + digit)
        hi = hi / 10
        lo = rem / 10
    }
    let mutable index = digits.length() - 1
    while index >= 0 {
        stage1_xrt_buf_append_byte(buf, digits[index])
        index -= 1
    }
    return
}

// Appends the signed decimal representation of value (including INT64_MIN).
function stage1_xrt_buf_append_i64(mutable buf: Stage1XrtBuffer, value: integer) {
    if value < 0 then {
        stage1_xrt_buf_append_byte(buf, 45)
        // Wrapping negate yields the exact unsigned magnitude bit pattern,
        // including 0x8000000000000000 for INT64_MIN.
        stage1_xrt_buf_append_u64(buf, math.wrapping_negate(value))
        return
    }
    stage1_xrt_buf_append_u64(buf, value)
    return
}

// Appends lowercase/uppercase hexadecimal digits of the unsigned 64-bit bit
// pattern of value.  Minimal significant digits; min_width is clamped to
// 1..16 and left-pads with zeros (no "0x" prefix).
function stage1_xrt_buf_append_hex_u64(mutable buf: Stage1XrtBuffer, value: integer, uppercase: boolean = false, min_width: integer = 1) {
    let mutable width = min_width
    if width < 1 then {
        width = 1
    }
    if width > 16 then {
        width = 16
    }
    let mutable top = 15
    while top > 0 and ((value >> (top * 4)) & 15) == 0 {
        top -= 1
    }
    let mutable count = top + 1
    if count < width then {
        count = width
    }
    let mutable position = count - 1
    while position >= 0 {
        let nibble = (value >> (position * 4)) & 15
        stage1_xrt_buf_append_byte(buf, stage1_xrt_internal_hex_digit_code(nibble, uppercase))
        position -= 1
    }
    return
}

// Alias for buf_append_hex_u64: hexadecimal of the raw 64-bit bit pattern.
function stage1_xrt_buf_append_hex(mutable buf: Stage1XrtBuffer, value: integer, uppercase: boolean = false, min_width: integer = 1) {
    stage1_xrt_buf_append_hex_u64(buf, value, uppercase, min_width)
    return
}

// Appends signed hexadecimal: '-' plus the magnitude digits for negative
// values, then magnitude digits (min_width applies to the digits, 1..16).
function stage1_xrt_buf_append_hex_i64(mutable buf: Stage1XrtBuffer, value: integer, uppercase: boolean = false, min_width: integer = 1) {
    if value < 0 then {
        stage1_xrt_buf_append_byte(buf, 45)
        stage1_xrt_buf_append_hex_u64(buf, math.wrapping_negate(value), uppercase, min_width)
        return
    }
    stage1_xrt_buf_append_hex_u64(buf, value, uppercase, min_width)
    return
}

// Only called on buffers known to contain valid UTF-8/ASCII text.
function stage1_xrt_internal_buf_to_ascii_string(buf: Stage1XrtBuffer) -> string {
    when stage1_xrt_buf_to_string(buf) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

// ---------------------------------------------------------------- decimal/hex string conversion

function stage1_xrt_i64_to_string(value: integer) -> string {
    let mutable buf = stage1_xrt_buf_new(24)
    stage1_xrt_buf_append_i64(buf, value)
    return stage1_xrt_internal_buf_to_ascii_string(buf)
}

function stage1_xrt_u64_to_string(value: integer) -> string {
    let mutable buf = stage1_xrt_buf_new(24)
    stage1_xrt_buf_append_u64(buf, value)
    return stage1_xrt_internal_buf_to_ascii_string(buf)
}

function stage1_xrt_hex_u64(value: integer, uppercase: boolean = false, min_width: integer = 1) -> string {
    let mutable buf = stage1_xrt_buf_new(16)
    stage1_xrt_buf_append_hex_u64(buf, value, uppercase, min_width)
    return stage1_xrt_internal_buf_to_ascii_string(buf)
}

function stage1_xrt_hex_i64(value: integer, uppercase: boolean = false, min_width: integer = 1) -> string {
    let mutable buf = stage1_xrt_buf_new(17)
    stage1_xrt_buf_append_hex_i64(buf, value, uppercase, min_width)
    return stage1_xrt_internal_buf_to_ascii_string(buf)
}

// ---------------------------------------------------------------- decimal parsing

// Strict decimal signed 64-bit parse: optional leading '+'/'-', one or more
// ASCII digits, no whitespace/underscores/prefixes; leading zeros accepted.
function stage1_xrt_i64_parse(text: string) -> Result<integer, Stage1XrtError> {
    let length = text.length()
    if length == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: i64 parse: empty input"))
    }
    let mutable pos = 0
    let mutable negative = false
    let first = text[0] as integer
    if first == 43 or first == 45 then {
        negative = first == 45
        pos = 1
    }
    if pos >= length then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: i64 parse: no digits"))
    }
    // Accumulate the negative magnitude so INT64_MIN is representable.
    let mutable acc = 0
    let mutable digits = 0
    while pos < length {
        let code = text[pos] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: i64 parse: invalid digit at index " + string(pos)))
        }
        let digit = code - 48
        if acc < (STAGE1_XRT_INT64_MIN + digit) / 10 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: i64 parse: integer out of range"))
        }
        acc = acc * 10 - digit
        digits += 1
        pos += 1
    }
    if digits == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: i64 parse: no digits"))
    }
    if not negative then {
        if acc == STAGE1_XRT_INT64_MIN then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: i64 parse: integer out of range"))
        }
        return Result.ok(value: -acc)
    }
    return Result.ok(value: acc)
}

// Strict decimal unsigned 64-bit parse: optional leading '+', one or more
// ASCII digits, no sign '-', no whitespace/underscores/prefixes.  Returns the
// two's-complement signed bit pattern (max 18446744073709551615 -> -1).
function stage1_xrt_u64_parse(text: string) -> Result<integer, Stage1XrtError> {
    let length = text.length()
    if length == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: u64 parse: empty input"))
    }
    let mutable pos = 0
    if (text[0] as integer) == 43 then {
        pos = 1
    }
    if pos >= length then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: u64 parse: no digits"))
    }
    // Two 32-bit limbs: value = hi * 2^32 + lo.
    let mutable hi = 0
    let mutable lo = 0
    let mutable digits = 0
    while pos < length {
        let code = text[pos] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: u64 parse: invalid digit at index " + string(pos)))
        }
        let digit = code - 48
        let lo_product = lo * 10 + digit
        let carry = lo_product / STAGE1_XRT_U32_RANGE
        let new_lo = lo_product % STAGE1_XRT_U32_RANGE
        let hi_product = hi * 10 + carry
        if hi_product >= STAGE1_XRT_U32_RANGE then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: u64 parse: integer out of range"))
        }
        hi = hi_product
        lo = new_lo
        digits += 1
        pos += 1
    }
    if digits == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: u64 parse: no digits"))
    }
    if hi >= 2147483648 then {
        let signed_hi = hi - STAGE1_XRT_U32_RANGE
        return Result.ok(value: signed_hi * STAGE1_XRT_U32_RANGE + lo)
    }
    return Result.ok(value: hi * STAGE1_XRT_U32_RANGE + lo)
}

// Runtime-compatible permissive decode: (codepoint, width) matches
// compiler/lib/runtime_source.ml x_utf8_decode_at.  `valid` is true only for
// minimal, scalar-valued UTF-8.  Out-of-range offsets yield width 0.
function stage1_xrt_utf8_decode_at(data: Bytes, offset: integer) -> Stage1XrtUtf8Decode {
    let count = bytes.length(data)
    if offset < 0 or offset >= count then {
        return Stage1XrtUtf8Decode(codepoint: 0, width: 0, valid: false)
    }
    let b0 = stage1_xrt_byte_at(data, offset)
    if b0 < 128 then {
        return Stage1XrtUtf8Decode(codepoint: b0, width: 1, valid: true)
    }
    if (b0 & 224) == 192 and offset + 1 < count then {
        let b1 = stage1_xrt_byte_at(data, offset + 1)
        if (b1 & 192) == 128 then {
            let cp = ((b0 & 31) << 6) | (b1 & 63)
            let valid = cp >= 128 and stage1_xrt_utf8_is_valid_scalar(cp)
            return Stage1XrtUtf8Decode(codepoint: cp, width: 2, valid: valid)
        }
    }
    if (b0 & 240) == 224 and offset + 2 < count then {
        let b1 = stage1_xrt_byte_at(data, offset + 1)
        let b2 = stage1_xrt_byte_at(data, offset + 2)
        if (b1 & 192) == 128 and (b2 & 192) == 128 then {
            let cp = ((b0 & 15) << 12) | ((b1 & 63) << 6) | (b2 & 63)
            let valid = cp >= 2048 and stage1_xrt_utf8_is_valid_scalar(cp)
            return Stage1XrtUtf8Decode(codepoint: cp, width: 3, valid: valid)
        }
    }
    if (b0 & 248) == 240 and offset + 3 < count then {
        let b1 = stage1_xrt_byte_at(data, offset + 1)
        let b2 = stage1_xrt_byte_at(data, offset + 2)
        let b3 = stage1_xrt_byte_at(data, offset + 3)
        if (b1 & 192) == 128 and (b2 & 192) == 128 and (b3 & 192) == 128 then {
            let cp = ((b0 & 7) << 18) | ((b1 & 63) << 12) | ((b2 & 63) << 6) | (b3 & 63)
            let valid = cp >= 65536 and stage1_xrt_utf8_is_valid_scalar(cp)
            return Stage1XrtUtf8Decode(codepoint: cp, width: 4, valid: valid)
        }
    }
    // Structurally malformed/truncated: runtime returns the lead byte with
    // width 1.
    return Stage1XrtUtf8Decode(codepoint: b0, width: 1, valid: false)
}

function stage1_xrt_utf8_decode_strict_at(data: Bytes, offset: integer) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError> {
    let decoded = stage1_xrt_utf8_decode_at(data, offset)
    if decoded.width == 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: utf8 decode offset " + string(offset) + " is out of range"))
    }
    if not decoded.valid then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: invalid UTF-8 at byte " + string(offset)))
    }
    return Result.ok(value: Stage1XrtUtf8Scalar(codepoint: decoded.codepoint, width: decoded.width))
}

// Decodes all bytes to scalar integers.  Each runtime-grouped malformed
// sequence is replaced by U+FFFD and consumed with its reported width (at
// least one byte), so decoding always terminates and the output is non-empty
// only when the input is non-empty.
function stage1_xrt_utf8_decode_lossy(data: Bytes) -> [integer] {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable offset = 0
    while offset < count {
        let decoded = stage1_xrt_utf8_decode_at(data, offset)
        if decoded.valid then {
            out.push(decoded.codepoint)
            offset += decoded.width
        } else {
            out.push(STAGE1_XRT_UTF8_REPLACEMENT)
            if decoded.width > 0 then {
                offset += decoded.width
            } else {
                offset += 1
            }
        }
    }
    return out
}

function stage1_xrt_utf8_validate(data: Bytes) -> Result<unit, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    while offset < count {
        let decoded = stage1_xrt_utf8_decode_at(data, offset)
        if not decoded.valid then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: invalid UTF-8 at byte " + string(offset)))
        }
        offset += decoded.width
    }
    return Result.ok(value: ())
}

function stage1_xrt_utf8_is_valid(data: Bytes) -> boolean {
    when stage1_xrt_utf8_validate(data) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

// First byte offset of a malformed UTF-8 sequence, or -1 when valid.
function stage1_xrt_utf8_validation_error_offset(data: Bytes) -> integer {
    let count = bytes.length(data)
    let mutable offset = 0
    while offset < count {
        let decoded = stage1_xrt_utf8_decode_at(data, offset)
        if not decoded.valid then {
            return offset
        }
        offset += decoded.width
    }
    return -1
}

// Strict scalar count: validates every sequence and returns Result.error at
// the first malformed sequence.  Unlike utf8_count, never counts invalid or
// overlong/surrogate/truncated bytes as scalars.
function stage1_xrt_utf8_valid_scalar_count(data: Bytes) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    let mutable offset = 0
    let mutable scalars = 0
    while offset < count {
        let decoded = stage1_xrt_utf8_decode_at(data, offset)
        if not decoded.valid then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt: invalid UTF-8 at byte " + string(offset)))
        }
        offset += decoded.width
        scalars += 1
    }
    return Result.ok(value: scalars)
}

// Runtime-shaped scalar count (x_utf8_len): counts non-continuation bytes.
// Prefer utf8_valid_scalar_count when strict validation is required.
function stage1_xrt_utf8_count(data: Bytes) -> integer {
    return stage1_xrt_utf8_scalar_length(data)
}

// Mirrors runtime x_utf8_len: counts bytes that are not continuation bytes.
function stage1_xrt_utf8_scalar_length(data: Bytes) -> integer {
    let count = bytes.length(data)
    let mutable scalars = 0
    let mutable index = 0
    while index < count {
        if (stage1_xrt_byte_at(data, index) & 192) != 128 then {
            scalars += 1
        }
        index += 1
    }
    return scalars
}

// Mirrors runtime x_utf8_offset: byte offset of the given scalar index, or the
// byte length when the index is at/after the end.
function stage1_xrt_utf8_byte_offset(data: Bytes, scalar_index: integer) -> integer {
    let count = bytes.length(data)
    let mutable scalars = 0
    let mutable index = 0
    while index < count {
        if scalars == scalar_index then {
            return index
        }
        index += 1
        while index < count and (stage1_xrt_byte_at(data, index) & 192) == 128 {
            index += 1
        }
        scalars += 1
    }
    return count
}

// Strict decode of the scalar at runtime-shaped scalar index `scalar_index`.
// The byte boundary comes from utf8_byte_offset (x_utf8_offset), then the
// sequence at that boundary is strictly decoded; negative or out-of-range
// indices and malformed sequences return Result.error.
function stage1_xrt_utf8_scalar_at(data: Bytes, scalar_index: integer) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError> {
    if scalar_index < 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: utf8 scalar index " + string(scalar_index) + " is out of range"))
    }
    let count = bytes.length(data)
    let offset = stage1_xrt_utf8_byte_offset(data, scalar_index)
    if offset >= count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: utf8 scalar index " + string(scalar_index) + " is out of range"))
    }
    return stage1_xrt_utf8_decode_strict_at(data, offset)
}

function stage1_xrt_utf8_byte_length_text(text: string) -> integer {
    let count = text.length()
    let mutable total = 0
    let mutable index = 0
    while index < count {
        total += stage1_xrt_utf8_encoded_width(text[index] as integer)
        index += 1
    }
    return total
}

// ---------------------------------------------------------------- byte search

// Byte-oriented substring helpers over Bytes.  An empty needle matches at
// offset 0, and an empty prefix/suffix always matches.
function stage1_xrt_bytes_find(data: Bytes, needle: Bytes) -> Option<integer> {
    let count = bytes.length(data)
    let needle_count = bytes.length(needle)
    if needle_count == 0 then {
        return Option.some(value: 0)
    }
    if needle_count > count then {
        return Option.none
    }
    let limit = count - needle_count
    let mutable start = 0
    while start <= limit {
        let mutable offset = 0
        let mutable matched = true
        while offset < needle_count and matched {
            if stage1_xrt_byte_at(data, start + offset) != stage1_xrt_byte_at(needle, offset) then {
                matched = false
            } else {
                offset += 1
            }
        }
        if matched then {
            return Option.some(value: start)
        }
        start += 1
    }
    return Option.none
}

function stage1_xrt_bytes_contains(data: Bytes, needle: Bytes) -> boolean {
    when stage1_xrt_bytes_find(data, needle) is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function stage1_xrt_bytes_starts_with(data: Bytes, prefix: Bytes) -> boolean {
    let prefix_count = bytes.length(prefix)
    if prefix_count > bytes.length(data) then {
        return false
    }
    let mutable index = 0
    while index < prefix_count {
        if stage1_xrt_byte_at(data, index) != stage1_xrt_byte_at(prefix, index) then {
            return false
        }
        index += 1
    }
    return true
}

function stage1_xrt_bytes_ends_with(data: Bytes, suffix: Bytes) -> boolean {
    let data_count = bytes.length(data)
    let suffix_count = bytes.length(suffix)
    if suffix_count > data_count then {
        return false
    }
    let base = data_count - suffix_count
    let mutable index = 0
    while index < suffix_count {
        if stage1_xrt_byte_at(data, base + index) != stage1_xrt_byte_at(suffix, index) then {
            return false
        }
        index += 1
    }
    return true
}

// Internal strict UTF-8 byte-to-string conversion with a byte-offset error
// message.  Callers pass already bounds-checked data.
function stage1_xrt_internal_bytes_to_string(data: Bytes) -> Result<string, Stage1XrtError> {
    let bad_offset = stage1_xrt_utf8_validation_error_offset(data)
    if bad_offset >= 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: invalid UTF-8 at byte " + string(bad_offset)))
    }
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => { }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt: invalid UTF-8"))
}

// ---------------------------------------------------------------- string slicing

// Byte-range slice [start_byte, end_byte) of arbitrary Bytes, strict-validated
// as UTF-8.  Rejects out-of-range or reversed bounds, offsets that land on a
// continuation byte (splitting a sequence), and invalid UTF-8 in the range.
function stage1_xrt_bytes_byte_slice(data: Bytes, start_byte: integer, end_byte: integer) -> Result<string, Stage1XrtError> {
    let count = bytes.length(data)
    if start_byte < 0 or start_byte > count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: byte slice start " + string(start_byte) + " is out of range 0.." + string(count)))
    }
    if end_byte < 0 or end_byte > count then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: byte slice end " + string(end_byte) + " is out of range 0.." + string(count)))
    }
    if end_byte < start_byte then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: byte slice end " + string(end_byte) + " is before start " + string(start_byte)))
    }
    if start_byte < count and (stage1_xrt_byte_at(data, start_byte) & 192) == 128 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: byte slice start " + string(start_byte) + " splits a UTF-8 sequence"))
    }
    if end_byte < count and (stage1_xrt_byte_at(data, end_byte) & 192) == 128 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: byte slice end " + string(end_byte) + " splits a UTF-8 sequence"))
    }
    let mutable out = stage1_xrt_buf_new(end_byte - start_byte)
    let mutable index = start_byte
    while index < end_byte {
        stage1_xrt_buf_append_byte(out, stage1_xrt_byte_at(data, index))
        index += 1
    }
    return stage1_xrt_internal_bytes_to_string(stage1_xrt_buf_to_bytes(out))
}

// Scalar-index substring [start, end) of strict UTF-8 Bytes.  Validates the
// whole input first, translates scalar bounds to byte offsets, then slices.
function stage1_xrt_bytes_substring(data: Bytes, start: integer, end: integer) -> Result<string, Stage1XrtError> {
    let mutable total = 0
    when stage1_xrt_utf8_valid_scalar_count(data) is {
        Result.ok(value: scalars) => { total = scalars }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if start < 0 or start > total then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: substring start " + string(start) + " is out of range 0.." + string(total)))
    }
    if end < 0 or end > total then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: substring end " + string(end) + " is out of range 0.." + string(total)))
    }
    if end < start then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: substring end " + string(end) + " is before start " + string(start)))
    }
    if start == end then {
        return Result.ok(value: "")
    }
    let start_byte = stage1_xrt_utf8_byte_offset(data, start)
    let end_byte = stage1_xrt_utf8_byte_offset(data, end)
    return stage1_xrt_bytes_byte_slice(data, start_byte, end_byte)
}

// ---------------------------------------------------------------- string primitives

// UTF-8 byte length of a string, excluding any NUL terminator; embedded NULs
// count as one byte each.
function stage1_xrt_string_byte_length(text: string) -> integer {
    return stage1_xrt_utf8_byte_length_text(text)
}

// Unicode scalar length of a string (matches runtime string length()).
function stage1_xrt_string_scalar_length(text: string) -> integer {
    return stage1_xrt_utf8_count(stage1_xrt_string_to_bytes(text))
}

function stage1_xrt_string_is_empty(text: string) -> boolean {
    return stage1_xrt_string_byte_length(text) == 0
}

// Runtime-shaped x_utf8_offset: byte offset of scalar_index, or the byte
// length when the index is at/after the last scalar.
function stage1_xrt_string_byte_offset(text: string, scalar_index: integer) -> integer {
    return stage1_xrt_utf8_byte_offset(stage1_xrt_string_to_bytes(text), scalar_index)
}

// Strict scalar decode at scalar_index; negative/out-of-range indices return
// Result.error (same result shape as utf8_scalar_at).
function stage1_xrt_string_scalar_at(text: string, scalar_index: integer) -> Result<Stage1XrtUtf8Scalar, Stage1XrtError> {
    return stage1_xrt_utf8_scalar_at(stage1_xrt_string_to_bytes(text), scalar_index)
}

// Scalar-index half-open substring [start, end).  On a valid X string the only
// failures are negative, out-of-range, or reversed indices.
function stage1_xrt_string_substring(text: string, start: integer, end: integer) -> Result<string, Stage1XrtError> {
    return stage1_xrt_bytes_substring(stage1_xrt_string_to_bytes(text), start, end)
}

// Byte-range slice [start_byte, end_byte) of a string; offsets that split a
// UTF-8 scalar sequence and out-of-range bounds return Result.error.
function stage1_xrt_string_byte_slice(text: string, start_byte: integer, end_byte: integer) -> Result<string, Stage1XrtError> {
    return stage1_xrt_bytes_byte_slice(stage1_xrt_string_to_bytes(text), start_byte, end_byte)
}

function stage1_xrt_string_concat(a: string, b: string) -> string {
    let total = stage1_xrt_string_byte_length(a) + stage1_xrt_string_byte_length(b)
    let mutable out = stage1_xrt_buf_new(total)
    stage1_xrt_buf_append_string(out, a)
    stage1_xrt_buf_append_string(out, b)
    return stage1_xrt_internal_buf_to_ascii_string(out)
}

// Joins strings with separator (default "") using the growable byte buffer.
function stage1_xrt_string_join(items: [string], separator: string = "") -> string {
    let mutable out = stage1_xrt_buf_new(0)
    let count = items.length()
    let mutable index = 0
    while index < count {
        if index > 0 then {
            stage1_xrt_buf_append_string(out, separator)
        }
        stage1_xrt_buf_append_string(out, items[index])
        index += 1
    }
    return stage1_xrt_internal_buf_to_ascii_string(out)
}

// Repeats text count times.  Negative counts and results above
// STAGE1_XRT_STRING_MAX_REPEAT_BYTES return Result.error; an empty string
// repeated any non-negative number of times returns "".
function stage1_xrt_string_repeat(text: string, count: integer) -> Result<string, Stage1XrtError> {
    if count < 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: string repeat count " + string(count) + " must not be negative"))
    }
    let unit = stage1_xrt_string_byte_length(text)
    if count == 0 or unit == 0 then {
        return Result.ok(value: "")
    }
    if count > STAGE1_XRT_STRING_MAX_REPEAT_BYTES / unit then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: string repeat result exceeds " + string(STAGE1_XRT_STRING_MAX_REPEAT_BYTES) + " bytes"))
    }
    let total = unit * count
    let mutable out = stage1_xrt_buf_new(total)
    let mutable index = 0
    while index < count {
        stage1_xrt_buf_append_string(out, text)
        index += 1
    }
    return stage1_xrt_buf_to_string(out)
}

// Number of scalar starts before byte_offset in data (byte_offset itself is
// expected to be a scalar boundary in valid UTF-8).
function stage1_xrt_internal_scalar_index_at_byte(data: Bytes, byte_offset: integer) -> integer {
    let count = bytes.length(data)
    let mutable limit = byte_offset
    if limit < 0 then {
        limit = 0
    }
    if limit > count then {
        limit = count
    }
    let mutable scalars = 0
    let mutable index = 0
    while index < limit {
        if (stage1_xrt_byte_at(data, index) & 192) != 128 then {
            scalars += 1
        }
        index += 1
    }
    return scalars
}

// Scalar index of the first occurrence of needle in haystack, or Option.none.
// An empty needle yields Some(0).
function stage1_xrt_string_find(haystack: string, needle: string) -> Option<integer> {
    let haystack_bytes = stage1_xrt_string_to_bytes(haystack)
    let needle_bytes = stage1_xrt_string_to_bytes(needle)
    when stage1_xrt_bytes_find(haystack_bytes, needle_bytes) is {
        Option.some(value: byte_offset) => {
            return Option.some(value: stage1_xrt_internal_scalar_index_at_byte(haystack_bytes, byte_offset))
        }
        Option.none => { return Option.none }
    }
    return Option.none
}

function stage1_xrt_string_contains(haystack: string, needle: string) -> boolean {
    return stage1_xrt_bytes_contains(
        stage1_xrt_string_to_bytes(haystack),
        stage1_xrt_string_to_bytes(needle))
}

function stage1_xrt_string_starts_with(text: string, prefix: string) -> boolean {
    return stage1_xrt_bytes_starts_with(
        stage1_xrt_string_to_bytes(text),
        stage1_xrt_string_to_bytes(prefix))
}

function stage1_xrt_string_ends_with(text: string, suffix: string) -> boolean {
    return stage1_xrt_bytes_ends_with(
        stage1_xrt_string_to_bytes(text),
        stage1_xrt_string_to_bytes(suffix))
}

// Lexicographic ordering by unsigned UTF-8 bytes, matching runtime
// x_compare_vals (and, for valid UTF-8, scalar code point order).
function stage1_xrt_string_compare(a: string, b: string) -> integer {
    return stage1_xrt_bytes_compare(
        stage1_xrt_string_to_bytes(a),
        stage1_xrt_string_to_bytes(b))
}

function stage1_xrt_string_equal(a: string, b: string) -> boolean {
    return stage1_xrt_bytes_equal(
        stage1_xrt_string_to_bytes(a),
        stage1_xrt_string_to_bytes(b))
}

// ---------------------------------------------------------------- endian writes

function stage1_xrt_buf_append_i32_le(mutable buf: Stage1XrtBuffer, value: integer) {
    stage1_xrt_buf_append_byte(buf, value & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 8) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 16) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 24) & 255)
    return
}

function stage1_xrt_buf_append_i32_be(mutable buf: Stage1XrtBuffer, value: integer) {
    stage1_xrt_buf_append_byte(buf, (value >> 24) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 16) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 8) & 255)
    stage1_xrt_buf_append_byte(buf, value & 255)
    return
}

function stage1_xrt_buf_append_i64_le(mutable buf: Stage1XrtBuffer, value: integer) {
    stage1_xrt_buf_append_byte(buf, value & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 8) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 16) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 24) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 32) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 40) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 48) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 56) & 255)
    return
}

function stage1_xrt_buf_append_i64_be(mutable buf: Stage1XrtBuffer, value: integer) {
    stage1_xrt_buf_append_byte(buf, (value >> 56) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 48) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 40) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 32) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 24) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 16) & 255)
    stage1_xrt_buf_append_byte(buf, (value >> 8) & 255)
    stage1_xrt_buf_append_byte(buf, value & 255)
    return
}

// ---------------------------------------------------------------- endian reads

// Shared assembly helper; callers validate bounds first.
function stage1_xrt_read_unsigned(data: Bytes, offset: integer, width: integer, big_endian: boolean) -> integer {
    let mutable value = 0
    if big_endian then {
        let mutable index = 0
        while index < width {
            value = (value << 8) | stage1_xrt_byte_at(data, offset + index)
            index += 1
        }
    } else {
        let mutable index = width - 1
        while index >= 0 {
            value = (value << 8) | stage1_xrt_byte_at(data, offset + index)
            index -= 1
        }
    }
    return value
}

function stage1_xrt_read_u32_le(data: Bytes, offset: integer) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if offset < 0 or offset > count - 4 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: read_u32_le needs 4 bytes at offset " + string(offset)))
    }
    return Result.ok(value: stage1_xrt_read_unsigned(data, offset, 4, false))
}

function stage1_xrt_read_u32_be(data: Bytes, offset: integer) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if offset < 0 or offset > count - 4 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: read_u32_be needs 4 bytes at offset " + string(offset)))
    }
    return Result.ok(value: stage1_xrt_read_unsigned(data, offset, 4, true))
}

function stage1_xrt_read_i32_le(data: Bytes, offset: integer) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if offset < 0 or offset > count - 4 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: read_i32_le needs 4 bytes at offset " + string(offset)))
    }
    let raw = stage1_xrt_read_unsigned(data, offset, 4, false)
    if raw >= 2147483648 then {
        return Result.ok(value: raw - 4294967296)
    }
    return Result.ok(value: raw)
}

function stage1_xrt_read_i32_be(data: Bytes, offset: integer) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if offset < 0 or offset > count - 4 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: read_i32_be needs 4 bytes at offset " + string(offset)))
    }
    let raw = stage1_xrt_read_unsigned(data, offset, 4, true)
    if raw >= 2147483648 then {
        return Result.ok(value: raw - 4294967296)
    }
    return Result.ok(value: raw)
}

function stage1_xrt_read_i64_le(data: Bytes, offset: integer) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if offset < 0 or offset > count - 8 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: read_i64_le needs 8 bytes at offset " + string(offset)))
    }
    return Result.ok(value: stage1_xrt_read_unsigned(data, offset, 8, false))
}

function stage1_xrt_read_i64_be(data: Bytes, offset: integer) -> Result<integer, Stage1XrtError> {
    let count = bytes.length(data)
    if offset < 0 or offset > count - 8 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt: read_i64_be needs 8 bytes at offset " + string(offset)))
    }
    return Result.ok(value: stage1_xrt_read_unsigned(data, offset, 8, true))
}

// ---------------------------------------------------------------- FNV-1a hash

function stage1_xrt_fnv1a32_byte(state: integer, byte: integer) -> integer {
    return math.wrapping_mul(state ^ (byte & 255), STAGE1_XRT_FNV_PRIME_32) & 4294967295
}

function stage1_xrt_fnv1a64_byte(state: integer, byte: integer) -> integer {
    return math.wrapping_mul(state ^ (byte & 255), STAGE1_XRT_FNV_PRIME_64)
}

function stage1_xrt_fnv1a32_update(state: integer, data: Bytes) -> integer {
    let mutable hash = state & 4294967295
    let count = bytes.length(data)
    let mutable index = 0
    while index < count {
        hash = stage1_xrt_fnv1a32_byte(hash, stage1_xrt_byte_at(data, index))
        index += 1
    }
    return hash
}

function stage1_xrt_fnv1a64_update(state: integer, data: Bytes) -> integer {
    let mutable hash = state
    let count = bytes.length(data)
    let mutable index = 0
    while index < count {
        hash = stage1_xrt_fnv1a64_byte(hash, stage1_xrt_byte_at(data, index))
        index += 1
    }
    return hash
}

function stage1_xrt_fnv1a32_bytes(data: Bytes) -> integer {
    return stage1_xrt_fnv1a32_update(STAGE1_XRT_FNV_OFFSET_32, data)
}

function stage1_xrt_fnv1a64_bytes(data: Bytes) -> integer {
    return stage1_xrt_fnv1a64_update(STAGE1_XRT_FNV_OFFSET_64, data)
}

// Streaming scalar update, hashing the UTF-8 bytes of `code` (invalid input
// normalized to U+FFFD exactly as utf8_encode_scalar does) without allocating.
function stage1_xrt_fnv1a32_scalar(state: integer, code: integer) -> integer {
    let cp = stage1_xrt_utf8_normalize_scalar(code)
    let mutable hash = state & 4294967295
    if cp < 128 then {
        hash = stage1_xrt_fnv1a32_byte(hash, cp)
    } else if cp < 2048 then {
        hash = stage1_xrt_fnv1a32_byte(hash, 192 | (cp >> 6))
        hash = stage1_xrt_fnv1a32_byte(hash, 128 | (cp & 63))
    } else if cp < 65536 then {
        hash = stage1_xrt_fnv1a32_byte(hash, 224 | (cp >> 12))
        hash = stage1_xrt_fnv1a32_byte(hash, 128 | ((cp >> 6) & 63))
        hash = stage1_xrt_fnv1a32_byte(hash, 128 | (cp & 63))
    } else {
        hash = stage1_xrt_fnv1a32_byte(hash, 240 | (cp >> 18))
        hash = stage1_xrt_fnv1a32_byte(hash, 128 | ((cp >> 12) & 63))
        hash = stage1_xrt_fnv1a32_byte(hash, 128 | ((cp >> 6) & 63))
        hash = stage1_xrt_fnv1a32_byte(hash, 128 | (cp & 63))
    }
    return hash
}

function stage1_xrt_fnv1a64_scalar(state: integer, code: integer) -> integer {
    let cp = stage1_xrt_utf8_normalize_scalar(code)
    let mutable hash = state
    if cp < 128 then {
        hash = stage1_xrt_fnv1a64_byte(hash, cp)
    } else if cp < 2048 then {
        hash = stage1_xrt_fnv1a64_byte(hash, 192 | (cp >> 6))
        hash = stage1_xrt_fnv1a64_byte(hash, 128 | (cp & 63))
    } else if cp < 65536 then {
        hash = stage1_xrt_fnv1a64_byte(hash, 224 | (cp >> 12))
        hash = stage1_xrt_fnv1a64_byte(hash, 128 | ((cp >> 6) & 63))
        hash = stage1_xrt_fnv1a64_byte(hash, 128 | (cp & 63))
    } else {
        hash = stage1_xrt_fnv1a64_byte(hash, 240 | (cp >> 18))
        hash = stage1_xrt_fnv1a64_byte(hash, 128 | ((cp >> 12) & 63))
        hash = stage1_xrt_fnv1a64_byte(hash, 128 | ((cp >> 6) & 63))
        hash = stage1_xrt_fnv1a64_byte(hash, 128 | (cp & 63))
    }
    return hash
}

function stage1_xrt_fnv1a32_string(text: string) -> integer {
    let mutable hash = STAGE1_XRT_FNV_OFFSET_32
    let count = text.length()
    let mutable index = 0
    while index < count {
        hash = stage1_xrt_fnv1a32_scalar(hash, text[index] as integer)
        index += 1
    }
    return hash
}

function stage1_xrt_fnv1a64_string(text: string) -> integer {
    let mutable hash = STAGE1_XRT_FNV_OFFSET_64
    let count = text.length()
    let mutable index = 0
    while index < count {
        hash = stage1_xrt_fnv1a64_scalar(hash, text[index] as integer)
        index += 1
    }
    return hash
}

// Seeded FNV-1a byte hash: equivalent to fnv1a32_update(seed, data) (seed is
// masked to 32 bits) / fnv1a64_update(seed, data).
function stage1_xrt_fnv1a32_bytes_seed(seed: integer, data: Bytes) -> integer {
    return stage1_xrt_fnv1a32_update(seed, data)
}

function stage1_xrt_fnv1a64_bytes_seed(seed: integer, data: Bytes) -> integer {
    return stage1_xrt_fnv1a64_update(seed, data)
}

// Seeded FNV-1a over string scalars (hashes the UTF-8 encoding of each scalar,
// normalizing invalid scalars to U+FFFD like fnv1a*_scalar).
function stage1_xrt_fnv1a32_string_seed(seed: integer, text: string) -> integer {
    let mutable hash = seed & 4294967295
    let count = text.length()
    let mutable index = 0
    while index < count {
        hash = stage1_xrt_fnv1a32_scalar(hash, text[index] as integer)
        index += 1
    }
    return hash
}

function stage1_xrt_fnv1a64_string_seed(seed: integer, text: string) -> integer {
    let mutable hash = seed
    let count = text.length()
    let mutable index = 0
    while index < count {
        hash = stage1_xrt_fnv1a64_scalar(hash, text[index] as integer)
        index += 1
    }
    return hash
}
