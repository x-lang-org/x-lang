// gzip stream helpers mirroring compress/gzip (RFC 1952) backed by compression.x.

module gzip

import bytes
import compression
import errors
import hash
import parse

constant GZIP_NO_COMPRESSION = 0
constant GZIP_BEST_SPEED = 1
constant GZIP_BEST_COMPRESSION = 9
constant GZIP_DEFAULT_COMPRESSION = -1
constant GZIP_HUFFMAN_ONLY = -2

record GzipHeader {
    comment: string,
    extra: Bytes,
    mod_time: string,
    name: string,
    os: integer,
}

record GzipReader {
    header: GzipHeader,
    data: Bytes,
    multistream: boolean,
    max_output: integer,
    closed: boolean,
    output: Bytes,
    position: integer,
    loaded: boolean,
}

record GzipWriter {
    header: GzipHeader,
    level: integer,
    buffer: Bytes,
    closed: boolean,
}

function gzip_level_value(level: integer) -> integer {
    if level < 0 then { return 6 }
    if level > 9 then { return 9 }
    return level
}

function gzip_compress(data: Bytes, level: integer = -1) -> Result<Bytes, Error> {
    return compression.gzip_compress(data, gzip_level_value(level))
}

function gzip_decompress(data: Bytes, max_output: integer = 67108864) -> Result<Bytes, Error> {
    return compression.gzip_decompress(data, max_output)
}

function gzip_empty_header() -> GzipHeader {
    return GzipHeader(comment: "", extra: bytes.new(), mod_time: "", name: "", os: 255)
}

function gzip_u16_le(data: Bytes, offset: integer) -> integer {
    return (_runtime_bytes_get(data, offset) & 255) | ((_runtime_bytes_get(data, offset + 1) & 255) << 8)
}

function gzip_u32_le(data: Bytes, offset: integer) -> integer {
    let b0 = _runtime_bytes_get(data, offset) & 255
    let b1 = _runtime_bytes_get(data, offset + 1) & 255
    let b2 = _runtime_bytes_get(data, offset + 2) & 255
    let b3 = _runtime_bytes_get(data, offset + 3) & 255
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

// Reads a NUL-terminated string starting at position and returns the decoded
// text and the offset just past the terminator.
function gzip_read_cstring(data: Bytes, position: integer, limit: integer) -> (string, integer) {
    let mutable pos = position
    while pos < limit and _runtime_bytes_get(data, pos) != 0 {
        pos += 1
    }
    let raw = bytes.slice(data, position, pos)
    let mutable text = ""
    when bytes.to_string(raw) is {
        Result.ok(value: s) => { text = s }
        Result.error(problem: e) => { text = "" }
    }
    if pos < limit then { pos += 1 }
    return (text, pos)
}

// Parses and validates the RFC 1952 member header, returning the header
// metadata and the byte offset of the DEFLATE stream.
function gzip_parse_header(data: Bytes) -> Result<(GzipHeader, integer), Error> {
    let total = bytes.length(data)
    if total < 18 then {
        return Result.error(problem: gzip_err_header())
    }
    if _runtime_bytes_get(data, 0) != 31 or _runtime_bytes_get(data, 1) != 139 then {
        return Result.error(problem: gzip_err_header())
    }
    if _runtime_bytes_get(data, 2) != 8 then {
        return Result.error(problem: gzip_err_header())
    }
    let flags = _runtime_bytes_get(data, 3)
    if (flags & 224) != 0 then {
        return Result.error(problem: gzip_err_header())
    }
    let mtime = gzip_u32_le(data, 4)
    let os = _runtime_bytes_get(data, 9) & 255
    let trailer_start = total - 8
    let mutable pos = 10
    let mutable extra = bytes.new()
    let mutable name = ""
    let mutable comment = ""
    if (flags & 4) != 0 then {
        if pos + 2 > trailer_start then { return Result.error(problem: gzip_err_header()) }
        let extra_length = gzip_u16_le(data, pos)
        pos += 2
        if pos + extra_length > trailer_start then { return Result.error(problem: gzip_err_header()) }
        extra = bytes.slice(data, pos, pos + extra_length)
        pos += extra_length
    }
    if (flags & 8) != 0 then {
        if pos >= trailer_start then { return Result.error(problem: gzip_err_header()) }
        let parsed = gzip_read_cstring(data, pos, trailer_start)
        let (text, next) = parsed
        name = text
        pos = next
    }
    if (flags & 16) != 0 then {
        if pos >= trailer_start then { return Result.error(problem: gzip_err_header()) }
        let parsed = gzip_read_cstring(data, pos, trailer_start)
        let (text, next) = parsed
        comment = text
        pos = next
    }
    if (flags & 2) != 0 then {
        if pos + 2 > trailer_start then { return Result.error(problem: gzip_err_header()) }
        let expected = gzip_u16_le(data, pos)
        let actual = hash.crc32(bytes.slice(data, 0, pos)) & 65535
        if expected != actual then {
            return Result.error(problem: gzip_err_checksum())
        }
        pos += 2
    }
    if pos > trailer_start then { return Result.error(problem: gzip_err_header()) }
    let mutable mod_text = ""
    if mtime != 0 then {
        mod_text = string(mtime)
    }
    let header = GzipHeader(comment: comment, extra: extra, mod_time: mod_text, name: name, os: os)
    return Result.ok(value: (header, pos))
}

function gzip_new_reader(data: Bytes, max_output: integer = 67108864) -> GzipReader {
    let mutable header = gzip_empty_header()
    when gzip_parse_header(data) is {
        Result.ok(value: parsed) => {
            let (h, offset) = parsed
            header = h
        }
        Result.error(problem: e) => { }
    }
    return GzipReader(header: header, data: data, multistream: true, max_output: max_output, closed: false, output: bytes.new(), position: 0, loaded: false)
}

function gzip_reader_header(reader: GzipReader) -> GzipHeader {
    return reader.header
}

function gzip_reader_read(reader: GzipReader) -> Result<Bytes, Error> {
    let mutable r = reader
    if r.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "gzip: reader is closed"))
    }
    if not r.loaded then {
        let inflated = compression.gzip_decompress_mode(r.data, r.max_output, r.multistream)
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

function gzip_reader_close(reader: GzipReader) -> unit {
    let mutable r = reader
    r.closed = true
}

function gzip_reader_multistream(reader: GzipReader) -> boolean {
    return reader.multistream
}

function gzip_reader_set_multistream(mutable reader: GzipReader, multistream: boolean) -> unit {
    if reader.multistream != multistream then {
        reader.multistream = multistream
        reader.loaded = false
        reader.output = bytes.new()
        reader.position = 0
    }
}

// Resets the reader to a fresh gzip stream, re-parsing its header metadata and
// restoring the default multistream setting (Go gzip.Reader.Reset).  Records
// have reference semantics, so the updated reader is returned as well as
// mutated in place for callers that keep the original binding.
function gzip_reader_reset(reader: GzipReader, data: Bytes) -> GzipReader {
    let mutable header = gzip_empty_header()
    when gzip_parse_header(data) is {
        Result.ok(value: parsed) => {
            let (h, offset) = parsed
            header = h
        }
        Result.error(problem: e) => { }
    }
    let mutable r = reader
    r.header = header
    r.data = data
    r.multistream = true
    r.closed = false
    r.loaded = false
    r.output = bytes.new()
    r.position = 0
    return r
}

function gzip_new_writer(level: integer = -1) -> GzipWriter {
    return GzipWriter(header: gzip_empty_header(), level: level, buffer: bytes.new(), closed: false)
}

function gzip_new_writer_level(level: integer) -> GzipWriter {
    return gzip_new_writer(level)
}

function gzip_writer_write(mutable writer: GzipWriter, data: Bytes) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "gzip: write after close"))
    }
    bytes.append_bytes(writer.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function gzip_writer_flush(mutable writer: GzipWriter) -> Result<integer, Error> {
    if writer.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "gzip: write after close"))
    }
    // The writer buffers uncompressed bytes in memory and emits the gzip
    // member at Close; there is no external sink to flush.
    return Result.ok(value: 0)
}

function gzip_writer_close(mutable writer: GzipWriter) -> Result<Bytes, Error> {
    if writer.closed then {
        return Result.ok(value: bytes.new())
    }
    let header = writer.header
    let extra_length = bytes.length(header.extra)
    if extra_length > 65535 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "gzip: extra field is too large"))
    }
    let name_bytes = bytes.from_string(header.name)
    let comment_bytes = bytes.from_string(header.comment)
    let mutable flags = 0
    if extra_length > 0 then { flags = flags | 4 }
    if name_bytes.length() > 0 then { flags = flags | 8 }
    if comment_bytes.length() > 0 then { flags = flags | 16 }
    let mutable mtime = 0
    when parse.integer(header.mod_time, 10) is {
        Result.ok(value: parsed_time) => {
            if parsed_time > 0 then {
                mtime = parsed_time & 4294967295
            }
        }
        Result.error(problem: e) => { }
    }
    let compressed = compression.deflate(writer.buffer, gzip_level_value(writer.level))
    when compressed is {
        Result.ok(value: raw) => {
            let out = bytes.new()
            bytes.append(out, 31)
            bytes.append(out, 139)
            bytes.append(out, 8)
            bytes.append(out, flags)
            compression.append_u32_le(out, mtime)
            bytes.append(out, 0)
            bytes.append(out, header.os & 255)
            if extra_length > 0 then {
                bytes.append(out, extra_length & 255)
                bytes.append(out, (extra_length >> 8) & 255)
                bytes.append_bytes(out, header.extra)
            }
            if name_bytes.length() > 0 then {
                bytes.append_bytes(out, name_bytes)
                bytes.append(out, 0)
            }
            if comment_bytes.length() > 0 then {
                bytes.append_bytes(out, comment_bytes)
                bytes.append(out, 0)
            }
            bytes.append_bytes(out, raw)
            compression.append_u32_le(out, hash.crc32(writer.buffer))
            compression.append_u32_le(out, bytes.length(writer.buffer) & 4294967295)
            writer.closed = true
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gzip: compress failed"))
}

function gzip_writer_reset(mutable writer: GzipWriter, data: Bytes) -> GzipWriter {
    writer.buffer = bytes.copy(data)
    writer.closed = false
    return writer
}

function gzip_err_checksum() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "gzip: invalid checksum")
}

function gzip_err_header() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "gzip: invalid header")
}
