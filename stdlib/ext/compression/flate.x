// DEFLATE stream helpers mirroring compress/flate: compression levels,
// stored/fixed Huffman reading and writing backed by compression.x.

module flate

import bytes
import compression
import errors

constant FLATE_NO_COMPRESSION = 0
constant FLATE_BEST_SPEED = 1
constant FLATE_BEST_COMPRESSION = 9
constant FLATE_DEFAULT_COMPRESSION = -1
constant FLATE_HUFFMAN_ONLY = -2

record FlateReader {
    data: Bytes,
    max_output: integer,
    output: Bytes,
    position: integer,
    loaded: boolean,
}

record FlateWriter {
    level: integer,
    buffer: Bytes,
    closed: boolean,
}

record FlateReadError {
    err: string,
    offset: integer,
}

record FlateWriteError {
    err: string,
    offset: integer,
}

record FlateCorruptInputError {
    message: string,
}

record FlateInternalError {
    message: string,
}

function flate_level_value(level: integer) -> integer {
    if level < 0 then { return 6 }
    if level > 9 then { return 9 }
    return level
}

function flate_new_reader(data: Bytes, max_output: integer = 67108864) -> FlateReader {
    return FlateReader(data: data, max_output: max_output, output: bytes.new(), position: 0, loaded: false)
}

function flate_reader_load(reader: FlateReader) -> Result<unit, Error> {
    let mutable r = reader
    if r.loaded then { return Result.ok(value: ()) }
    let inflated = compression.inflate(r.data, r.max_output)
    when inflated is {
        Result.ok(value: data) => {
            r.output = data
            r.position = 0
            r.loaded = true
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "flate: read failed"))
}

function flate_reader_read(reader: FlateReader) -> Result<Bytes, Error> {
    let loaded = flate_reader_load(reader)
    when loaded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ignored) => { }
    }
    let mutable r = reader
    let total = bytes.length(r.output)
    if r.position >= total then {
        return Result.ok(value: bytes.new())
    }
    let start = r.position
    r.position = total
    return Result.ok(value: bytes.slice(r.output, start, total))
}

function flate_reader_read_byte(reader: FlateReader) -> Result<integer, Error> {
    let loaded = flate_reader_load(reader)
    when loaded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ignored) => { }
    }
    let mutable r = reader
    if r.position >= bytes.length(r.output) then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "flate: EOF"))
    }
    let value = _runtime_bytes_get(r.output, r.position) & 255
    r.position += 1
    return Result.ok(value: value)
}

function flate_decompress(data: Bytes, max_output: integer = 67108864) -> Result<Bytes, Error> {
    return compression.inflate(data, max_output)
}

function flate_new_writer(level: integer = -1) -> FlateWriter {
    return FlateWriter(level: level, buffer: bytes.new(), closed: false)
}

function flate_writer_write(mutable writer: FlateWriter, data: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "flate: write after close"))
    }
    bytes.append_bytes(writer.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function flate_writer_flush(mutable writer: FlateWriter) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "flate: write after close"))
    }
    // The writer accumulates uncompressed bytes in memory and emits the
    // DEFLATE stream at Close; there is no external sink to flush.
    return Result.ok(value: 0)
}

function flate_writer_close(mutable writer: FlateWriter) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.ok(value: bytes.new())
    }
    let compressed = compression.deflate(writer.buffer, flate_level_value(writer.level))
    when compressed is {
        Result.ok(value: out) => {
            writer.closed = true
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "flate: compress failed"))
}

function flate_compress(data: Bytes, level: integer = -1) -> Result<Bytes, Error> {
    return compression.deflate(data, flate_level_value(level))
}

function flate_writer_reset(mutable writer: FlateWriter, data: Bytes, level: integer = -1) -> FlateWriter {
    let mutable new_level = writer.level
    if level >= 0 then { new_level = level }
    writer.level = new_level
    writer.buffer = bytes.copy(data)
    writer.closed = false
    return writer
}

function flate_reset_reader(data: Bytes, max_output: integer = 67108864) -> FlateReader {
    return flate_new_reader(data, max_output)
}

function flate_corrupt_input_error_message(e: FlateCorruptInputError) -> string {
    return e.message
}

function flate_internal_error_message(e: FlateInternalError) -> string {
    return e.message
}

function flate_read_error_message(e: FlateReadError) -> string {
    return "flate: " + e.err + " at offset " + string(e.offset)
}

function flate_write_error_message(e: FlateWriteError) -> string {
    return "flate: " + e.err + " at offset " + string(e.offset)
}
