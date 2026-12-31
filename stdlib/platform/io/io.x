// X standard library: byte streams, standard handles and buffering (module io)
//
// Handles are integers returned by io.stdin/io.stdout/io.stderr and by
// filesystem.open.  Memory (Bytes) is managed by the GC; OS handles are
// explicit resources closed with io.close or filesystem.close.  This concrete
// handle API is the current-subset form of the design's Reader/Writer
// interfaces.

module io

import bytes
import errors

record BufferedReader {
    handle: integer,
    capacity: integer,
    buffer: Bytes,
    position: integer,
}

record BufferedWriter {
    handle: integer,
    capacity: integer,
    buffer: Bytes,
}

function io_min_integer(a: integer, b: integer) -> integer {
    if a < b then {
        return a
    }
    return b
}

function io_stdin() -> integer {
    return _runtime_io_stdin()
}

function io_stdout() -> integer {
    return _runtime_io_stdout()
}

function io_stderr() -> integer {
    return _runtime_io_stderr()
}

function io_read(handle: integer, max_bytes: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_io_read(handle, max_bytes)
    if status == 0 then {
        return Result.ok(value: payload)
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function io_write(handle: integer, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_write(handle, data)
    if status == 0 then {
        return Result.ok(value: payload)
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function io_write_all(handle: integer, data: Bytes) -> Result<unit, Error> {
    let total = bytes.length(data)
    let mutable written = 0
    while written < total {
        let chunk = bytes.slice(data, written, total)
        let step = io_write(handle, chunk)
        when step is {
            Result.ok(value: count) => {
                if count <= 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.io_failure,
                        message: "io.write_all: write made no progress"))
                }
                written += count
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: ())
}

function io_write_text(handle: integer, text: string) -> Result<unit, Error> {
    return io_write_all(handle, bytes.from_string(text))
}

function io_flush(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_io_flush(handle)
    if status == 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function io_close(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_io_close(handle)
    if status == 0 then {
        return Result.ok(value: ())
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function io_is_closed(handle: integer) -> boolean {
    return _runtime_io_is_closed(handle)
}

function io_read_all(handle: integer) -> Result<Bytes, Error> {
    let out = bytes.new()
    let mutable done = false
    while not done {
        let chunk = io_read(handle, 65536)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    done = true
                } else {
                    bytes.append_bytes(out, data)
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: out)
}

function io_read_all_text(handle: integer) -> Result<string, Error> {
    let all = io_read_all(handle)
    when all is {
        Result.ok(value: data) => {
            return bytes.to_string(data)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function io_read_line(handle: integer) -> Result<Option<string>, Error> {
    let (status, has_line, data) = _runtime_io_read_line(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, data))
    }
    if not has_line then {
        return Result.ok(value: Option.none)
    }
    let converted = bytes.to_string(data)
    when converted is {
        Result.ok(value: text) => {
            return Result.ok(value: Option.some(value: text))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function io_copy(reader: integer, writer: integer) -> Result<integer, Error> {
    let mutable total = 0
    let mutable done = false
    while not done {
        let chunk = io_read(reader, 65536)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    done = true
                } else {
                    let written = io_write_all(writer, data)
                    when written is {
                        Result.ok(value: ignored) => {
                            total += bytes.length(data)
                        }
                        Result.error(problem: e) => {
                            return Result.error(problem: e)
                        }
                    }
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: total)
}

function io_buffered_reader(handle: integer, capacity: integer = 65536) -> BufferedReader {
    if capacity <= 0 then {
        errors.panic("io.buffered_reader: capacity must be positive")
    }
    return BufferedReader(
        handle: handle,
        capacity: capacity,
        buffer: bytes.new(),
        position: 0)
}

function io_buffered_read(mutable reader: BufferedReader, max_bytes: integer) -> Result<Bytes, Error> {
    if max_bytes <= 0 then {
        errors.panic("io.buffered_read: max_bytes must be positive")
    }
    let available = bytes.length(reader.buffer) - reader.position
    if available <= 0 then {
        let mutable request = reader.capacity
        if max_bytes > request then {
            request = max_bytes
        }
        let chunk = io_read(reader.handle, request)
        when chunk is {
            Result.ok(value: data) => {
                reader.buffer = data
                reader.position = 0
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    let remaining = bytes.length(reader.buffer) - reader.position
    if remaining <= 0 then {
        return Result.ok(value: bytes.new())
    }
    let take = io_min_integer(max_bytes, remaining)
    let data = bytes.slice(reader.buffer, reader.position, reader.position + take)
    reader.position += take
    return Result.ok(value: data)
}

function io_buffered_read_line(mutable reader: BufferedReader) -> Result<Option<string>, Error> {
    let line = bytes.new()
    let mutable done = false
    while not done {
        let chunk = io_buffered_read(reader, 1)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    done = true
                } else {
                    let byte = bytes.at(data, 0)
                    bytes.append(line, byte)
                    if byte == 10 then {
                        done = true
                    }
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    let mutable count = bytes.length(line)
    if count == 0 then {
        return Result.ok(value: Option.none)
    }
    if bytes.at(line, count - 1) == 10 then {
        count -= 1
        if count > 0 and bytes.at(line, count - 1) == 13 then {
            count -= 1
        }
    }
    let trimmed = bytes.slice(line, 0, count)
    let converted = bytes.to_string(trimmed)
    when converted is {
        Result.ok(value: text) => {
            return Result.ok(value: Option.some(value: text))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function io_buffered_writer(handle: integer, capacity: integer = 65536) -> BufferedWriter {
    if capacity <= 0 then {
        errors.panic("io.buffered_writer: capacity must be positive")
    }
    return BufferedWriter(
        handle: handle,
        capacity: capacity,
        buffer: bytes.new())
}

function io_buffered_write(mutable writer: BufferedWriter, data: Bytes) -> Result<unit, Error> {
    bytes.append_bytes(writer.buffer, data)
    if bytes.length(writer.buffer) >= writer.capacity then {
        let flushed = io_write_all(writer.handle, writer.buffer)
        when flushed is {
            Result.ok(value: ignored) => {
                bytes.clear(writer.buffer)
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: ())
}

function io_buffered_write_text(mutable writer: BufferedWriter, text: string) -> Result<unit, Error> {
    return io_buffered_write(writer, bytes.from_string(text))
}

function io_buffered_flush(mutable writer: BufferedWriter) -> Result<unit, Error> {
    if bytes.length(writer.buffer) > 0 then {
        let flushed = io_write_all(writer.handle, writer.buffer)
        when flushed is {
            Result.ok(value: ignored) => { }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    let result = io_flush(writer.handle)
    when result is {
        Result.ok(value: ignored) => {
            if bytes.length(writer.buffer) > 0 then {
                bytes.clear(writer.buffer)
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function io_read_exact(handle: integer, count: integer) -> Result<Bytes, Error> {
    if count < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "io.read_exact: count must not be negative"))
    }
    let out = bytes.new()
    let mutable remaining = count
    while remaining > 0 {
        let chunk = io_read(handle, remaining)
        when chunk is {
            Result.ok(value: data) => {
                let got = bytes.length(data)
                if got == 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_data,
                        message: "io.read_exact: unexpected end of input"))
                }
                bytes.append_bytes(out, data)
                remaining -= got
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: out)
}

function io_read_byte(handle: integer) -> Result<Option<integer>, Error> {
    let chunk = io_read(handle, 1)
    when chunk is {
        Result.ok(value: data) => {
            return Result.ok(value: bytes.get(data, 0))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}

function io_write_byte(handle: integer, value: integer) -> Result<unit, Error> {
    if value < 0 or value > 255 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "io.write_byte: byte must be between 0 and 255"))
    }
    let data = bytes.new()
    bytes.append(data, value)
    return io_write_all(handle, data)
}

function io_write_line(handle: integer, text: string) -> Result<unit, Error> {
    return io_write_text(handle, text + "\n")
}

function io_read_lines(handle: integer) -> Result<[string], Error> {
    let mutable lines: [string] = []
    let mutable done = false
    while not done {
        let next = io_read_line(handle)
        when next is {
            Result.ok(value: maybe) => {
                when maybe is {
                    Option.some(value: line) => { lines.push(line) }
                    Option.none => { done = true }
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: lines)
}

function io_read_limited(handle: integer, limit: integer) -> Result<Bytes, Error> {
    if limit < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "io.read_limited: limit must not be negative"))
    }
    let out = bytes.new()
    let mutable remaining = limit
    while remaining > 0 {
        let request = io_min_integer(remaining, 65536)
        let chunk = io_read(handle, request)
        when chunk is {
            Result.ok(value: data) => {
                let got = bytes.length(data)
                if got == 0 then {
                    remaining = 0
                } else {
                    let take = io_min_integer(got, remaining)
                    if take == got then {
                        bytes.append_bytes(out, data)
                    } else {
                        bytes.append_bytes(out, bytes.slice(data, 0, take))
                    }
                    remaining -= take
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: out)
}

function io_copy_limited(reader: integer, writer: integer, limit: integer) -> Result<integer, Error> {
    if limit < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "io.copy_limited: limit must not be negative"))
    }
    let mutable total = 0
    let mutable remaining = limit
    while remaining > 0 {
        let request = io_min_integer(remaining, 65536)
        let chunk = io_read(reader, request)
        when chunk is {
            Result.ok(value: data) => {
                let got = bytes.length(data)
                if got == 0 then {
                    remaining = 0
                } else {
                    let written = io_write_all(writer, data)
                    when written is {
                        Result.ok(value: ignored) => {
                            total += got
                            remaining -= got
                        }
                        Result.error(problem: e) => {
                            return Result.error(problem: e)
                        }
                    }
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: total)
}

function io_buffered_read_all(mutable reader: BufferedReader) -> Result<Bytes, Error> {
    let out = bytes.new()
    let mutable done = false
    while not done {
        let chunk = io_buffered_read(reader, 65536)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    done = true
                } else {
                    bytes.append_bytes(out, data)
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: out)
}

function io_buffered_read_exact(mutable reader: BufferedReader, count: integer) -> Result<Bytes, Error> {
    if count < 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "io.buffered_read_exact: count must not be negative"))
    }
    let out = bytes.new()
    let mutable remaining = count
    while remaining > 0 {
        let chunk = io_buffered_read(reader, remaining)
        when chunk is {
            Result.ok(value: data) => {
                let got = bytes.length(data)
                if got == 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_data,
                        message: "io.buffered_read_exact: unexpected end of input"))
                }
                bytes.append_bytes(out, data)
                remaining -= got
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: out)
}

function io_buffered_write_line(mutable writer: BufferedWriter, text: string) -> Result<unit, Error> {
    return io_buffered_write_text(writer, text + "\n")
}

function io_from_fd(fd_value: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_from_fd(fd_value)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function io_fd(handle: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_fd(handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}
