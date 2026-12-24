// zlib stream helpers mirroring compress/zlib (RFC 1950) backed by compression.x.

module zlib

import bytes
import compression
import errors

constant ZLIB_NO_COMPRESSION = 0
constant ZLIB_BEST_SPEED = 1
constant ZLIB_BEST_COMPRESSION = 9
constant ZLIB_DEFAULT_COMPRESSION = -1
constant ZLIB_HUFFMAN_ONLY = -2

record ZlibWriter {
    level: integer,
    buffer: Bytes,
    closed: boolean,
}

record ZlibReader {
    data: Bytes,
    max_output: integer,
    output: Bytes,
    position: integer,
    loaded: boolean,
}

function zlib_level_value(level: integer) -> integer {
    if level < 0 then { return 6 }
    if level > 9 then { return 9 }
    return level
}

function zlib_compress(data: Bytes, level: integer = -1) -> Result<Bytes, Error> {
    return compression.zlib_compress(data, zlib_level_value(level))
}

function zlib_decompress(data: Bytes, max_output: integer = 67108864) -> Result<Bytes, Error> {
    return compression.zlib_decompress(data, max_output)
}

function zlib_new_writer(level: integer = -1) -> ZlibWriter {
    return ZlibWriter(level: level, buffer: bytes.new(), closed: false)
}

function zlib_writer_write(mutable writer: ZlibWriter, data: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zlib: write after close"))
    }
    bytes.append_bytes(writer.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function zlib_writer_flush(mutable writer: ZlibWriter) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "zlib: write after close"))
    }
    // The writer buffers uncompressed bytes in memory and emits the zlib
    // stream at Close; there is no external sink to flush.
    return Result.ok(value: 0)
}

function zlib_writer_close(mutable writer: ZlibWriter) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.ok(value: bytes.new())
    }
    let compressed = compression.zlib_compress(writer.buffer, zlib_level_value(writer.level))
    when compressed is {
        Result.ok(value: out) => {
            writer.closed = true
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "zlib: compress failed"))
}

function zlib_writer_reset(mutable writer: ZlibWriter, data: Bytes, level: integer = -1) -> ZlibWriter {
    let mutable new_level = writer.level
    if level >= 0 then { new_level = level }
    writer.level = new_level
    writer.buffer = bytes.copy(data)
    writer.closed = false
    return writer
}

function zlib_new_reader(data: Bytes, max_output: integer = 67108864) -> ZlibReader {
    return ZlibReader(data: data, max_output: max_output, output: bytes.new(), position: 0, loaded: false)
}

function zlib_reader_read(reader: ZlibReader) -> Result<Bytes, Error> {
    let mutable r = reader
    if not r.loaded then {
        let inflated = compression.zlib_decompress(r.data, r.max_output)
        when inflated is {
            Result.ok(value: data) => {
                r.output = data
                r.position = 0
                r.loaded = true
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let total = bytes.length(r.output)
    if r.position >= total then {
        return Result.ok(value: bytes.new())
    }
    let start = r.position
    r.position = total
    return Result.ok(value: bytes.slice(r.output, start, total))
}

function zlib_reset_reader(data: Bytes, max_output: integer = 67108864) -> ZlibReader {
    return zlib_new_reader(data, max_output)
}

function zlib_err_checksum() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "zlib: invalid checksum")
}

function zlib_err_header() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "zlib: invalid header")
}

function zlib_err_dictionary() -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: "zlib: invalid dictionary")
}
