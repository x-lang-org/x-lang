// X stage0 runtime core prototype: pure-X byte buffer (module stage0_bytes)
//
// This module mirrors the 12 `_runtime_bytes_*` primitives of the self-hosting
// closure without calling any `_runtime_bytes_*` primitive and without
// depending on the compiler's built-in `Bytes` type (whose representation is
// exactly what stage0 must eventually implement).  The backing store is an
// ordinary X `[integer]` list; every element is a byte in 0..255.
//
// Mapping to the C runtime primitives (see doc/x-stage0-runtime-core.md):
//   stage0_bytes.new            <- _runtime_bytes_new
//   stage0_bytes.from_string    <- _runtime_bytes_from_string
//   stage0_bytes.to_string      <- _runtime_bytes_to_string   (returns (ok, text))
//   stage0_bytes.length         <- _runtime_bytes_length
//   stage0_bytes.copy           <- _runtime_bytes_copy
//   stage0_bytes.get            <- _runtime_bytes_get         (panics on OOB via throw)
//   stage0_bytes.set            <- _runtime_bytes_set
//   stage0_bytes.append_byte    <- _runtime_bytes_append_byte
//   stage0_bytes.append_bytes   <- _runtime_bytes_append_bytes
//   stage0_bytes.append_string  <- _runtime_bytes_append_string
//   stage0_bytes.slice          <- _runtime_bytes_slice
//   stage0_bytes.clear          <- _runtime_bytes_clear
//
// The prototype is intentionally single-threaded and keeps no capacity
// bookkeeping (the X list owns growth).  The final stage0 buffer will expose
// an explicit capacity field and allocate through the stage0 memory interface.

module stage0_bytes

constant STAGE0_BYTES_CAPACITY_LIMIT = 1073741824

record Stage0ByteBuf {
    data: [integer],
    length: integer,
}

// Private helper: appends one Unicode scalar as UTF-8 bytes.
function stage0_bytes_append_code(mutable data: Stage0ByteBuf, code: integer) {
    if code <= 127 then {
        data.data.push(code)
        data.length += 1
    } else if code <= 2047 then {
        data.data.push(192 | (code >> 6))
        data.data.push(128 | (code & 63))
        data.length += 2
    } else if code <= 65535 then {
        data.data.push(224 | (code >> 12))
        data.data.push(128 | ((code >> 6) & 63))
        data.data.push(128 | (code & 63))
        data.length += 3
    } else {
        data.data.push(240 | (code >> 18))
        data.data.push(128 | ((code >> 12) & 63))
        data.data.push(128 | ((code >> 6) & 63))
        data.data.push(128 | (code & 63))
        data.length += 4
    }
}

function stage0_bytes_new(capacity: integer = 0) -> Stage0ByteBuf {
    if capacity < 0 or capacity > STAGE0_BYTES_CAPACITY_LIMIT then {
        throw "byte capacity must be between 0 and 1073741824"
    }
    return Stage0ByteBuf(data: [], length: 0)
}

function stage0_bytes_from_string(text: string) -> Stage0ByteBuf {
    let mutable out = Stage0ByteBuf(data: [], length: 0)
    let count = text.length()
    let mutable index = 0
    while index < count {
        let code = text[index] as integer
        stage0_bytes_append_code(out, code)
        index += 1
    }
    return out
}

// Returns (true, decoded_text) when the bytes are valid UTF-8 and
// (false, "") otherwise, matching the C runtime's string-or-none result.
function stage0_bytes_to_string(data: Stage0ByteBuf) -> (boolean, string) {
    let mutable out = new_string_builder()
    let n = data.length
    let mutable i = 0
    while i < n {
        let b0 = data.data[i]
        if b0 < 128 then {
            out.append_char(b0 as character)
            i += 1
        } else if b0 >= 194 and b0 <= 223 then {
            if i + 1 >= n then { return (false, "") }
            let b1 = data.data[i + 1]
            if (b1 & 192) != 128 then { return (false, "") }
            let cp = ((b0 & 31) << 6) | (b1 & 63)
            out.append_char(cp as character)
            i += 2
        } else if b0 >= 224 and b0 <= 239 then {
            if i + 2 >= n then { return (false, "") }
            let b1 = data.data[i + 1]
            let b2 = data.data[i + 2]
            if (b2 & 192) != 128 then { return (false, "") }
            let mutable valid = true
            if b0 == 224 then {
                if b1 < 160 or b1 > 191 then { valid = false }
            } else if b0 == 237 then {
                if b1 < 128 or b1 > 159 then { valid = false }
            } else {
                if (b1 & 192) != 128 then { valid = false }
            }
            if not valid then { return (false, "") }
            let cp = ((b0 & 15) << 12) | ((b1 & 63) << 6) | (b2 & 63)
            out.append_char(cp as character)
            i += 3
        } else if b0 >= 240 and b0 <= 244 then {
            if i + 3 >= n then { return (false, "") }
            let b1 = data.data[i + 1]
            let b2 = data.data[i + 2]
            let b3 = data.data[i + 3]
            if (b2 & 192) != 128 or (b3 & 192) != 128 then { return (false, "") }
            let mutable valid = true
            if b0 == 240 then {
                if b1 < 144 or b1 > 191 then { valid = false }
            } else if b0 == 244 then {
                if b1 < 128 or b1 > 143 then { valid = false }
            } else {
                if (b1 & 192) != 128 then { valid = false }
            }
            if not valid then { return (false, "") }
            let cp = ((b0 & 7) << 18) | ((b1 & 63) << 12) | ((b2 & 63) << 6) | (b3 & 63)
            out.append_char(cp as character)
            i += 4
        } else {
            return (false, "")
        }
    }
    return (true, out.to_string())
}

function stage0_bytes_length(data: Stage0ByteBuf) -> integer {
    return data.length
}

function stage0_bytes_copy(data: Stage0ByteBuf) -> Stage0ByteBuf {
    let mutable copied: [integer] = []
    let n = data.length
    let mutable index = 0
    while index < n {
        copied.push(data.data[index])
        index += 1
    }
    return Stage0ByteBuf(data: copied, length: n)
}

function stage0_bytes_get(data: Stage0ByteBuf, index: integer) -> integer {
    if index < 0 or index >= data.length then {
        throw "byte index is out of range"
    }
    return data.data[index]
}

function stage0_bytes_set(mutable data: Stage0ByteBuf, index: integer, value: integer) {
    if index < 0 or index >= data.length then {
        throw "byte index is out of range"
    }
    if value < 0 or value > 255 then {
        throw "byte value must be between 0 and 255"
    }
    data.data[index] = value
}

function stage0_bytes_append_byte(mutable data: Stage0ByteBuf, value: integer) {
    if value < 0 or value > 255 then {
        throw "byte value must be between 0 and 255"
    }
    data.data.push(value)
    data.length += 1
}

function stage0_bytes_append_bytes(mutable data: Stage0ByteBuf, other: Stage0ByteBuf) {
    // Capture the source length first so appending a buffer to itself behaves
    // like the C runtime's overlap-safe self-append path.
    let count = other.length
    let mutable index = 0
    while index < count {
        data.data.push(other.data[index])
        index += 1
    }
    data.length += count
}

function stage0_bytes_append_string(mutable data: Stage0ByteBuf, text: string) {
    let count = text.length()
    let mutable index = 0
    while index < count {
        let code = text[index] as integer
        stage0_bytes_append_code(data, code)
        index += 1
    }
}

function stage0_bytes_slice(data: Stage0ByteBuf, start: integer, stop: integer) -> Stage0ByteBuf {
    if start < 0 or stop < start or stop > data.length then {
        throw "byte slice bounds are out of range"
    }
    let mutable out_data: [integer] = []
    let mutable index = start
    while index < stop {
        out_data.push(data.data[index])
        index += 1
    }
    return Stage0ByteBuf(data: out_data, length: stop - start)
}

function stage0_bytes_clear(mutable data: Stage0ByteBuf) {
    data.data.clear()
    data.length = 0
}
