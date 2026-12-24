// X standard library compatibility layer: Go testing/iotest (module goiotest)
//
// X has no io.Reader/io.Writer interfaces, so readers and writers are records
// carrying callbacks:
//   GoIotestReader { read_fn(integer max) -> GoIotestReadResult }
//   GoIotestReadResult { data: Bytes, eof: boolean, error: Option<Error> }
//   GoIotestWriter { write_fn(Bytes) -> Result<integer, Error> }
// Helper constructors build readers over a Bytes buffer and writers that
// append into a Bytes buffer.  All iotest adapters implement Go's real
// behavior:
//   * OneByteReader: non-empty Read requests only one byte.
//   * HalfReader: requests (len+1)/2 bytes.
//   * DataErrReader: buffers inner reads up to 1024 bytes and returns EOF
//     together with the final data instead of on the following read.
//   * TimeoutReader: returns ErrTimeout on the second Read call.
//   * ErrReader(err): returns err on every Read.
//   * TruncateWriter(w, n): silently stops forwarding after n bytes while
//     reporting len(p) written.
//   * NewReadLogger / NewWriteLogger: log prefix and hex data to stderr.
//   * TestReader: performs small-size reads until EOF, compares content and
//     checks the post-EOF Read returns (0, EOF) with no error.

module goiotest

import bytes
import errors
import hex
import io

record GoIotestReadResult {
    data: Bytes,
    eof: boolean,
    error: Option<Error>,
}

record GoIotestReader {
    read_fn: function(integer) -> GoIotestReadResult,
}

record GoIotestWriter {
    write_fn: function(Bytes) -> Result<integer, Error>,
}

function goiotest_result(data: Bytes, eof: boolean) -> GoIotestReadResult {
    return GoIotestReadResult(data: data, eof: eof, error: Option.none)
}

function goiotest_error_result(problem: Error) -> GoIotestReadResult {
    return GoIotestReadResult(data: bytes.new(0), eof: false, error: Option.some(value: problem))
}

function goiotest_err_timeout() -> Error {
    return errors.new(kind: ErrorKind.interrupted, message: "timeout")
}

function goiotest_from_bytes(data: Bytes) -> GoIotestReader {
    let source = bytes.copy(data)
    let mutable offset = 0
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        if max_bytes <= 0 then {
            return goiotest_result(bytes.new(0), false)
        }
        let total = bytes.length(source)
        if offset >= total then {
            return goiotest_result(bytes.new(0), true)
        }
        let mutable end = offset + max_bytes
        if end > total then {
            end = total
        }
        let chunk = bytes.slice(source, offset, end)
        offset = end
        return goiotest_result(chunk, false)
    }
    return GoIotestReader(read_fn: read_fn)
}

function goiotest_reader_from_fn(f: function(integer) -> GoIotestReadResult) -> GoIotestReader {
    return GoIotestReader(read_fn: f)
}

function goiotest_writer_to_bytes(buffer: Bytes) -> GoIotestWriter {
    let write_fn = function (data: Bytes) -> Result<integer, Error> {
        bytes.append_bytes(buffer, data)
        return Result.ok(value: bytes.length(data))
    }
    return GoIotestWriter(write_fn: write_fn)
}

function goiotest_writer_from_fn(f: function(Bytes) -> Result<integer, Error>) -> GoIotestWriter {
    return GoIotestWriter(write_fn: f)
}

function goiotest_read(reader: GoIotestReader, max_bytes: integer) -> GoIotestReadResult {
    let f = reader.read_fn
    return f(max_bytes)
}

function goiotest_write(writer: GoIotestWriter, data: Bytes) -> Result<integer, Error> {
    let f = writer.write_fn
    return f(data)
}

// ---- readers ----

function goiotest_one_byte_reader(reader: GoIotestReader) -> GoIotestReader {
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        if max_bytes <= 0 then {
            return goiotest_result(bytes.new(0), false)
        }
        return goiotest_read(reader, 1)
    }
    return GoIotestReader(read_fn: read_fn)
}

function goiotest_half_reader(reader: GoIotestReader) -> GoIotestReader {
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        if max_bytes <= 0 then {
            return goiotest_result(bytes.new(0), false)
        }
        let half = (max_bytes + 1) / 2
        return goiotest_read(reader, half)
    }
    return GoIotestReader(read_fn: read_fn)
}

function goiotest_data_err_reader(reader: GoIotestReader) -> GoIotestReader {
    let mutable unread = bytes.new(0)
    let mutable pending_eof = false
    let mutable pending_error: Option<Error> = Option.none
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        if max_bytes <= 0 then {
            return goiotest_result(bytes.new(0), false)
        }
        let mutable out = bytes.new(0)
        let mutable done = false
        while not done {
            if bytes.length(unread) == 0 then {
                let inner = goiotest_read(reader, 1024)
                unread = inner.data
                pending_eof = inner.eof
                pending_error = inner.error
                if bytes.length(out) > 0 then {
                    let final_eof = pending_eof
                    if final_eof then {
                        pending_eof = false
                    }
                    let mutable failure: Option<Error> = Option.none
                    when pending_error is {
                        Option.some(value: e) => {
                            failure = Option.some(value: e)
                            pending_error = Option.none
                        }
                        Option.none => {}
                    }
                    return GoIotestReadResult(data: out, eof: final_eof, error: failure)
                }
                if bytes.length(unread) == 0 then {
                    if pending_eof then {
                        pending_eof = false
                        return goiotest_result(bytes.new(0), true)
                    }
                    let mutable failure: Option<Error> = Option.none
                    let mutable has_failure = false
                    when pending_error is {
                        Option.some(value: e) => {
                            failure = Option.some(value: e)
                            has_failure = true
                            pending_error = Option.none
                        }
                        Option.none => {}
                    }
                    if has_failure then {
                        return GoIotestReadResult(data: bytes.new(0), eof: false, error: failure)
                    }
                    return goiotest_result(bytes.new(0), false)
                }
            }
            let room = max_bytes - bytes.length(out)
            let mutable take = room
            if take > bytes.length(unread) then {
                take = bytes.length(unread)
            }
            if take > 0 then {
                let chunk = bytes.slice(unread, 0, take)
                bytes.append_bytes(out, chunk)
                unread = bytes.slice(unread, take, bytes.length(unread))
            }
            if bytes.length(out) >= max_bytes or (take == 0 and bytes.length(unread) > 0) then {
                return goiotest_result(out, false)
            }
            // Otherwise unread is exhausted; loop for EOF lookahead.
        }
        return goiotest_result(out, false)
    }
    return GoIotestReader(read_fn: read_fn)
}

function goiotest_err_reader(problem: Error) -> GoIotestReader {
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        return goiotest_error_result(problem)
    }
    return GoIotestReader(read_fn: read_fn)
}

function goiotest_timeout_reader(reader: GoIotestReader) -> GoIotestReader {
    let mutable count = 0
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        count += 1
        if count == 2 then {
            return goiotest_error_result(goiotest_err_timeout())
        }
        return goiotest_read(reader, max_bytes)
    }
    return GoIotestReader(read_fn: read_fn)
}

// ---- writers ----

function goiotest_truncate_writer(writer: GoIotestWriter, limit: integer) -> GoIotestWriter {
    let mutable remaining = limit
    let write_fn = function (data: Bytes) -> Result<integer, Error> {
        let total = bytes.length(data)
        if remaining <= 0 then {
            return Result.ok(value: total)
        }
        let mutable take = total
        if take > remaining then {
            take = remaining
        }
        let prefix = bytes.slice(data, 0, take)
        let written = goiotest_write(writer, prefix)
        when written is {
            Result.ok(value: count) => {
                remaining -= count
                return Result.ok(value: total)
            }
            Result.error(problem: e) => {
                remaining -= 0
                return Result.error(problem: e)
            }
        }
        return Result.ok(value: total)
    }
    return GoIotestWriter(write_fn: write_fn)
}

function goiotest_log_line(prefix: string, data: Bytes, problem: Option<Error>) {
    let encoded = hex.encode(data)
    let mutable line = prefix + " " + encoded
    when problem is {
        Option.some(value: e) => {
            line = line + ": " + e.message
        }
        Option.none => {}
    }
    line = line + "\n"
    let result = io.write_all(io.stderr(), bytes.from_string(line))
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {}
    }
}

function goiotest_new_read_logger(prefix: string, reader: GoIotestReader) -> GoIotestReader {
    let read_fn = function (max_bytes: integer) -> GoIotestReadResult {
        let result = goiotest_read(reader, max_bytes)
        let mutable outcome: Option<Error> = Option.none
        when result.error is {
            Option.some(value: e) => { outcome = Option.some(value: e) }
            Option.none => {}
        }
        goiotest_log_line(prefix, result.data, outcome)
        return result
    }
    return GoIotestReader(read_fn: read_fn)
}

function goiotest_new_write_logger(prefix: string, writer: GoIotestWriter) -> GoIotestWriter {
    let write_fn = function (data: Bytes) -> Result<integer, Error> {
        let result = goiotest_write(writer, data)
        when result is {
            Result.ok(value: count) => {
                let mutable end = count
                if end > bytes.length(data) then { end = bytes.length(data) }
                let logged_bytes = bytes.slice(data, 0, end)
                goiotest_log_line(prefix, logged_bytes, Option.none)
                return Result.ok(value: count)
            }
            Result.error(problem: e) => {
                goiotest_log_line(prefix, bytes.new(0), Option.some(value: e))
                return Result.error(problem: e)
            }
        }
        return result
    }
    return GoIotestWriter(write_fn: write_fn)
}

// ---- TestReader ----

function goiotest_test_reader(reader: GoIotestReader, content: Bytes) -> Result<unit, Error> {
    if bytes.length(content) > 0 then {
        let empty_read = goiotest_read(reader, 0)
        if bytes.length(empty_read.data) != 0 or empty_read.eof then {
            return Result.error(problem: errors.new(
                kind: ErrorKind.io_failure,
                message: "goiotest.TestReader: Read(0) returned data or EOF, want 0, nil"))
        }
    }
    let mutable accumulated = bytes.new(0)
    let mutable n = 0
    let mutable stopped = false
    while not stopped {
        n = n % 3 + 1
        let result = goiotest_read(reader, n)
        let mutable failure: Option<Error> = Option.none
        when result.error is {
            Option.some(value: e) => { failure = Option.some(value: e) }
            Option.none => {}
        }
        when failure is {
            Option.some(value: e) => {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.io_failure,
                    message: "goiotest.TestReader: read error: {e.message}"))
            }
            Option.none => {}
        }
        if bytes.length(result.data) > 0 then {
            bytes.append_bytes(accumulated, result.data)
        }
        if result.eof then {
            stopped = true
        }
    }
    if not bytes.equal(accumulated, content) then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_data,
            message: "goiotest.TestReader: content mismatch"))
    }
    let at_eof = goiotest_read(reader, 10)
    let mutable eof_error = false
    when at_eof.error is {
        Option.some(value: e) => { eof_error = true }
        Option.none => {}
    }
    if eof_error or bytes.length(at_eof.data) != 0 or not at_eof.eof then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.io_failure,
            message: "goiotest.TestReader: Read(10) at EOF did not return EOF"))
    }
    return Result.ok(value: ())
}
