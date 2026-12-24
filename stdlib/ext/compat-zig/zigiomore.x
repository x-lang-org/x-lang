// X standard library: buffered std.Io Reader/Writer helpers (module zigiomore)
//
// Pure-X in-memory buffered reader and writer implementations covering the
// byte-oriented std.Io.Reader/Writer surface, plus in-memory File.MemoryMap
// and File.setLength helpers backed by the filesystem module.

module zigiomore

import bytes
import errors
import filesystem
import format
import strings
import testing

record ZigIoBufReader {
    data: Bytes,
    pos: integer,
}

record ZigIoBufWriter {
    data: Bytes,
    pos: integer,
}

record ZigIoMemoryMap {
    data: Bytes,
}

function zigiomore_buf_reader_init(data: Bytes) -> ZigIoBufReader {
    return ZigIoBufReader(data: data, pos: 0)
}

function zigiomore_buf_reader_remaining(reader: ZigIoBufReader) -> integer {
    let n = bytes.length(reader.data) - reader.pos
    if n < 0 then { return 0 }
    return n
}

function zigiomore_buf_reader_buffered_len(reader: ZigIoBufReader) -> integer {
    return zigiomore_buf_reader_remaining(reader)
}

function zigiomore_buf_reader_peek_byte(reader: ZigIoBufReader) -> Option<integer> {
    if reader.pos >= bytes.length(reader.data) then { return Option.none }
    return bytes.get(reader.data, reader.pos)
}

function zigiomore_buf_reader_peek_array(reader: ZigIoBufReader, count: integer) -> Bytes {
    let available = zigiomore_buf_reader_remaining(reader)
    let mutable take = available
    if count < available then { take = count }
    if take <= 0 then { return bytes.new(0) }
    return bytes.slice(reader.data, reader.pos, reader.pos + take)
}

function zigiomore_buf_reader_peek_greedy(reader: ZigIoBufReader, count: integer) -> Bytes {
    return zigiomore_buf_reader_peek_array(reader, count)
}

function zigiomore_buf_reader_peek(reader: ZigIoBufReader) -> Bytes {
    return zigiomore_buf_reader_peek_array(reader, zigiomore_buf_reader_remaining(reader))
}

function zigiomore_buf_reader_peek_sentinel(reader: ZigIoBufReader, sentinel: integer) -> Option<Bytes> {
    let mutable i = reader.pos
    while i < bytes.length(reader.data) {
        let b = bytes.get(reader.data, i)
        when b is {
            Option.some(value: v) => {
                if v == sentinel then { return Option.some(value: bytes.slice(reader.data, reader.pos, i + 1)) }
            }
            Option.none => { }
        }
        i = i + 1
    }
    return Option.none
}

function zigiomore_buf_reader_peek_delimiter_exclusive(reader: ZigIoBufReader, delim: integer) -> Option<Bytes> {
    let mutable i = reader.pos
    while i < bytes.length(reader.data) {
        let b = bytes.get(reader.data, i)
        when b is {
            Option.some(value: v) => {
                if v == delim then { return Option.some(value: bytes.slice(reader.data, reader.pos, i)) }
            }
            Option.none => { }
        }
        i = i + 1
    }
    return Option.none
}

function zigiomore_buf_reader_peek_delimiter_inclusive(reader: ZigIoBufReader, delim: integer) -> Option<Bytes> {
    let mutable i = reader.pos
    while i < bytes.length(reader.data) {
        let b = bytes.get(reader.data, i)
        when b is {
            Option.some(value: v) => {
                if v == delim then { return Option.some(value: bytes.slice(reader.data, reader.pos, i + 1)) }
            }
            Option.none => { }
        }
        i = i + 1
    }
    return Option.none
}

function zigiomore_buf_reader_peek_int(reader: ZigIoBufReader, max_bytes: integer) -> Option<integer> {
    let mutable i = reader.pos
    let limit = reader.pos + max_bytes
    let mutable value = 0
    let mutable digits = 0
    while i < bytes.length(reader.data) and i < limit {
        let b = bytes.get(reader.data, i)
        when b is {
            Option.some(value: v) => {
                if v >= 48 and v <= 57 then {
                    value = value * 10 + (v - 48)
                    digits = digits + 1
                    i = i + 1
                } else {
                    if digits > 0 then { return Option.some(value: value) }
                    return Option.none
                }
            }
            Option.none => { }
        }
    }
    if digits > 0 then { return Option.some(value: value) }
    return Option.none
}

function zigiomore_buf_reader_take(mutable reader: ZigIoBufReader, count: integer) -> Option<Bytes> {
    if count < 0 or count > zigiomore_buf_reader_remaining(reader) then { return Option.none }
    let out = bytes.slice(reader.data, reader.pos, reader.pos + count)
    reader.pos = reader.pos + count
    return Option.some(value: out)
}

function zigiomore_buf_reader_take_sentinel(mutable reader: ZigIoBufReader, sentinel: integer) -> Option<Bytes> {
    let found = zigiomore_buf_reader_peek_sentinel(reader, sentinel)
    when found is {
        Option.some(value: data) => {
            reader.pos = reader.pos + bytes.length(data)
            return Option.some(value: data)
        }
        Option.none => { return Option.none }
    }
}

function zigiomore_buf_reader_take_struct(mutable reader: ZigIoBufReader, count: integer) -> Option<Bytes> {
    return zigiomore_buf_reader_take(reader, count)
}

function zigiomore_buf_reader_take_struct_pointer(mutable reader: ZigIoBufReader, count: integer) -> Option<Bytes> {
    return zigiomore_buf_reader_take(reader, count)
}

function zigiomore_buf_reader_peek_struct(reader: ZigIoBufReader, count: integer) -> Bytes {
    return zigiomore_buf_reader_peek_array(reader, count)
}

function zigiomore_buf_reader_peek_struct_pointer(reader: ZigIoBufReader, count: integer) -> Bytes {
    return zigiomore_buf_reader_peek_array(reader, count)
}

function zigiomore_buf_reader_take_enum(mutable reader: ZigIoBufReader, count: integer) -> Option<integer> {
    if count <= 0 or count > zigiomore_buf_reader_remaining(reader) then { return Option.none }
    let mutable value = 0
    let mutable i = 0
    while i < count {
        let b = bytes.get(reader.data, reader.pos + i)
        when b is {
            Option.some(value: v) => { value = value * 256 + v }
            Option.none => { }
        }
        i = i + 1
    }
    reader.pos = reader.pos + count
    return Option.some(value: value)
}

function zigiomore_buf_reader_take_enum_nonexhaustive(mutable reader: ZigIoBufReader, count: integer) -> Option<integer> {
    return zigiomore_buf_reader_take_enum(reader, count)
}

function zigiomore_buf_reader_read_slice_endian(mutable reader: ZigIoBufReader, count: integer, big_endian: boolean) -> Option<Bytes> {
    let taken = zigiomore_buf_reader_take(reader, count)
    when taken is {
        Option.some(value: data) => {
            if not big_endian then { return Option.some(value: data) }
            let out = bytes.new(count)
            let mutable i = count - 1
            while i >= 0 {
                let b = bytes.get(data, i)
                when b is {
                    Option.some(value: v) => { bytes.append(out, v) }
                    Option.none => { }
                }
                i = i - 1
            }
            return Option.some(value: out)
        }
        Option.none => { return Option.none }
    }
}

function zigiomore_buf_reader_read_slice_endian_alloc(mutable reader: ZigIoBufReader, count: integer, big_endian: boolean) -> Option<Bytes> {
    return zigiomore_buf_reader_read_slice_endian(reader, count, big_endian)
}

function zigiomore_buf_reader_alloc_remaining_aligned_sentinel(reader: ZigIoBufReader, alignment: integer) -> Option<Bytes> {
    let data = zigiomore_buf_reader_peek(reader)
    return Option.some(value: data)
}

function zigiomore_buf_reader_writable_vector(reader: ZigIoBufReader, count: integer) -> Bytes {
    return bytes.new(count)
}
function zigiomore_buf_reader_writable_vector_posix(reader: ZigIoBufReader, count: integer) -> Bytes {
    return bytes.new(count)
}
function zigiomore_buf_reader_writable_vector_wsa(reader: ZigIoBufReader, count: integer) -> Bytes {
    return bytes.new(count)
}

function zigiomore_buf_reader_toss(mutable reader: ZigIoBufReader, count: integer) -> integer {
    let available = zigiomore_buf_reader_remaining(reader)
    let mutable n = available
    if count < available then { n = count }
    if n < 0 then { n = 0 }
    reader.pos = reader.pos + n
    return n
}
function zigiomore_buf_reader_toss_buffered(mutable reader: ZigIoBufReader) -> integer {
    return zigiomore_buf_reader_toss(reader, zigiomore_buf_reader_remaining(reader))
}
function zigiomore_buf_reader_rebase(reader: ZigIoBufReader, new_base: integer) -> ZigIoBufReader {
    return ZigIoBufReader(data: bytes.slice(reader.data, reader.pos, bytes.length(reader.data)), pos: 0)
}
function zigiomore_buf_reader_default_discard(mutable reader: ZigIoBufReader, count: integer) -> integer {
    return zigiomore_buf_reader_toss(reader, count)
}
function zigiomore_buf_reader_default_read_vec(mutable reader: ZigIoBufReader, count: integer) -> Option<Bytes> {
    return zigiomore_buf_reader_take(reader, count)
}
function zigiomore_buf_reader_default_rebase(reader: ZigIoBufReader) -> ZigIoBufReader {
    return ZigIoBufReader(data: bytes.slice(reader.data, reader.pos, bytes.length(reader.data)), pos: 0)
}

function zigiomore_buf_writer_init() -> ZigIoBufWriter {
    return ZigIoBufWriter(data: bytes.new(64), pos: 0)
}
function zigiomore_buf_writer_write_byte(mutable writer: ZigIoBufWriter, byte_value: integer) {
    bytes.append(writer.data, byte_value & 255)
    writer.pos = writer.pos + 1
}
function zigiomore_buf_writer_write_all(mutable writer: ZigIoBufWriter, data: Bytes) {
    bytes.append_bytes(writer.data, data)
    writer.pos = writer.pos + bytes.length(data)
}
function zigiomore_buf_writer_write_slice(mutable writer: ZigIoBufWriter, text: string) {
    bytes.append_string(writer.data, text)
    writer.pos = writer.pos + text.length()
}
function zigiomore_buf_writer_print_ascii(mutable writer: ZigIoBufWriter, text: string) {
    zigiomore_buf_writer_write_slice(writer, text)
}
function zigiomore_buf_writer_print_ascii_char(mutable writer: ZigIoBufWriter, ch: character) {
    bytes.append(writer.data, ch as integer)
    writer.pos = writer.pos + 1
}
function zigiomore_buf_writer_print_address(mutable writer: ZigIoBufWriter, address: integer) {
    zigiomore_buf_writer_write_slice(writer, "0x" + format.integer(address, 16))
}
function zigiomore_buf_writer_print_float_hex(mutable writer: ZigIoBufWriter, value: float) {
    zigiomore_buf_writer_write_slice(writer, format.scientific(value, 6))
}
function zigiomore_buf_writer_print_value(mutable writer: ZigIoBufWriter, text: string) {
    zigiomore_buf_writer_write_slice(writer, text)
}
function zigiomore_buf_writer_print_vector(mutable writer: ZigIoBufWriter, values: [integer]) {
    zigiomore_buf_writer_write_slice(writer, "[")
    let mutable i = 0
    while i < values.length() {
        if i > 0 then { zigiomore_buf_writer_write_slice(writer, ",") }
        zigiomore_buf_writer_write_slice(writer, format.integer(values[i]))
        i = i + 1
    }
    zigiomore_buf_writer_write_slice(writer, "]")
}
function zigiomore_buf_writer_buffered(writer: ZigIoBufWriter) -> integer {
    return bytes.length(writer.data)
}
function zigiomore_buf_writer_unused_capacity_len(writer: ZigIoBufWriter, capacity: integer) -> integer {
    let len = bytes.length(writer.data)
    if capacity <= len then { return 0 }
    return capacity - len
}
function zigiomore_buf_writer_unused_capacity_slice(writer: ZigIoBufWriter, capacity: integer) -> Bytes {
    let unused = zigiomore_buf_writer_unused_capacity_len(writer, capacity)
    return bytes.new(unused)
}
function zigiomore_buf_writer_consume(mutable writer: ZigIoBufWriter, count: integer) -> Bytes {
    let len = bytes.length(writer.data)
    let mutable n = len
    if count < len then { n = count }
    if n < 0 then { n = 0 }
    let out = bytes.slice(writer.data, 0, n)
    writer.data = bytes.slice(writer.data, n, len)
    writer.pos = bytes.length(writer.data)
    return out
}
function zigiomore_buf_writer_consume_all(mutable writer: ZigIoBufWriter) -> Bytes {
    return zigiomore_buf_writer_consume(writer, bytes.length(writer.data))
}
function zigiomore_buf_writer_advance(mutable writer: ZigIoBufWriter, count: integer) {
    writer.pos = writer.pos + count
}
function zigiomore_buf_writer_undo(mutable writer: ZigIoBufWriter, count: integer) {
    if count <= writer.pos then { writer.pos = writer.pos - count }
}
function zigiomore_buf_writer_write_byte_preserve(mutable writer: ZigIoBufWriter, byte_value: integer) {
    zigiomore_buf_writer_write_byte(writer, byte_value)
}
function zigiomore_buf_writer_write_struct(mutable writer: ZigIoBufWriter, data: Bytes) {
    zigiomore_buf_writer_write_all(writer, data)
}
function zigiomore_buf_writer_write_slice_swap(mutable writer: ZigIoBufWriter, data: Bytes) {
    let mutable i = bytes.length(data) - 1
    while i >= 0 {
        let b = bytes.get(data, i)
        when b is {
            Option.some(value: v) => { bytes.append(writer.data, v) }
            Option.none => { }
        }
        i = i - 1
    }
    writer.pos = bytes.length(writer.data)
}
function zigiomore_buf_writer_write_slice_endian(mutable writer: ZigIoBufWriter, data: Bytes, big_endian: boolean) {
    if big_endian then { zigiomore_buf_writer_write_all(writer, data) }
    else { zigiomore_buf_writer_write_slice_swap(writer, data) }
}
function zigiomore_buf_writer_write_splat_header(mutable writer: ZigIoBufWriter, byte_value: integer, count: integer) {
    let mutable i = 0
    while i < count {
        zigiomore_buf_writer_write_byte(writer, byte_value)
        i = i + 1
    }
}
function zigiomore_buf_writer_write_splat_header_limit(mutable writer: ZigIoBufWriter, byte_value: integer, count: integer, limit: integer) {
    let mutable n = limit
    if count < limit then { n = count }
    zigiomore_buf_writer_write_splat_header(writer, byte_value, n)
}
function zigiomore_buf_writer_count_splat(count: integer, byte_value: integer) -> integer {
    if byte_value == 0 then { return count }
    return count
}
function zigiomore_buf_writer_count_send_file_lower_bound(size: integer) -> integer {
    return size
}
function zigiomore_buf_writer_noop_flush(mutable writer: ZigIoBufWriter) {
    if writer.pos < 0 then { writer.pos = 0 }
    if writer.pos > bytes.length(writer.data) then { writer.pos = bytes.length(writer.data) }
}
function zigiomore_buf_writer_default_flush(mutable writer: ZigIoBufWriter) {
    bytes.clear(writer.data)
    writer.pos = 0
}
function zigiomore_buf_writer_noop_rebase(mutable writer: ZigIoBufWriter) {
    if writer.pos < 0 then { writer.pos = 0 }
    if writer.pos > bytes.length(writer.data) then { writer.pos = bytes.length(writer.data) }
}
// Zig's Writer.failing vtable returns error.WriteFailed from drain, rebase and
// sendFile; ErrorKind.io_failure is the corresponding X error kind.
function zigiomore_buf_writer_failing_drain(mutable writer: ZigIoBufWriter, data: Bytes) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "failing writer drain"))
}
function zigiomore_buf_writer_failing_rebase(mutable writer: ZigIoBufWriter) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "failing writer rebase"))
}
function zigiomore_buf_writer_failing_send_file(mutable writer: ZigIoBufWriter, size: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.io_failure, message: "failing writer send_file"))
}
function zigiomore_buf_writer_unreachable_drain(mutable writer: ZigIoBufWriter, data: Bytes) -> unit {
    testing.fail("unreachable writer drain")
}
function zigiomore_buf_writer_unreachable_rebase(mutable writer: ZigIoBufWriter) -> unit {
    testing.fail("unreachable writer rebase")
}
// Zig 0.17 std.Io.Writer.VTable.sendFile defaults to unimplementedSendFile,
// which returns error.Unimplemented to tell callers (sendFileHeader,
// sendFileAll) to fall back to an ordinary read/write loop
// (sendFileReading/sendFileReadingAll).  Its signature needs the File.Reader
// and limit that this X vtable shim does not carry, so returning
// ErrorKind.unsupported is the deliberate Zig-compatible behavior rather than
// a missing loop; use zigiomore.buf_writer_send_file_reading with bytes.
function zigiomore_buf_writer_unimplemented_send_file(mutable writer: ZigIoBufWriter, size: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "zigiomore: Writer.sendFile default (Zig error.Unimplemented); use send_file_reading"))
}
function zigiomore_buf_writer_send_file(mutable writer: ZigIoBufWriter, data: Bytes) {
    zigiomore_buf_writer_write_all(writer, data)
}
function zigiomore_buf_writer_send_file_all(mutable writer: ZigIoBufWriter, data: Bytes) {
    zigiomore_buf_writer_write_all(writer, data)
}
function zigiomore_buf_writer_send_file_header(mutable writer: ZigIoBufWriter, size: integer) {
    zigiomore_buf_writer_write_slice(writer, format.integer(size))
}
function zigiomore_buf_writer_send_file_reading(mutable writer: ZigIoBufWriter, data: Bytes) {
    zigiomore_buf_writer_write_all(writer, data)
}
function zigiomore_buf_writer_send_file_reading_all(mutable writer: ZigIoBufWriter, data: Bytes) {
    zigiomore_buf_writer_write_all(writer, data)
}
function zigiomore_buf_writer_from_array_list(data: Bytes) -> ZigIoBufWriter {
    return ZigIoBufWriter(data: data, pos: bytes.length(data))
}
function zigiomore_buf_writer_to_array_list(writer: ZigIoBufWriter) -> Bytes {
    return writer.data
}

function zigiomore_memory_map_read(map_value: ZigIoMemoryMap) -> Bytes {
    return map_value.data
}
function zigiomore_memory_map_write(mutable map_value: ZigIoMemoryMap, data: Bytes) -> integer {
    let n = bytes.length(data)
    let mutable i = 0
    while i < n {
        let b = bytes.get(data, i)
        when b is {
            Option.some(value: v) => { bytes.set(map_value.data, i, v) }
            Option.none => { }
        }
        i = i + 1
    }
    return n
}
function zigiomore_memory_map_set_length(mutable map_value: ZigIoMemoryMap, length: integer) -> Result<unit, Error> {
    let current = bytes.length(map_value.data)
    if length <= current then {
        bytes.truncate(map_value.data, length)
        return Result.ok(value: ())
    }
    let mutable i = current
    while i < length {
        bytes.append(map_value.data, 0)
        i = i + 1
    }
    return Result.ok(value: ())
}
function zigiomore_memory_map_destroy(mutable map_value: ZigIoMemoryMap) {
    bytes.clear(map_value.data)
}
function zigiomore_file_create_memory_map(file_path: string) -> Result<ZigIoMemoryMap, Error> {
    when filesystem.read_bytes(file_path) is {
        Result.ok(value: data) => { return Result.ok(value: ZigIoMemoryMap(data: bytes.copy(data))) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}
function zigiomore_file_set_length(file_path: string, length: integer) -> Result<unit, Error> {
    when filesystem.read_bytes(file_path) is {
        Result.ok(value: data) => {
            let current = bytes.length(data)
            if length <= current then {
                let shortened = bytes.slice(data, 0, length)
                return filesystem.write_bytes(file_path, shortened)
            }
            let out = bytes.copy(data)
            let mutable i = current
            while i < length {
                bytes.append(out, 0)
                i = i + 1
            }
            return filesystem.write_bytes(file_path, out)
        }
        Result.error(problem: e) => {
            if length == 0 then { return filesystem.write_bytes(file_path, bytes.new(0)) }
            return Result.error(problem: e)
        }
    }
}

function zigiomore_reader_ending() -> ZigIoBufReader {
    return ZigIoBufReader(data: bytes.new(0), pos: 0)
}
function zigiomore_writer_align_buffer(writer: ZigIoBufWriter, alignment: integer) -> ZigIoBufWriter {
    return writer
}
function zigiomore_writer_rebase(writer: ZigIoBufWriter) -> ZigIoBufWriter {
    return writer
}
