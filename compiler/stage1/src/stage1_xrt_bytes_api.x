// X stage1 pure-X Bytes primitives (module stage1_xrt_bytes_api)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X replacement
// prototype for the 12 `_runtime_bytes_*` C runtime primitives plus the
// stdlib-level byte operations that the `bytes` module composes from them.
// Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is
// exercised by `compiler/stage1/tests/xrt_bytes_api_smoke.x`.
//
// Implementation constraints:
//   - Pure X source only; this module does NOT import `bytes` and contains no
//     `_runtime_bytes_*` calls.  Buffers are `Stage1XrtBuffer` records from
//     `stage1_xrt`: an ordinary `[integer]` list backing store with an
//     explicit geometric capacity and a logical byte length.  Only pure
//     `stage1_xrt` buffer/UTF-8-width helpers are called; no helper that
//     routes through the C `bytes` runtime is used.
//   - Deterministic growth policy inherited from Stage1XrtBuffer: a buffer
//     that has to grow from below 16 starts at 16 backing slots, then doubles
//     (16, 32, 64, ...); capacity is never shrunk by clear or truncation.
//     Backing slots beyond `length` are zero padding and are never observed.
//   - Every logical byte value is in 0..255.  Lengths and indices count bytes,
//     never Unicode scalars.  Strings are encoded/decoded as UTF-8 only;
//     no normalization, case folding, or grapheme clustering is performed.
//
// Public API: each function is declared as `stage1_xrt_bytes_api_<name>` and
// is callable through the module as `stage1_xrt_bytes_api.<name>` (for
// example `stage1_xrt_bytes_api.new(...)`), or by its full declaration name
// through the module (`stage1_xrt_bytes_api.stage1_xrt_bytes_api_new(...)`):
//
//   Runtime primitives:
//     stage1_xrt_bytes_api_new(capacity = 0) -> Result<Stage1XrtBuffer, Stage1XrtError>
//                                                        <- _runtime_bytes_new
//     stage1_xrt_bytes_api_from_string(text) -> Stage1XrtBuffer
//                                                        <- _runtime_bytes_from_string
//     stage1_xrt_bytes_api_to_string(data) -> Result<string, Stage1XrtError>
//                                                        <- _runtime_bytes_to_string
//     stage1_xrt_bytes_api_length(data) -> integer           <- _runtime_bytes_length
//     stage1_xrt_bytes_api_is_empty(data) -> boolean         // length == 0
//     stage1_xrt_bytes_api_capacity(data) -> integer         // backing slots (prototype detail)
//     stage1_xrt_bytes_api_copy(data) -> Stage1XrtBuffer     <- _runtime_bytes_copy
//     stage1_xrt_bytes_api_get(data, index) -> Result<integer, Stage1XrtError>
//                                                        <- _runtime_bytes_get
//     stage1_xrt_bytes_api_set(mutable data, index, value) -> Result<unit, Stage1XrtError>
//                                                        <- _runtime_bytes_set
//     stage1_xrt_bytes_api_append(mutable data, value) -> Result<unit, Stage1XrtError>
//                                                        <- _runtime_bytes_append_byte
//     stage1_xrt_bytes_api_append_byte(...) -> Result<unit, Stage1XrtError>
//                                                        // alias of append
//     stage1_xrt_bytes_api_append_bytes(mutable data, other)
//                                                        <- _runtime_bytes_append_bytes
//     stage1_xrt_bytes_api_append_string(mutable data, text)
//                                                        <- _runtime_bytes_append_string
//     stage1_xrt_bytes_api_slice(data, start, stop) -> Result<Stage1XrtBuffer, Stage1XrtError>
//                                                        <- _runtime_bytes_slice
//     stage1_xrt_bytes_api_clear(mutable data)               <- _runtime_bytes_clear
//
//   Stdlib-composed operations:
//     stage1_xrt_bytes_api_equal(a, b) -> boolean            // bytes.equal
//     stage1_xrt_bytes_api_compare(a, b) -> integer          // -1 / 0 / 1, unsigned lexicographic
//     stage1_xrt_bytes_api_find(data, needle) -> Option<integer>
//                                                        // first byte offset; empty needle -> Some(0)
//
//   UTF-8 validation of raw byte buffers (runtime x_bytes_utf8_valid shape):
//     stage1_xrt_bytes_api_utf8_is_valid(data) -> boolean
//     stage1_xrt_bytes_api_utf8_validation_error_offset(data) -> integer  // -1 when valid
//     stage1_xrt_bytes_api_utf8_validate(data) -> Result<unit, Stage1XrtError>
//
// Runtime correspondence and intentional deviations:
//   - The C runtime panics (process abort) for a negative/oversized capacity,
//     out-of-range byte index, byte value outside 0..255, or invalid slice
//     bounds.  This module returns a deterministic `Stage1XrtError` instead,
//     following the stage1_xrt Result-error convention.  Operations whose
//     inputs cannot violate an invariant (copy, clear, equal, compare, find,
//     append_bytes/append_string) are total and return plain values.
//   - `bytes.get` in the stdlib returns Option; here get returns Result so
//     out-of-range indices carry a diagnostic message.  Callers wanting
//     Option semantics check length first.
//   - `bytes.to_string` returns ErrorKind.invalid_data with a fixed message;
//     `stage1_xrt_bytes_api_to_string` returns Stage1XrtError naming the first
//     malformed sequence's byte offset.  Valid UTF-8 is accepted exactly when
//     runtime `x_bytes_utf8_valid` accepts it (RFC 3629: no overlong forms,
//     no surrogate code points, nothing above U+10FFFF, no truncated or stray
//     continuation bytes).  Embedded NULs are preserved.
//   - `bytes_append_string` copies raw UTF-8 bytes; this implementation
//     encodes each X string scalar as UTF-8, which is byte-identical for all
//     valid X strings (including embedded NUL and supplementary scalars).
//   - `_runtime_bytes_new` allocates a NUL terminator slot and rounds small
//     allocations to at least 16; `_runtime_bytes_copy`/`_from_string`/`_slice`
//     size capacity from the source length.  Capacity is not observable via
//     the stdlib `bytes` API.  `stage1_xrt_bytes_api_capacity` exposes the
//     Stage1XrtBuffer policy instead (new/slice/copy/from_string start at the
//     exact logical byte count; the first append beyond that grows to at
//     least 16 and then doubles).  Do not rely on capacity matching the C
//     runtime's internal malloc size.
//   - `new(capacity)` preallocates `capacity` backing slots in the list, so a
//     capacity near MAX_CAPACITY is memory-bound in this prototype just as a
//     large malloc is in the C runtime.  The upper bound is checked before
//     allocation; memory exhaustion itself is not recoverable.
//   - `slice` is a half-open byte range [start, stop), matching the runtime:
//     0 <= start <= stop <= length.  It operates on raw bytes and may split a
//     UTF-8 sequence; converting such a slice with to_string fails validation.
//   - `compare` uses unsigned byte ordering (matching runtime x_compare_vals
//     and bytes.compare); 0xFF sorts above 0x01.  `find` scans for the first
//     match at a byte offset and returns byte offsets, not scalar indices.
//   - A buffer appended to itself (`append_bytes(data, data)`) is safe: the
//     source length is captured before growth and source bytes are read only
//     below the original logical length while new bytes are written at or
//     above it.
//   - Unlike `stage1_xrt.buf_append_byte`, which masks values to 0..255,
//     append/set reject values outside 0..255 to match the runtime Bytes
//     contract.  Like the runtime, failed set/append leave the buffer
//     unchanged and index bounds are validated before the byte value.
//   - The prototype is single-threaded and has no shared-growth alias
//     protection; callers must not construct or mutate Stage1XrtBuffer fields
//     directly (beyond the API in this module and stage1_xrt).

module stage1_xrt_bytes_api

import stage1_xrt

constant STAGE1_XRT_BYTES_API_MAX_CAPACITY = 1073741824

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_bytes_api_internal_capacity_error(capacity: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_bytes: byte capacity " + string(capacity)
            + " must be between 0 and " + string(STAGE1_XRT_BYTES_API_MAX_CAPACITY))
}

function stage1_xrt_bytes_api_internal_index_error(index: integer, count: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_bytes: byte index " + string(index)
            + " is out of range 0.." + string(count))
}

function stage1_xrt_bytes_api_internal_value_error(value: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_bytes: byte value " + string(value)
            + " must be between 0 and 255")
}

function stage1_xrt_bytes_api_internal_slice_error(start: integer, stop: integer, count: integer) -> Stage1XrtError {
    return Stage1XrtError(
        message: "stage1_xrt_bytes: byte slice bounds [" + string(start) + ", "
            + string(stop) + ") are out of range for length " + string(count))
}

// Returns the offset of the first byte that begins an invalid UTF-8 sequence,
// or -1 when the whole buffer is valid.  Accepts exactly the sequences the
// runtime x_bytes_utf8_valid accepts (minimal, scalar-valued UTF-8).
function stage1_xrt_bytes_api_internal_utf8_error_offset(data: Stage1XrtBuffer) -> integer {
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

// ---------------------------------------------------------------- construction

function stage1_xrt_bytes_api_new(capacity: integer = 0) -> Result<Stage1XrtBuffer, Stage1XrtError> {
    if capacity < 0 or capacity > STAGE1_XRT_BYTES_API_MAX_CAPACITY then {
        return Result.error(problem: stage1_xrt_bytes_api_internal_capacity_error(capacity))
    }
    return Result.ok(value: stage1_xrt.buf_new(capacity))
}

function stage1_xrt_bytes_api_from_string(text: string) -> Stage1XrtBuffer {
    let total = stage1_xrt.utf8_byte_length_text(text)
    let mutable out = stage1_xrt.buf_new(total)
    stage1_xrt.buf_append_string(out, text)
    return out
}

function stage1_xrt_bytes_api_to_string(data: Stage1XrtBuffer) -> Result<string, Stage1XrtError> {
    let bad_offset = stage1_xrt_bytes_api_internal_utf8_error_offset(data)
    if bad_offset >= 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_bytes: bytes are not valid UTF-8 at byte " + string(bad_offset)))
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

// ---------------------------------------------------------------- observers

function stage1_xrt_bytes_api_length(data: Stage1XrtBuffer) -> integer {
    return data.length
}

function stage1_xrt_bytes_api_is_empty(data: Stage1XrtBuffer) -> boolean {
    return data.length == 0
}

// Prototype backing-slot capacity (see header for the growth policy).
function stage1_xrt_bytes_api_capacity(data: Stage1XrtBuffer) -> integer {
    return stage1_xrt.buf_capacity(data)
}

function stage1_xrt_bytes_api_copy(data: Stage1XrtBuffer) -> Stage1XrtBuffer {
    let count = data.length
    let mutable out = stage1_xrt.buf_new(count)
    let mutable index = 0
    while index < count {
        stage1_xrt.buf_append_byte(out, data.data[index] & 255)
        index += 1
    }
    return out
}

function stage1_xrt_bytes_api_get(data: Stage1XrtBuffer, index: integer) -> Result<integer, Stage1XrtError> {
    if index < 0 or index >= data.length then {
        return Result.error(problem: stage1_xrt_bytes_api_internal_index_error(index, data.length))
    }
    return Result.ok(value: data.data[index] & 255)
}

// ---------------------------------------------------------------- mutation

function stage1_xrt_bytes_api_set(mutable data: Stage1XrtBuffer, index: integer, value: integer) -> Result<unit, Stage1XrtError> {
    if index < 0 or index >= data.length then {
        return Result.error(problem: stage1_xrt_bytes_api_internal_index_error(index, data.length))
    }
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_bytes_api_internal_value_error(value))
    }
    data.data[index] = value
    return Result.ok(value: ())
}

// Appends one byte value (0..255); mirrors stdlib bytes.append and runtime
// `_runtime_bytes_append_byte`.
function stage1_xrt_bytes_api_append(mutable data: Stage1XrtBuffer, value: integer) -> Result<unit, Stage1XrtError> {
    if value < 0 or value > 255 then {
        return Result.error(problem: stage1_xrt_bytes_api_internal_value_error(value))
    }
    stage1_xrt.buf_append_byte(data, value)
    return Result.ok(value: ())
}

// Explicit-name alias for append (runtime primitive spelling).
function stage1_xrt_bytes_api_append_byte(mutable data: Stage1XrtBuffer, value: integer) -> Result<unit, Stage1XrtError> {
    return stage1_xrt_bytes_api_append(data, value)
}

// Appends the logical bytes of `other`.  Captures other.length first so
// self-append (`data` and `other` referencing the same buffer) duplicates the
// original contents exactly once instead of extending forever.
function stage1_xrt_bytes_api_append_bytes(mutable data: Stage1XrtBuffer, other: Stage1XrtBuffer) {
    let count = other.length
    if count <= 0 then {
        return
    }
    stage1_xrt.buf_reserve(data, count)
    let mutable index = 0
    while index < count {
        let position = data.length
        data.data[position] = other.data[index] & 255
        data.length = position + 1
        index += 1
    }
    return
}

// Appends the UTF-8 bytes of text (scalar by scalar; embedded NUL preserved).
function stage1_xrt_bytes_api_append_string(mutable data: Stage1XrtBuffer, text: string) {
    stage1_xrt.buf_append_string(data, text)
    return
}

// Returns an independent copy of bytes [start, stop).  Raw byte range: may
// split a UTF-8 sequence, which to_string then rejects.
function stage1_xrt_bytes_api_slice(data: Stage1XrtBuffer, start: integer, stop: integer) -> Result<Stage1XrtBuffer, Stage1XrtError> {
    if start < 0 or stop < start or stop > data.length then {
        return Result.error(problem:
            stage1_xrt_bytes_api_internal_slice_error(start, stop, data.length))
    }
    let count = stop - start
    let mutable out = stage1_xrt.buf_new(count)
    let mutable index = 0
    while index < count {
        stage1_xrt.buf_append_byte(out, data.data[start + index] & 255)
        index += 1
    }
    return Result.ok(value: out)
}

function stage1_xrt_bytes_api_clear(mutable data: Stage1XrtBuffer) {
    stage1_xrt.buf_clear(data)
    return
}

// ---------------------------------------------------------------- comparison and search

function stage1_xrt_bytes_api_equal(a: Stage1XrtBuffer, b: Stage1XrtBuffer) -> boolean {
    if a.length != b.length then {
        return false
    }
    let count = a.length
    let mutable index = 0
    while index < count {
        if (a.data[index] & 255) != (b.data[index] & 255) then {
            return false
        }
        index += 1
    }
    return true
}

// Unsigned lexicographic comparison: -1 when a < b, 0 when equal, 1 when a > b.
function stage1_xrt_bytes_api_compare(a: Stage1XrtBuffer, b: Stage1XrtBuffer) -> integer {
    let a_length = a.length
    let b_length = b.length
    let mutable common = a_length
    if b_length < common then {
        common = b_length
    }
    let mutable index = 0
    while index < common {
        let left = a.data[index] & 255
        let right = b.data[index] & 255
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

// First byte offset where `needle` occurs in `data`, or Option.none.  An
// empty needle matches at offset 0 (including in an empty buffer).
function stage1_xrt_bytes_api_find(data: Stage1XrtBuffer, needle: Stage1XrtBuffer) -> Option<integer> {
    let data_length = data.length
    let needle_length = needle.length
    if needle_length == 0 then {
        return Option.some(value: 0)
    }
    if needle_length > data_length then {
        return Option.none
    }
    let limit = data_length - needle_length
    let mutable start = 0
    while start <= limit {
        let mutable matched = true
        let mutable offset = 0
        while offset < needle_length and matched {
            if (data.data[start + offset] & 255) != (needle.data[offset] & 255) then {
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

// ---------------------------------------------------------------- UTF-8 validation

function stage1_xrt_bytes_api_utf8_validation_error_offset(data: Stage1XrtBuffer) -> integer {
    return stage1_xrt_bytes_api_internal_utf8_error_offset(data)
}

function stage1_xrt_bytes_api_utf8_is_valid(data: Stage1XrtBuffer) -> boolean {
    return stage1_xrt_bytes_api_internal_utf8_error_offset(data) < 0
}

function stage1_xrt_bytes_api_utf8_validate(data: Stage1XrtBuffer) -> Result<unit, Stage1XrtError> {
    let bad_offset = stage1_xrt_bytes_api_internal_utf8_error_offset(data)
    if bad_offset >= 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_bytes: invalid UTF-8 at byte " + string(bad_offset)))
    }
    return Result.ok(value: ())
}
