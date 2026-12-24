// X standard library: Go bytes package compatibility helpers (module gobytesx)
//
// Implements Go's bytes.Buffer and bytes.Reader over X Bytes, along with
// SpecialCase-aware case conversion and the ErrTooLarge/MinRead constants.

module gobytesx

import bytes
import errors
import goutf8
import gostrings
import unicode_casetables

constant GOBYTESX_ERRTOOLARGE = "bytes.Buffer: too large"
constant GOBYTESX_MINREAD = 512

record GoBytesBuffer {
    data: Bytes,
    off: integer,
    capacity: integer,
    last_op: integer,
    last_rune_size: integer,
}

record GoBytesReader {
    data: Bytes,
    index: integer,
    last_op: integer,
    last_rune_size: integer,
}

function gobytesx_buffer_ensure(mutable b: GoBytesBuffer, needed: integer) {
    if needed <= b.capacity then { return }
    let mutable cap = b.capacity
    if cap < 64 then { cap = 64 }
    while cap < needed {
        cap = cap * 2
    }
    b.capacity = cap
}

function gobytesx_new_buffer(buf: Bytes) -> GoBytesBuffer {
    let data = bytes.copy(buf)
    return GoBytesBuffer(data: data, off: 0, capacity: bytes.length(data), last_op: 0, last_rune_size: 0)
}

function gobytesx_new_buffer_string(s: string) -> GoBytesBuffer {
    let data = bytes.from_string(s)
    return GoBytesBuffer(data: data, off: 0, capacity: bytes.length(data), last_op: 0, last_rune_size: 0)
}

function gobytesx_buffer_len(b: GoBytesBuffer) -> integer {
    let remaining = bytes.length(b.data) - b.off
    if remaining < 0 then { return 0 }
    return remaining
}

function gobytesx_buffer_cap(b: GoBytesBuffer) -> integer {
    return b.capacity
}

function gobytesx_buffer_available(b: GoBytesBuffer) -> integer {
    let avail = b.capacity - bytes.length(b.data)
    if avail < 0 then { return 0 }
    return avail
}

function gobytesx_buffer_grow(mutable b: GoBytesBuffer, n: integer) {
    gobytesx_buffer_ensure(b, bytes.length(b.data) + n)
}

function gobytesx_buffer_bytes(b: GoBytesBuffer) -> Bytes {
    return bytes.slice(b.data, b.off, bytes.length(b.data))
}

function gobytesx_buffer_string(b: GoBytesBuffer) -> string {
    let unread = bytes.slice(b.data, b.off, bytes.length(b.data))
    when bytes.to_string(unread) is {
        Result.ok(value: s) => { return s }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function gobytesx_buffer_reset(mutable b: GoBytesBuffer) {
    bytes.clear(b.data)
    b.off = 0
    b.last_op = 0
    b.last_rune_size = 0
}

function gobytesx_buffer_write(mutable b: GoBytesBuffer, data: Bytes) -> integer {
    let n = bytes.length(data)
    gobytesx_buffer_ensure(b, bytes.length(b.data) + n)
    bytes.append_bytes(b.data, data)
    b.last_op = 0
    return n
}

function gobytesx_buffer_write_byte(mutable b: GoBytesBuffer, value: integer) {
    gobytesx_buffer_ensure(b, bytes.length(b.data) + 1)
    bytes.append(b.data, value)
    b.last_op = 0
}

function gobytesx_buffer_write_string(mutable b: GoBytesBuffer, s: string) -> integer {
    let encoded = bytes.from_string(s)
    let n = bytes.length(encoded)
    gobytesx_buffer_ensure(b, bytes.length(b.data) + n)
    bytes.append_bytes(b.data, encoded)
    b.last_op = 0
    return n
}

function gobytesx_buffer_write_rune(mutable b: GoBytesBuffer, r: integer) -> integer {
    gobytesx_buffer_ensure(b, bytes.length(b.data) + 4)
    let encoded = bytes.new()
    let width = goutf8.encode_rune(encoded, r)
    bytes.append_bytes(b.data, encoded)
    b.last_op = 0
    return width
}

function gobytesx_buffer_read(mutable b: GoBytesBuffer, count: integer) -> Bytes {
    if count <= 0 then { return bytes.new() }
    let mutable take = count
    let available = gobytesx_buffer_len(b)
    if take > available then { take = available }
    let out = bytes.slice(b.data, b.off, b.off + take)
    b.off += take
    b.last_op = 1
    b.last_rune_size = 0
    return out
}

function gobytesx_buffer_read_at(r: GoBytesBuffer, offset: integer, count: integer) -> Bytes {
    let length = bytes.length(r.data)
    if offset < 0 or offset >= length or count <= 0 then { return bytes.new() }
    let mutable take = count
    if offset + take > length then { take = length - offset }
    return bytes.slice(r.data, offset, offset + take)
}

function gobytesx_buffer_read_byte(mutable b: GoBytesBuffer) -> Option<integer> {
    if b.off >= bytes.length(b.data) then { return Option.none }
    let value = _runtime_bytes_get(b.data, b.off)
    b.off += 1
    b.last_op = 1
    b.last_rune_size = 0
    return Option.some(value: value)
}

function gobytesx_buffer_read_rune(mutable b: GoBytesBuffer) -> Option<integer> {
    if b.off >= bytes.length(b.data) then { return Option.none }
    let rest = bytes.slice(b.data, b.off, bytes.length(b.data))
    let decoded = goutf8.decode_rune(rest)
    if decoded.size == 0 then { return Option.none }
    b.off += decoded.size
    b.last_op = 2
    b.last_rune_size = decoded.size
    return Option.some(value: decoded.rune)
}

function gobytesx_buffer_read_bytes(mutable b: GoBytesBuffer, delim: integer) -> Bytes {
    let length = bytes.length(b.data)
    let mutable end = length
    let mutable i = b.off
    let mutable found = false
    while i < length and not found {
        if _runtime_bytes_get(b.data, i) == delim then {
            end = i + 1
            found = true
        }
        i += 1
    }
    let out = bytes.slice(b.data, b.off, end)
    b.off = end
    b.last_op = 1
    b.last_rune_size = 0
    return out
}

function gobytesx_buffer_read_string(mutable b: GoBytesBuffer, delim: integer) -> string {
    let data = gobytesx_buffer_read_bytes(b, delim)
    when bytes.to_string(data) is {
        Result.ok(value: s) => { return s }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function gobytesx_buffer_read_from(mutable b: GoBytesBuffer, source: Bytes) -> integer {
    return gobytesx_buffer_write(b, source)
}

function gobytesx_buffer_next(mutable b: GoBytesBuffer, n: integer) -> Bytes {
    let taken = gobytesx_buffer_read(b, n)
    return taken
}

function gobytesx_buffer_peek(b: GoBytesBuffer, n: integer) -> Bytes {
    if n <= 0 then { return bytes.new() }
    let mutable take = n
    let available = gobytesx_buffer_len(b)
    if take > available then { take = available }
    return bytes.slice(b.data, b.off, b.off + take)
}

function gobytesx_buffer_truncate(mutable b: GoBytesBuffer, n: integer) {
    if n < gobytesx_buffer_len(b) then {
        bytes.truncate(b.data, b.off + n)
    }
}

function gobytesx_buffer_unread_byte(mutable b: GoBytesBuffer) -> boolean {
    if b.last_op != 1 or b.off <= 0 then { return false }
    b.off -= 1
    b.last_op = 0
    return true
}

function gobytesx_buffer_unread_rune(mutable b: GoBytesBuffer) -> boolean {
    if b.last_op != 2 or b.last_rune_size <= 0 or b.off < b.last_rune_size then { return false }
    b.off -= b.last_rune_size
    b.last_rune_size = 0
    b.last_op = 0
    return true
}

function gobytesx_buffer_write_to(mutable b: GoBytesBuffer, dst: Bytes) -> integer {
    let unread = bytes.slice(b.data, b.off, bytes.length(b.data))
    let n = bytes.length(unread)
    bytes.append_bytes(dst, unread)
    gobytesx_buffer_reset(b)
    return n
}

// --- bytes.Reader ---

function gobytesx_new_reader(data: Bytes) -> GoBytesReader {
    return GoBytesReader(data: data, index: 0, last_op: 0, last_rune_size: 0)
}

function gobytesx_reader_len(r: GoBytesReader) -> integer {
    let remaining = bytes.length(r.data) - r.index
    if remaining < 0 then { return 0 }
    return remaining
}

function gobytesx_reader_size(r: GoBytesReader) -> integer {
    return bytes.length(r.data)
}

function gobytesx_reader_read(mutable r: GoBytesReader, count: integer) -> Bytes {
    if count <= 0 then { return bytes.new() }
    let mutable take = count
    let available = gobytesx_reader_len(r)
    if take > available then { take = available }
    let out = bytes.slice(r.data, r.index, r.index + take)
    r.index += take
    r.last_op = 1
    r.last_rune_size = 0
    return out
}

function gobytesx_reader_read_at(r: GoBytesReader, offset: integer, count: integer) -> Bytes {
    let length = bytes.length(r.data)
    if offset < 0 or offset >= length or count <= 0 then { return bytes.new() }
    let mutable take = count
    if offset + take > length then { take = length - offset }
    return bytes.slice(r.data, offset, offset + take)
}

function gobytesx_reader_read_byte(mutable r: GoBytesReader) -> Option<integer> {
    if r.index >= bytes.length(r.data) then { return Option.none }
    let value = _runtime_bytes_get(r.data, r.index)
    r.index += 1
    r.last_op = 1
    r.last_rune_size = 0
    return Option.some(value: value)
}

function gobytesx_reader_read_rune(mutable r: GoBytesReader) -> Option<integer> {
    if r.index >= bytes.length(r.data) then { return Option.none }
    let rest = bytes.slice(r.data, r.index, bytes.length(r.data))
    let decoded = goutf8.decode_rune(rest)
    if decoded.size == 0 then { return Option.none }
    r.index += decoded.size
    r.last_op = 2
    r.last_rune_size = decoded.size
    return Option.some(value: decoded.rune)
}

function gobytesx_reader_reset(mutable r: GoBytesReader, data: Bytes) {
    r.data = data
    r.index = 0
    r.last_op = 0
    r.last_rune_size = 0
}

function gobytesx_reader_seek(mutable r: GoBytesReader, offset: integer, whence: integer) -> Result<integer, Error> {
    let mutable target = offset
    if whence == 1 then {
        target = r.index + offset
    } else if whence == 2 then {
        target = bytes.length(r.data) + offset
    }
    if target < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bytes.Reader.Seek: negative position"))
    }
    r.index = target
    r.last_op = 0
    r.last_rune_size = 0
    return Result.ok(value: target)
}

function gobytesx_reader_unread_byte(mutable r: GoBytesReader) -> boolean {
    if r.last_op != 1 or r.index <= 0 then { return false }
    r.index -= 1
    r.last_op = 0
    return true
}

function gobytesx_reader_unread_rune(mutable r: GoBytesReader) -> boolean {
    if r.last_op != 2 or r.last_rune_size <= 0 or r.index < r.last_rune_size then { return false }
    r.index -= r.last_rune_size
    r.last_rune_size = 0
    r.last_op = 0
    return true
}

function gobytesx_reader_write_to(mutable r: GoBytesReader, dst: Bytes) -> integer {
    let rest = bytes.slice(r.data, r.index, bytes.length(r.data))
    let n = bytes.length(rest)
    bytes.append_bytes(dst, rest)
    r.index = bytes.length(r.data)
    r.last_op = 0
    return n
}

// --- Special-case helpers ---

function gobytesx_to_lower_special(cases: [UnicodeCaseRange], data: Bytes) -> Bytes {
    when bytes.to_string(data) is {
        Result.ok(value: s) => { return bytes.from_string(gostrings.to_lower_special(cases, s)) }
        Result.error(problem: e) => { return bytes.copy(data) }
    }
    return bytes.copy(data)
}

function gobytesx_to_upper_special(cases: [UnicodeCaseRange], data: Bytes) -> Bytes {
    when bytes.to_string(data) is {
        Result.ok(value: s) => { return bytes.from_string(gostrings.to_upper_special(cases, s)) }
        Result.error(problem: e) => { return bytes.copy(data) }
    }
    return bytes.copy(data)
}

function gobytesx_to_title_special(cases: [UnicodeCaseRange], data: Bytes) -> Bytes {
    when bytes.to_string(data) is {
        Result.ok(value: s) => { return bytes.from_string(gostrings.to_title_special(cases, s)) }
        Result.error(problem: e) => { return bytes.copy(data) }
    }
    return bytes.copy(data)
}

// bytes.Buffer.AvailableBuffer returns a zero-length buffer with room for
// gobytesx_buffer_available(b) more bytes.  X's Bytes value carries only a
// length (capacity is tracked on GoBytesBuffer), so the available-buffer
// view is represented by an empty Bytes value; capacity can be queried via
// gobytesx_buffer_available and reserved via gobytesx_buffer_grow.
function gobytesx_buffer_available_buffer(b: GoBytesBuffer) -> Bytes {
    return bytes.new(0)
}
