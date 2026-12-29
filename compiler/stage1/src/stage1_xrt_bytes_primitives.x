// X stage1 pure-X runtime bytes primitives (module stage1_xrt_bytes_primitives)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X replacement prototype
// for the 12 `_runtime_bytes_*` C runtime primitives used by the `bytes`
// stdlib module (and transitively by the rest of the stdlib).  Nothing in the
// compiler, stage1 self-hosting compiler, or stdlib imports it yet, and no C
// runtime symbol has been replaced or removed.  It is exercised only by
// `compiler/stage1/tests/xrt_bytes_primitives_smoke.x`.
//
// Design constraints:
//   - Pure X source only, with ZERO imports (not even `bytes` or `stage1_xrt`).
//     No `_runtime_bytes_*` or other `_runtime_*` builtin is called, so this
//     module does not depend transitively on the C bytes runtime or on any
//     third-party code.  Only ordinary X language features are used: integer
//     arithmetic, lists, strings, characters, StringBuilder, records, and
//     Result/Option from the language core.
//   - Bytes value representation:
//       record Stage1XrtPrimBytes {
//           data: [integer],    // exactly `length` logical bytes, each 0..255
//           length: integer,    // logical byte count
//           capacity: integer,  // logical capacity policy (see below)
//       }
//     `data` holds exactly the logical bytes (data.length() == length); it is
//     an ordinary X list, not raw machine memory.  The `capacity` field is
//     logical metadata matching the C runtime's allocation capacity policy;
//     backing slots are not preallocated or zero-padded, so `new(1073741824)`
//     succeeds cheaply in this prototype while the C runtime would attempt a
//     1 GiB malloc.  Callers must not construct records or mutate fields
//     outside this API; the invariants are:
//       0 <= length, data.length() == length, every byte in data is 0..255,
//       capacity >= max(length + 1, 16).
//   - Capacity/growth policy mirrors the C runtime (compiler/lib/runtime_source.ml:
//     x_bytes_alloc / x_builder_reserve): every Bytes value has one reserved
//     slot for a NUL terminator, so the initial logical capacity is
//       new(capacity)       -> max(capacity, 1, 16) = max(capacity, 16)
//       from_string(text)   -> max(byte_length(text) + 1, 16)
//       copy(data)          -> max(length(data) + 1, 16)
//       slice(data, s, e)   -> max((e - s) + 1, 16)
//     An append of `extra` bytes needs `length + extra + 1` slots; when that
//     exceeds `capacity`, capacity doubles from its current value (which is
//     always >= 16) until it is large enough.  For example, a buffer grown from
//     `new(0)` has capacity 16 for lengths 0..15, 32 for lengths 16..31, 64 for
//     lengths 32..63, and so on; a 1000-byte buffer has capacity 1024.  A
//     non-power-of-two capacity such as `new(17)` doubles to 34, 68, ... .
//     Capacity is never shrunk by clear, and copy/slice allocate a fresh
//     capacity from their logical length rather than copying the source's
//     capacity.  Deterministic, single-threaded, no time/random/locale input.
//   - Error model: the C runtime panics (process abort) for invalid capacity,
//     out-of-range byte index, byte value outside 0..255, or invalid slice
//     bounds.  This prototype returns a typed `Result.error(Stage1XrtPrimError)`
//     with the exact runtime panic message, following the stage1_xrt style:
//       capacity  -> "byte capacity must be between 0 and 1073741824"
//       index     -> "byte index is out of range"
//       value     -> "byte value must be between 0 and 255"
//       slice     -> "byte slice bounds are out of range"
//     Type errors (non-Bytes, non-string, non-integer arguments) cannot be
//     expressed through X's static types and are not modelled.  Failed set,
//     append_byte, or slice calls leave the buffer unchanged.  The one
//     non-panic failure, invalid UTF-8 in to_string, matches the stdlib
//     `bytes.to_string` observable error message:
//       "bytes.to_string: bytes are not valid UTF-8"
//     (the C primitive returns a None sentinel; stdlib bytes_to_string wraps
//     that as ErrorKind.invalid_data with this message).
//   - UTF-8: lengths and indices count bytes, never Unicode scalars.  Strings
//     are encoded scalar by scalar as canonical UTF-8 (RFC 3629) in
//     from_string/append_string; for every valid X string this is byte-for-byte
//     identical to the runtime copying the string's UTF-8 storage, including
//     embedded NUL scalars (encoded as byte 0x00) and supplementary scalars.
//     Invalid scalar codes (if any can be constructed) normalize to U+FFFD
//     (65533), matching stage1_xrt / runtime x_utf8_encode.  to_string accepts
//     exactly the byte sequences runtime x_bytes_utf8_valid accepts: minimal
//     UTF-8, no overlong forms, no UTF-16 surrogates, nothing above U+10FFFF,
//     no truncated or stray continuation bytes.  Embedded NULs are preserved.
//     Raw byte slicing may split a UTF-8 sequence; to_string then rejects it.
//
// Mapping table (each `_runtime_bytes_*` symbol -> pure-X function):
//
//   C runtime symbol              Pure-X function                        Semantics and error mapping                                      Status
//   ----------------------------  -------------------------------------  ---------------------------------------------------------------  --------------------------
//   _runtime_bytes_new            prim_bytes_new(capacity = 0)           Result<bytes, error>; capacity 0..1073741824 else capacity       implemented prototype; wired (Round 3)
//                                                                         error; length 0; capacity max(capacity, 16)
//   _runtime_bytes_from_string    prim_bytes_from_string(text)           total; UTF-8 bytes of text; embedded NUL preserved;              implemented prototype; wired (Round 3)
//                                                                         capacity max(byte_length + 1, 16)
//   _runtime_bytes_to_string      prim_bytes_to_string(data)             Result<string, error>; strict UTF-8 validation; invalid ->       implemented prototype; wired (Round 3)
//                                                                         "bytes.to_string: bytes are not valid UTF-8"; NUL preserved
//   _runtime_bytes_length         prim_bytes_length(data)                total; logical byte count                                      implemented prototype; wired (Round 3)
//   _runtime_bytes_get            prim_bytes_get(data, index)            Result<integer, error>; byte 0..255 when 0 <= index < length;    implemented prototype; wired (Round 3)
//                                                                         otherwise "byte index is out of range"; stdlib bytes.get maps
//                                                                         Ok -> Some(value) and error -> None after its own bounds check
//   _runtime_bytes_set            prim_bytes_set(mutable data, index,     Result<unit, error>; bounds checked before value (runtime order); implemented prototype; wired (Round 3)
//                                  value)                                 index error, then value 0..255 error; failed call leaves
//                                                                         buffer unchanged
//   _runtime_bytes_copy           prim_bytes_copy(data)                  total; independent copy of all logical bytes; capacity           implemented prototype; wired (Round 3)
//                                                                         max(length + 1, 16)
//   _runtime_bytes_slice          prim_bytes_slice(data, start, stop)    Result<bytes, error>; half-open byte range [start, stop),        implemented prototype; wired (Round 3)
//                                                                         0 <= start <= stop <= length else slice bounds error;
//                                                                         independent copy; capacity max((stop - start) + 1, 16);
//                                                                         raw bytes, may split a UTF-8 sequence
//   _runtime_bytes_clear          prim_bytes_clear(mutable data)         total; length becomes 0; capacity retained; old bytes dropped    implemented prototype; wired (Round 3)
//   _runtime_bytes_append_byte    prim_bytes_append_byte(mutable data,   Result<unit, error>; value 0..255 else value error; appends one   implemented prototype; wired (Round 3)
//                                  value)                                 byte and grows capacity by the policy above
//   _runtime_bytes_append_bytes   prim_bytes_append_bytes(mutable data,  total; appends all logical bytes of other; self-append            implemented prototype; wired (Round 3)
//                                  other)                                 (data and other the same buffer) duplicates contents once;
//                                                                         capacity grows as needed
//   _runtime_bytes_append_string  prim_bytes_append_string(mutable data, total; appends UTF-8 bytes of text; embedded NUL preserved;      implemented prototype; wired (Round 3)
//                                  text)                                  capacity grows as needed
//
// Extra prototype helpers (NOT C runtime symbols; wired in the pure-X runtime assembly):
//   prim_bytes_capacity(data) -> integer          // logical capacity metadata
//   prim_bytes_is_empty(data) -> boolean          // length == 0
//   prim_bytes_utf8_valid(data) -> boolean        // strict UTF-8 validity
//   prim_bytes_utf8_error_offset(data) -> integer // first invalid byte offset, -1 when valid
//
// Stdlib `bytes` wrapper mapping (stdlib/core/data/bytes.x):
//   bytes.new(cap)             -> prim_bytes_new(cap), unwrap Ok (stdlib panics
//                                 on invalid capacity via the runtime primitive)
//   bytes.from_string(text)    -> prim_bytes_from_string(text)
//   bytes.to_string(data)      -> prim_bytes_to_string(data); Ok(text) -> Ok;
//                                 error -> ErrorKind.invalid_data with the same
//                                 message ("bytes.to_string: bytes are not valid UTF-8")
//   bytes.length(data)         -> prim_bytes_length(data)
//   bytes.get(data, index)     -> stdlib checks 0 <= index < length; Some(v)
//                                 corresponds to prim_bytes_get Ok(v), None to
//                                 prim_bytes_get error (runtime panic path)
//   bytes.set(data, i, v)      -> prim_bytes_set(data, i, v), unwrap Ok (panic
//                                 semantics on error)
//   bytes.append(data, v)      -> prim_bytes_append_byte(data, v), unwrap Ok
//   bytes.append_bytes(d, o)   -> prim_bytes_append_bytes(d, o)
//   bytes.append_string(d, t)  -> prim_bytes_append_string(d, t)
//   bytes.slice(data, s, e)    -> prim_bytes_slice(data, s, e), unwrap Ok
//   bytes.copy(data)           -> prim_bytes_copy(data)
//   bytes.clear(data)          -> prim_bytes_clear(data)
//   bytes.is_empty(data)       -> prim_bytes_is_empty(data)
//
// Honest limits:
//   - List-backed representation, not raw machine memory: every byte is a
//     signed 64-bit X integer in a list; there is no malloc/realloc/arena or
//     pointer integration, no NUL terminator byte stored physically (only the
//     capacity slot is accounted for), and no zero-copy views.  copy/slice are
//     O(n) allocations; append is amortized O(1) pushes.
//   - `capacity` is logical policy metadata, not preallocated storage.  Actual
//     memory grows with the logical byte list; appends beyond available memory
//     fail through the host X runtime's normal allocation failure path, which
//     is unrecoverable here just as OOM is in the C runtime.
//   - Single-threaded prototype with no shared-growth alias protection.
//     append_bytes handles self-append when both arguments reference the same
//     buffer; callers must not create aliasing buffers by copying fields
//     directly.
//   - Wired into the pure-X runtime assembly (Round 3) through stage1_interp_builtins.x / stage1_interp.x; no C symbol is
//     replaced; no performance or coverage claims are made.

module stage1_xrt_bytes_primitives

// ---------------------------------------------------------------- types

record Stage1XrtPrimError {
    message: string,
}

record Stage1XrtPrimBytes {
    data: [integer],
    length: integer,
    capacity: integer,
}

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY = 16
constant STAGE1_XRT_BYTES_PRIMITIVES_MAX_CAPACITY = 1073741824
constant STAGE1_XRT_BYTES_PRIMITIVES_INT64_HALF_MAX = 4611686018427387903
constant STAGE1_XRT_BYTES_PRIMITIVES_UTF8_REPLACEMENT = 65533

// ---------------------------------------------------------------- error constructors

function stage1_xrt_bytes_primitives_internal_capacity_error() -> Stage1XrtPrimError {
    return Stage1XrtPrimError(
        message: "byte capacity must be between 0 and 1073741824")
}

function stage1_xrt_bytes_primitives_internal_index_error() -> Stage1XrtPrimError {
    return Stage1XrtPrimError(message: "byte index is out of range")
}

function stage1_xrt_bytes_primitives_internal_value_error() -> Stage1XrtPrimError {
    return Stage1XrtPrimError(message: "byte value must be between 0 and 255")
}

function stage1_xrt_bytes_primitives_internal_slice_error() -> Stage1XrtPrimError {
    return Stage1XrtPrimError(message: "byte slice bounds are out of range")
}

function stage1_xrt_bytes_primitives_internal_utf8_error() -> Stage1XrtPrimError {
    return Stage1XrtPrimError(
        message: "bytes.to_string: bytes are not valid UTF-8")
}

// ---------------------------------------------------------------- internal UTF-8 helpers

// Invalid scalar codes normalize to U+FFFD, matching runtime x_utf8_encode.
function stage1_xrt_bytes_primitives_internal_normalize_scalar(code: integer) -> integer {
    if code < 0 or code > 1114111 then {
        return STAGE1_XRT_BYTES_PRIMITIVES_UTF8_REPLACEMENT
    }
    if code >= 55296 and code <= 57343 then {
        return STAGE1_XRT_BYTES_PRIMITIVES_UTF8_REPLACEMENT
    }
    return code
}

function stage1_xrt_bytes_primitives_internal_scalar_width(code: integer) -> integer {
    let cp = stage1_xrt_bytes_primitives_internal_normalize_scalar(code)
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

function stage1_xrt_bytes_primitives_internal_utf8_byte_length_text(text: string) -> integer {
    let count = text.length()
    let mutable total = 0
    let mutable index = 0
    while index < count {
        total += stage1_xrt_bytes_primitives_internal_scalar_width(text[index] as integer)
        index += 1
    }
    return total
}

// Returns the offset of the first byte beginning an invalid UTF-8 sequence, or
// -1 when the whole buffer is valid.  Accepts exactly the sequences runtime
// x_bytes_utf8_valid accepts (minimal, scalar-valued RFC 3629 UTF-8).
function stage1_xrt_bytes_primitives_internal_utf8_error_offset(data: Stage1XrtPrimBytes) -> integer {
    let count = data.length
    let mutable offset = 0
    while offset < count {
        let b0 = data.data[offset] & 255
        if b0 < 128 then {
            offset += 1
        } else if b0 >= 194 and b0 <= 223 then {
            if offset + 1 >= count then {
                return offset
            }
            let b1 = data.data[offset + 1] & 255
            if (b1 & 192) != 128 then {
                return offset
            }
            offset += 2
        } else if b0 >= 224 and b0 <= 239 then {
            if offset + 2 >= count then {
                return offset
            }
            let b1 = data.data[offset + 1] & 255
            let b2 = data.data[offset + 2] & 255
            let mutable valid = true
            if (b2 & 192) != 128 then {
                valid = false
            }
            if b0 == 224 then {
                if b1 < 160 or b1 > 191 then {
                    valid = false
                }
            } else if b0 == 237 then {
                if b1 < 128 or b1 > 159 then {
                    valid = false
                }
            } else {
                if (b1 & 192) != 128 then {
                    valid = false
                }
            }
            if not valid then {
                return offset
            }
            offset += 3
        } else if b0 >= 240 and b0 <= 244 then {
            if offset + 3 >= count then {
                return offset
            }
            let b1 = data.data[offset + 1] & 255
            let b2 = data.data[offset + 2] & 255
            let b3 = data.data[offset + 3] & 255
            let mutable valid = true
            if (b2 & 192) != 128 or (b3 & 192) != 128 then {
                valid = false
            }
            if b0 == 240 then {
                if b1 < 144 or b1 > 191 then {
                    valid = false
                }
            } else if b0 == 244 then {
                if b1 < 128 or b1 > 143 then {
                    valid = false
                }
            } else {
                if (b1 & 192) != 128 then {
                    valid = false
                }
            }
            if not valid then {
                return offset
            }
            offset += 4
        } else {
            return offset
        }
    }
    return -1
}

// ---------------------------------------------------------------- internal capacity helpers

// Ensures logical capacity for `extra` more bytes.  Matches x_builder_reserve:
// need = length + extra + 1 (NUL terminator slot); doubles the current
// capacity (at least 16) until it reaches need.  Reservations that cannot be
// represented safely in signed 64-bit are ignored as no-ops; realistic
// appends are bounded by actual list memory long before that point.
function stage1_xrt_bytes_primitives_internal_reserve(mutable data: Stage1XrtPrimBytes, extra: integer) {
    if extra <= 0 then {
        return
    }
    if extra >= STAGE1_XRT_BYTES_PRIMITIVES_INT64_HALF_MAX then {
        return
    }
    if data.length >= STAGE1_XRT_BYTES_PRIMITIVES_INT64_HALF_MAX then {
        return
    }
    let need = data.length + extra + 1
    if need <= data.capacity then {
        return
    }
    let mutable next_capacity = data.capacity
    if next_capacity < STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY then {
        next_capacity = STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY
    }
    while next_capacity < need {
        if next_capacity > STAGE1_XRT_BYTES_PRIMITIVES_INT64_HALF_MAX then {
            next_capacity = need
        } else {
            next_capacity = next_capacity * 2
        }
    }
    data.capacity = next_capacity
    return
}

function stage1_xrt_bytes_primitives_internal_append_scalar(mutable data: Stage1XrtPrimBytes, code: integer) {
    let cp = stage1_xrt_bytes_primitives_internal_normalize_scalar(code)
    let width = stage1_xrt_bytes_primitives_internal_scalar_width(cp)
    stage1_xrt_bytes_primitives_internal_reserve(data, width)
    if cp < 128 then {
        data.data.push(cp)
    } else if cp < 2048 then {
        data.data.push(192 | (cp >> 6))
        data.data.push(128 | (cp & 63))
    } else if cp < 65536 then {
        data.data.push(224 | (cp >> 12))
        data.data.push(128 | ((cp >> 6) & 63))
        data.data.push(128 | (cp & 63))
    } else {
        data.data.push(240 | (cp >> 18))
        data.data.push(128 | ((cp >> 12) & 63))
        data.data.push(128 | ((cp >> 6) & 63))
        data.data.push(128 | (cp & 63))
    }
    data.length = data.length + width
    return
}

// ---------------------------------------------------------------- primitives

// Mirrors _runtime_bytes_new: capacity must be in 0..1073741824; logical
// capacity is max(capacity, 16), length 0.  Backing list is not preallocated.
function stage1_xrt_bytes_primitives_prim_bytes_new(capacity: integer = 0) -> Result<Stage1XrtPrimBytes, Stage1XrtPrimError> {
    if capacity < 0 or capacity > STAGE1_XRT_BYTES_PRIMITIVES_MAX_CAPACITY then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_capacity_error())
    }
    let mutable logical_capacity = capacity
    if logical_capacity < STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY then {
        logical_capacity = STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY
    }
    let mutable empty_data: [integer] = []
    return Result.ok(value: Stage1XrtPrimBytes(
        data: empty_data,
        length: 0,
        capacity: logical_capacity))
}

// Mirrors _runtime_bytes_from_string: total; encodes the string as UTF-8.
function stage1_xrt_bytes_primitives_prim_bytes_from_string(text: string) -> Stage1XrtPrimBytes {
    let total = stage1_xrt_bytes_primitives_internal_utf8_byte_length_text(text)
    let mutable logical_capacity = total + 1
    if logical_capacity < STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY then {
        logical_capacity = STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY
    }
    let mutable out = Stage1XrtPrimBytes(
        data: [],
        length: 0,
        capacity: logical_capacity)
    let count = text.length()
    let mutable index = 0
    while index < count {
        stage1_xrt_bytes_primitives_internal_append_scalar(out, text[index] as integer)
        index += 1
    }
    return out
}

// Mirrors _runtime_bytes_to_string: strict UTF-8 validation, then decode.
// Invalid UTF-8 maps to the stdlib bytes.to_string error message.
function stage1_xrt_bytes_primitives_prim_bytes_to_string(data: Stage1XrtPrimBytes) -> Result<string, Stage1XrtPrimError> {
    let bad_offset = stage1_xrt_bytes_primitives_internal_utf8_error_offset(data)
    if bad_offset >= 0 then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_utf8_error())
    }
    let count = data.length
    let mutable out = new_string_builder()
    let mutable offset = 0
    while offset < count {
        let b0 = data.data[offset] & 255
        let mutable codepoint = 0
        let mutable width = 1
        if b0 < 128 then {
            codepoint = b0
            width = 1
        } else if b0 >= 194 and b0 <= 223 then {
            let b1 = data.data[offset + 1] & 255
            codepoint = ((b0 & 31) << 6) | (b1 & 63)
            width = 2
        } else if b0 >= 224 and b0 <= 239 then {
            let b1 = data.data[offset + 1] & 255
            let b2 = data.data[offset + 2] & 255
            codepoint = ((b0 & 15) << 12) | ((b1 & 63) << 6) | (b2 & 63)
            width = 3
        } else {
            let b1 = data.data[offset + 1] & 255
            let b2 = data.data[offset + 2] & 255
            let b3 = data.data[offset + 3] & 255
            codepoint = ((b0 & 7) << 18) | ((b1 & 63) << 12) | ((b2 & 63) << 6) | (b3 & 63)
            width = 4
        }
        out.append_char(codepoint as character)
        offset += width
    }
    return Result.ok(value: out.to_string())
}

// Mirrors _runtime_bytes_length: total.
function stage1_xrt_bytes_primitives_prim_bytes_length(data: Stage1XrtPrimBytes) -> integer {
    return data.length
}

function stage1_xrt_bytes_primitives_prim_bytes_is_empty(data: Stage1XrtPrimBytes) -> boolean {
    return data.length == 0
}

// Prototype-only observer for the logical capacity policy; not a C primitive.
function stage1_xrt_bytes_primitives_prim_bytes_capacity(data: Stage1XrtPrimBytes) -> integer {
    return data.capacity
}

// Mirrors _runtime_bytes_get: 0..255 in range, otherwise typed error.
function stage1_xrt_bytes_primitives_prim_bytes_get(data: Stage1XrtPrimBytes, index: integer) -> Result<integer, Stage1XrtPrimError> {
    if index < 0 or index >= data.length then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_index_error())
    }
    return Result.ok(value: data.data[index] & 255)
}

// Mirrors _runtime_bytes_set: bounds are checked before the byte value, and
// failed calls leave the buffer unchanged.
function stage1_xrt_bytes_primitives_prim_bytes_set(mutable data: Stage1XrtPrimBytes, index: integer, value: integer) -> Result<unit, Stage1XrtPrimError> {
    if index < 0 or index >= data.length then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_index_error())
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_value_error())
    }
    data.data[index] = value
    return Result.ok(value: ())
}

// Mirrors _runtime_bytes_copy: independent copy; capacity max(length + 1, 16).
function stage1_xrt_bytes_primitives_prim_bytes_copy(data: Stage1XrtPrimBytes) -> Stage1XrtPrimBytes {
    let count = data.length
    let mutable logical_capacity = count + 1
    if logical_capacity < STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY then {
        logical_capacity = STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY
    }
    let mutable copied: [integer] = []
    let mutable index = 0
    while index < count {
        copied.push(data.data[index] & 255)
        index += 1
    }
    return Stage1XrtPrimBytes(
        data: copied,
        length: count,
        capacity: logical_capacity)
}

// Mirrors _runtime_bytes_slice: half-open raw byte range [start, stop),
// independent copy; capacity max((stop - start) + 1, 16).
function stage1_xrt_bytes_primitives_prim_bytes_slice(data: Stage1XrtPrimBytes, start: integer, stop: integer) -> Result<Stage1XrtPrimBytes, Stage1XrtPrimError> {
    if start < 0 or stop < start or stop > data.length then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_slice_error())
    }
    let count = stop - start
    let mutable logical_capacity = count + 1
    if logical_capacity < STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY then {
        logical_capacity = STAGE1_XRT_BYTES_PRIMITIVES_MIN_CAPACITY
    }
    let mutable copied: [integer] = []
    let mutable index = start
    while index < stop {
        copied.push(data.data[index] & 255)
        index += 1
    }
    return Result.ok(value: Stage1XrtPrimBytes(
        data: copied,
        length: count,
        capacity: logical_capacity))
}

// Mirrors _runtime_bytes_clear: drops logical contents, retains capacity.
function stage1_xrt_bytes_primitives_prim_bytes_clear(mutable data: Stage1XrtPrimBytes) {
    data.data.clear()
    data.length = 0
    return
}

// Mirrors _runtime_bytes_append_byte: value 0..255; failed calls leave the
// buffer unchanged.
function stage1_xrt_bytes_primitives_prim_bytes_append_byte(mutable data: Stage1XrtPrimBytes, value: integer) -> Result<unit, Stage1XrtPrimError> {
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_bytes_primitives_internal_value_error())
    }
    stage1_xrt_bytes_primitives_internal_reserve(data, 1)
    data.data.push(value)
    data.length = data.length + 1
    return Result.ok(value: ())
}

// Mirrors _runtime_bytes_append_bytes: total; self-append duplicates the
// original contents exactly once (the source length is captured first).
function stage1_xrt_bytes_primitives_prim_bytes_append_bytes(mutable data: Stage1XrtPrimBytes, other: Stage1XrtPrimBytes) {
    let count = other.length
    if count <= 0 then {
        return
    }
    stage1_xrt_bytes_primitives_internal_reserve(data, count)
    let mutable index = 0
    while index < count {
        data.data.push(other.data[index] & 255)
        data.length = data.length + 1
        index += 1
    }
    return
}

// Mirrors _runtime_bytes_append_string: total; appends UTF-8 bytes of text.
function stage1_xrt_bytes_primitives_prim_bytes_append_string(mutable data: Stage1XrtPrimBytes, text: string) {
    let count = text.length()
    let mutable index = 0
    while index < count {
        stage1_xrt_bytes_primitives_internal_append_scalar(data, text[index] as integer)
        index += 1
    }
    return
}

// ---------------------------------------------------------------- prototype UTF-8 diagnostics

function stage1_xrt_bytes_primitives_prim_bytes_utf8_error_offset(data: Stage1XrtPrimBytes) -> integer {
    return stage1_xrt_bytes_primitives_internal_utf8_error_offset(data)
}

function stage1_xrt_bytes_primitives_prim_bytes_utf8_valid(data: Stage1XrtPrimBytes) -> boolean {
    return stage1_xrt_bytes_primitives_internal_utf8_error_offset(data) < 0
}
