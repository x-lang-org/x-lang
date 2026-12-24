// X standard library: additional byte-stream helpers (module iopt)
//
// Handle-based counterparts for the Go io helpers: an in-memory buffered
// pipe, MultiReader/MultiWriter over handles, TeeReader, NopCloser,
// ReadAtLeast and SectionReader/OffsetWriter over seekable file handles.

module iopt

import bytes
import errors
import filesystem
import io
import osx

record Pipe {
    buffer: Bytes,
    read_position: integer,
    closed_read: boolean,
    closed_write: boolean,
    read_error: string,
    write_error: string,
}

record MultiReader {
    handles: [integer],
    index: integer,
}

record MultiWriter {
    handles: [integer],
}

record TeeReader {
    handle: integer,
    sink: integer,
}

record NopCloser {
    handle: integer,
}

record SectionReader {
    handle: integer,
    base: integer,
    limit: integer,
    offset: integer,
}

record OffsetWriter {
    handle: integer,
    base: integer,
    offset: integer,
}

function iopt_pipe() -> Pipe {
    return Pipe(
        buffer: bytes.new(),
        read_position: 0,
        closed_read: false,
        closed_write: false,
        read_error: "",
        write_error: "")
}

function iopt_pipe_read(mutable pipe: Pipe, max_bytes: integer) -> Result<Bytes, Error> {
    if max_bytes < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iopt.pipe_read: max_bytes must not be negative"))
    }
    if pipe.read_error.length() > 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.io_failure,
            message: pipe.read_error))
    }
    let available = bytes.length(pipe.buffer) - pipe.read_position
    if available <= 0 then {
        if pipe.closed_write then {
            return Result.ok(value: bytes.new())
        }
        return Result.ok(value: bytes.new())
    }
    let mutable take = max_bytes
    if take > available then {
        take = available
    }
    let data = bytes.slice(pipe.buffer, pipe.read_position, pipe.read_position + take)
    pipe.read_position += take
    if pipe.read_position >= bytes.length(pipe.buffer) then {
        bytes.clear(pipe.buffer)
        pipe.read_position = 0
    }
    return Result.ok(value: data)
}

function iopt_pipe_write(mutable pipe: Pipe, data: Bytes) -> Result<integer, Error> {
    if pipe.write_error.length() > 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.io_failure,
            message: pipe.write_error))
    }
    if pipe.closed_read then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "io: read end of pipe is closed"))
    }
    if pipe.closed_write then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "io: write end of pipe is closed"))
    }
    bytes.append_bytes(pipe.buffer, data)
    return Result.ok(value: bytes.length(data))
}

function iopt_pipe_close_read(mutable pipe: Pipe) -> Result<unit, Error> {
    pipe.closed_read = true
    return Result.ok(value: ())
}

function iopt_pipe_close_read_error(mutable pipe: Pipe, message: string) -> Result<unit, Error> {
    pipe.closed_read = true
    pipe.read_error = message
    return Result.ok(value: ())
}

function iopt_pipe_close_write(mutable pipe: Pipe) -> Result<unit, Error> {
    pipe.closed_write = true
    return Result.ok(value: ())
}

function iopt_pipe_close_write_error(mutable pipe: Pipe, message: string) -> Result<unit, Error> {
    pipe.closed_write = true
    pipe.write_error = message
    return Result.ok(value: ())
}

function iopt_multi_reader(handles: [integer]) -> MultiReader {
    return MultiReader(handles: handles, index: 0)
}

function iopt_multi_reader_read(mutable reader: MultiReader, max_bytes: integer) -> Result<Bytes, Error> {
    while reader.index < reader.handles.length() {
        let data = io.read(reader.handles[reader.index], max_bytes)
        when data is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                if bytes.length(chunk) > 0 then {
                    return Result.ok(value: chunk)
                }
            }
        }
        reader.index += 1
    }
    return Result.ok(value: bytes.new())
}

function iopt_multi_writer(handles: [integer]) -> MultiWriter {
    return MultiWriter(handles: handles)
}

function iopt_multi_writer_write(writer: MultiWriter, data: Bytes) -> Result<integer, Error> {
    let mutable index = 0
    while index < writer.handles.length() {
        let written = io.write_all(writer.handles[index], data)
        when written is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        index += 1
    }
    return Result.ok(value: bytes.length(data))
}

function iopt_tee_reader(handle: integer, sink: integer) -> TeeReader {
    return TeeReader(handle: handle, sink: sink)
}

function iopt_tee_reader_read(reader: TeeReader, max_bytes: integer) -> Result<Bytes, Error> {
    let data = io.read(reader.handle, max_bytes)
    when data is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: chunk) => {
            if bytes.length(chunk) > 0 then {
                let written = io.write_all(reader.sink, chunk)
                when written is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: _) => { }
                }
            }
            return Result.ok(value: chunk)
        }
    }
}

function iopt_nop_closer(handle: integer) -> NopCloser {
    return NopCloser(handle: handle)
}

function iopt_nop_closer_read(closer: NopCloser, max_bytes: integer) -> Result<Bytes, Error> {
    return io.read(closer.handle, max_bytes)
}

function iopt_nop_closer_close(closer: NopCloser) -> Result<unit, Error> {
    return Result.ok(value: ())
}

function iopt_read_at_least(handle: integer, minimum: integer) -> Result<Bytes, Error> {
    if minimum < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iopt.read_at_least: minimum must not be negative"))
    }
    let out = bytes.new()
    while bytes.length(out) < minimum {
        let remaining = minimum - bytes.length(out)
        let chunk = io.read(handle, remaining)
        when chunk is {
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_data,
                        message: "iopt.read_at_least: unexpected end of input"))
                }
                bytes.append_bytes(out, data)
            }
        }
    }
    return Result.ok(value: out)
}

function iopt_discard() -> Result<integer, Error> {
    let opened = filesystem.open(osx.dev_null(), read: false, write: true)
    when opened is {
        Result.ok(value: file) => {
            return Result.ok(value: file.handle)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function iopt_new_section_reader(handle: integer, offset: integer, limit: integer) -> SectionReader {
    return SectionReader(handle: handle, base: offset, limit: limit, offset: 0)
}

function iopt_section_reader_read(mutable section: SectionReader, max_bytes: integer) -> Result<Bytes, Error> {
    if section.offset >= section.limit then {
        return Result.ok(value: bytes.new())
    }
    let mutable count = max_bytes
    let remaining = section.limit - section.offset
    if count > remaining then {
        count = remaining
    }
    if count <= 0 then {
        return Result.ok(value: bytes.new())
    }
    let file = File(handle: section.handle)
    let data = osx.file_read_at(file, section.base + section.offset, count)
    when data is {
        Result.ok(value: chunk) => {
            section.offset += bytes.length(chunk)
            return Result.ok(value: chunk)
        }
        Result.error(problem: e) => {
            let kind_code = errors.kind_code(e.kind)
            if kind_code == errors.kind_code(ErrorKind.invalid_data) then {
                return Result.ok(value: bytes.new())
            }
            return Result.error(problem: e)
        }
    }
}

function iopt_section_reader_read_at(section: SectionReader, offset: integer, count: integer) -> Result<Bytes, Error> {
    if offset < 0 or offset >= section.limit then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.io_failure,
            message: "iopt.section_reader_read_at: offset out of section"))
    }
    let mutable amount = count
    let remaining = section.limit - offset
    if amount > remaining then {
        amount = remaining
    }
    let file = File(handle: section.handle)
    return osx.file_read_at(file, section.base + offset, amount)
}

function iopt_section_reader_seek(mutable section: SectionReader, offset: integer, whence: integer) -> Result<integer, Error> {
    let mutable target = 0
    if whence == 0 then {
        target = offset
    } else if whence == 1 then {
        target = section.offset + offset
    } else if whence == 2 then {
        target = section.limit + offset
    } else {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iopt.section_reader_seek: invalid whence"))
    }
    if target < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iopt.section_reader_seek: negative position"))
    }
    section.offset = target
    return Result.ok(value: target)
}

function iopt_section_reader_size(section: SectionReader) -> integer {
    return section.limit
}

function iopt_section_reader_outer(section: SectionReader) -> (integer, integer) {
    return (section.base, section.limit)
}

function iopt_new_offset_writer(handle: integer, offset: integer) -> OffsetWriter {
    return OffsetWriter(handle: handle, base: offset, offset: 0)
}

function iopt_offset_writer_write(mutable writer: OffsetWriter, data: Bytes) -> Result<integer, Error> {
    let file = File(handle: writer.handle)
    let moved = filesystem.file_seek(file, writer.base + writer.offset, 0)
    when moved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let written = filesystem.file_write_all(file, data)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => {
            writer.offset += bytes.length(data)
            return Result.ok(value: bytes.length(data))
        }
    }
}

function iopt_offset_writer_write_at(writer: OffsetWriter, data: Bytes, offset: integer) -> Result<integer, Error> {
    let file = File(handle: writer.handle)
    let moved = filesystem.file_seek(file, writer.base + offset, 0)
    when moved is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let written = filesystem.file_write_all(file, data)
    when written is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { return Result.ok(value: bytes.length(data)) }
    }
}

function iopt_offset_writer_seek(mutable writer: OffsetWriter, offset: integer, whence: integer) -> Result<integer, Error> {
    let mutable target = 0
    if whence == 0 then {
        target = offset
    } else if whence == 1 then {
        target = writer.offset + offset
    } else {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iopt.offset_writer_seek: unsupported whence"))
    }
    if target < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "iopt.offset_writer_seek: negative offset"))
    }
    writer.offset = target
    return Result.ok(value: target)
}

record LimitedReader {
    reader: integer,
    n: integer,
}

function iopt_limited_reader(handle: integer, limit: integer) -> LimitedReader {
    return LimitedReader(reader: handle, n: limit)
}

function iopt_limited_reader_read(mutable limited: LimitedReader, max_bytes: integer) -> Result<Bytes, Error> {
    if limited.n <= 0 then {
        return Result.ok(value: bytes.new())
    }
    let mutable request = max_bytes
    if request > limited.n then {
        request = limited.n
    }
    let result = io.read(limited.reader, request)
    when result is {
        Result.ok(value: data) => {
            limited.n -= bytes.length(data)
            return Result.ok(value: data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}
