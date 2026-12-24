// X standard library: buffered token scanning and combined read/writer
// helpers (module bufio)
//
// The buffered byte reader and writer live in the io module; this module adds
// a Scanner with line, word, rune and byte splitting modes plus convenience
// wrappers that operate on io.BufferedReader values.

module bufio

import bytes
import errors
import io
import utf8

constant BUFIO_MAX_SCAN_TOKEN_SIZE = 65536

choice ScanMode {
    lines,
    words,
    runes,
    bytes_mode,
}

record Scanner {
    reader: BufferedReader,
    mode: ScanMode,
    capacity: integer,
    pending: Bytes,
    token: Bytes,
    eof: boolean,
    failure: Option<Error>,
}

record ReadWriter {
    reader: BufferedReader,
    writer: BufferedWriter,
}

function bufio_is_space(byte: integer) -> boolean {
    return byte == 32 or byte == 9 or byte == 10 or byte == 11 or byte == 12 or byte == 13
}

function bufio_new_scanner(handle: integer, mode: ScanMode = ScanMode.lines, capacity: integer = 4096) -> Scanner {
    if capacity <= 0 then {
        _runtime_fail("bufio.new_scanner: capacity must be positive")
    }
    return Scanner(
        reader: io.buffered_reader(handle, capacity),
        mode: mode,
        capacity: capacity,
        pending: bytes.new(),
        token: bytes.new(),
        eof: false,
        failure: Option.none)
}

function bufio_scanner_buffer(mutable scanner: Scanner, capacity: integer) -> Result<unit, Error> {
    if capacity <= 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bufio.scanner_buffer: capacity must be positive"))
    }
    scanner.capacity = capacity
    scanner.reader.capacity = capacity
    return Result.ok(value: ())
}

function bufio_scanner_err(scanner: Scanner) -> Option<Error> {
    return scanner.failure
}

function bufio_scanner_text(scanner: Scanner) -> string {
    return errors.value_or(bytes.to_string(scanner.token), "")
}

function bufio_scanner_bytes(scanner: Scanner) -> Bytes {
    return scanner.token
}

function bufio_fill(mutable scanner: Scanner) -> boolean {
    when scanner.failure is {
        Option.some(value: ignored) => { return false }
        Option.none => { }
    }
    if scanner.eof then {
        return false
    }
    let chunk = io.read(scanner.reader.handle, scanner.capacity)
    when chunk is {
        Result.ok(value: data) => {
            if bytes.length(data) == 0 then {
                scanner.eof = true
                return false
            }
            bytes.append_bytes(scanner.pending, data)
            return true
        }
        Result.error(problem: e) => {
            scanner.failure = Option.some(value: e)
            return false
        }
    }
}

function bufio_scanner_scan_lines(mutable scanner: Scanner) -> boolean {
    let mutable running = true
    while running {
        when bytes.index_byte(scanner.pending, 10) is {
            Option.some(value: newline) => {
                let mutable end = newline
                if end > 0 then {
                    when bytes.get(scanner.pending, end - 1) is {
                        Option.some(value: previous) => {
                            if previous == 13 then { end -= 1 }
                        }
                        Option.none => { }
                    }
                }
                scanner.token = bytes.slice(scanner.pending, 0, end)
                scanner.pending = bytes.slice(scanner.pending, newline + 1, bytes.length(scanner.pending))
                return true
            }
            Option.none => {
                if scanner.eof then {
                    running = false
                } else {
                    bufio_fill(scanner)
                }
            }
        }
    }
    if bytes.length(scanner.pending) > 0 then {
        scanner.token = scanner.pending
        scanner.pending = bytes.new()
        return true
    }
    return false
}

function bufio_scanner_scan_words(mutable scanner: Scanner) -> boolean {
    let mutable running = true
    while running {
        let mutable start = 0
        while start < bytes.length(scanner.pending) and bufio_is_space(errors.option_or(bytes.get(scanner.pending, start), 0)) {
            start += 1
        }
        if start > 0 then {
            scanner.pending = bytes.slice(scanner.pending, start, bytes.length(scanner.pending))
        }
        let mutable end = -1
        let mutable index = 0
        while index < bytes.length(scanner.pending) and end < 0 {
            if bufio_is_space(errors.option_or(bytes.get(scanner.pending, index), 0)) then {
                end = index
            }
            index += 1
        }
        if end >= 0 then {
            scanner.token = bytes.slice(scanner.pending, 0, end)
            scanner.pending = bytes.slice(scanner.pending, end, bytes.length(scanner.pending))
            return true
        }
        if scanner.eof then {
            running = false
        } else {
            bufio_fill(scanner)
        }
    }
    if bytes.length(scanner.pending) > 0 then {
        scanner.token = scanner.pending
        scanner.pending = bytes.new()
        return true
    }
    return false
}

function bufio_scanner_scan_bytes(mutable scanner: Scanner) -> boolean {
    if bytes.length(scanner.pending) == 0 and not scanner.eof then {
        bufio_fill(scanner)
    }
    if bytes.length(scanner.pending) == 0 then {
        return false
    }
    scanner.token = bytes.slice(scanner.pending, 0, 1)
    scanner.pending = bytes.slice(scanner.pending, 1, bytes.length(scanner.pending))
    return true
}

function bufio_scanner_scan_runes(mutable scanner: Scanner) -> boolean {
    if bytes.length(scanner.pending) == 0 and not scanner.eof then {
        bufio_fill(scanner)
    }
    while bytes.length(scanner.pending) < 4 and not scanner.eof {
        let before = bytes.length(scanner.pending)
        if bytes.length(scanner.pending) > 0 then {
            let first = errors.option_or(bytes.get(scanner.pending, 0), 0)
            let mutable needed = 1
            if first >= 240 then {
                needed = 4
            } else if first >= 224 then {
                needed = 3
            } else if first >= 194 then {
                needed = 2
            }
            if bytes.length(scanner.pending) >= needed then {
                break
            }
        }
        bufio_fill(scanner)
        if bytes.length(scanner.pending) == before then {
            break
        }
    }
    if bytes.length(scanner.pending) == 0 then {
        return false
    }
    let decoded = utf8.decode_scalar(scanner.pending, 0)
    let mutable width = 1
    when decoded is {
        Result.ok(value: scalar) => {
            width = scalar.next_offset
        }
        Result.error(problem: ignored) => { }
    }
    scanner.token = bytes.slice(scanner.pending, 0, width)
    scanner.pending = bytes.slice(scanner.pending, width, bytes.length(scanner.pending))
    return true
}

function bufio_scanner_scan(mutable scanner: Scanner) -> boolean {
    let mutable result = false
    when scanner.mode is {
        ScanMode.lines => { result = bufio_scanner_scan_lines(scanner) }
        ScanMode.words => { result = bufio_scanner_scan_words(scanner) }
        ScanMode.runes => { result = bufio_scanner_scan_runes(scanner) }
        ScanMode.bytes_mode => { result = bufio_scanner_scan_bytes(scanner) }
    }
    if not result then {
        scanner.token = bytes.new()
    }
    return result
}

function bufio_new_read_writer(handle: integer, capacity: integer = 4096) -> ReadWriter {
    return ReadWriter(
        reader: io.buffered_reader(handle, capacity),
        writer: io.buffered_writer(handle, capacity))
}

function bufio_reader_peek(mutable reader: BufferedReader, count: integer) -> Result<Bytes, Error> {
    if count < 0 or count > reader.capacity then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "bufio.reader_peek: invalid count"))
    }
    if reader.position > 0 then {
        reader.buffer = bytes.slice(reader.buffer, reader.position, bytes.length(reader.buffer))
        reader.position = 0
    }
    while bytes.length(reader.buffer) < count {
        let chunk = io.read(reader.handle, reader.capacity)
        when chunk is {
            Result.ok(value: data) => {
                if bytes.length(data) == 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_data,
                        message: "bufio.reader_peek: end of input"))
                }
                bytes.append_bytes(reader.buffer, data)
            }
            Result.error(problem: e) => {
                return Result.error(problem: e)
            }
        }
    }
    return Result.ok(value: bytes.slice(reader.buffer, 0, count))
}

function bufio_reader_buffered(reader: BufferedReader) -> integer {
    let available = bytes.length(reader.buffer) - reader.position
    if available < 0 then {
        return 0
    }
    return available
}

function bufio_reader_unread_byte(mutable reader: BufferedReader) -> Result<unit, Error> {
    if reader.position <= 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "bufio.reader_unread_byte: no previous byte"))
    }
    reader.position -= 1
    return Result.ok(value: ())
}

function bufio_reader_reset(reader: BufferedReader, handle: integer) -> BufferedReader {
    let mutable capacity = reader.capacity
    if capacity <= 0 then {
        capacity = 4096
    }
    return io.buffered_reader(handle, capacity)
}

function bufio_reader_read_rune(mutable reader: BufferedReader) -> Result<Option<character>, Error> {
    let first = io.buffered_read(reader, 1)
    when first is {
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
        Result.ok(value: data) => {
            if bytes.length(data) == 0 then {
                return Result.ok(value: Option.none)
            }
            let b0 = _runtime_bytes_get(data, 0)
            let mutable need = 1
            if b0 >= 240 then {
                need = 4
            } else if b0 >= 224 then {
                need = 3
            } else if b0 >= 194 then {
                need = 2
            }
            let mutable sequence = data
            if need > 1 then {
                let rest = io.buffered_read_exact(reader, need - 1)
                when rest is {
                    Result.error(problem: e) => {
                        return Result.error(problem: e)
                    }
                    Result.ok(value: more) => {
                        bytes.append_bytes(sequence, more)
                    }
                }
            }
            let decoded = utf8.decode_scalar(sequence, 0)
            when decoded is {
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
                Result.ok(value: scalar) => {
                    return Result.ok(value: Option.some(value: scalar.character))
                }
            }
        }
    }
}

function bufio_reader_unread_rune(mutable reader: BufferedReader) -> Result<unit, Error> {
    if reader.position <= 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "bufio.reader_unread_rune: no previous rune"))
    }
    let mutable pos = reader.position - 1
    let mutable steps = 0
    while pos > 0 and steps < 3 and utf8.is_continuation(_runtime_bytes_get(reader.buffer, pos)) {
        pos -= 1
        steps += 1
    }
    reader.position = pos
    return Result.ok(value: ())
}

function bufio_writer_buffered(writer: BufferedWriter) -> integer {
    return bytes.length(writer.buffer)
}

function bufio_writer_available(writer: BufferedWriter) -> integer {
    let available = writer.capacity - bytes.length(writer.buffer)
    if available < 0 then {
        return 0
    }
    return available
}

function bufio_read_writer_available(rw: ReadWriter) -> integer {
    return bufio_writer_available(rw.writer)
}

function bufio_read_writer_peek(mutable rw: ReadWriter, count: integer) -> Result<Bytes, Error> {
    let mutable reader = rw.reader
    let result = bufio_reader_peek(reader, count)
    rw.reader = reader
    return result
}

function bufio_read_writer_unread_byte(mutable rw: ReadWriter) -> Result<unit, Error> {
    let mutable reader = rw.reader
    let result = bufio_reader_unread_byte(reader)
    rw.reader = reader
    return result
}

function bufio_read_writer_read_rune(mutable rw: ReadWriter) -> Result<Option<character>, Error> {
    let mutable reader = rw.reader
    let result = bufio_reader_read_rune(reader)
    rw.reader = reader
    return result
}

function bufio_read_writer_unread_rune(mutable rw: ReadWriter) -> Result<unit, Error> {
    let mutable reader = rw.reader
    let result = bufio_reader_unread_rune(reader)
    rw.reader = reader
    return result
}

function bufio_writer_available_buffer(writer: BufferedWriter) -> Bytes {
    let available = writer.capacity - bytes.length(writer.buffer)
    if available < 0 then {
        return bytes.new()
    }
    return bytes.new(available)
}

function bufio_read_writer_available_buffer(rw: ReadWriter) -> Bytes {
    return bufio_writer_available_buffer(rw.writer)
}
