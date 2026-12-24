// X standard library: testing/iotest counterparts (module iotest)
//
// Handle-based reader/writer wrappers with the same observable policies as
// Go's testing/iotest helpers: one-byte reads, half-size reads, data delayed
// until the error, always-failing readers, timeout after the first read,
// read/write logging, and truncating writes.

module iotest

import bytes
import errorx
import errors
import io
import logging

choice IotestReadMode {
    one_byte,
    half,
    data_err,
    failing,
    timeout_after_first,
    read_logger,
}

choice IotestWriteMode {
    plain,
    write_logger,
    truncating,
}

record IotestReader {
    handle: integer,
    mode: IotestReadMode,
    failure: Option<Error>,
    pending: Bytes,
    delivered: boolean,
    reads: integer,
    prefix: string,
}

record IotestWriter {
    handle: integer,
    mode: IotestWriteMode,
    prefix: string,
    remaining: integer,
}

function iotest_reader_with(handle: integer, mode: IotestReadMode) -> IotestReader {
    return IotestReader(
        handle: handle,
        mode: mode,
        failure: Option.none,
        pending: bytes.new(),
        delivered: false,
        reads: 0,
        prefix: "")
}

function iotest_one_byte_reader(handle: integer) -> IotestReader {
    return iotest_reader_with(handle, IotestReadMode.one_byte)
}

function iotest_half_reader(handle: integer) -> IotestReader {
    return iotest_reader_with(handle, IotestReadMode.half)
}

function iotest_data_err_reader(handle: integer) -> IotestReader {
    return iotest_reader_with(handle, IotestReadMode.data_err)
}

function iotest_err_reader(problem: Error) -> IotestReader {
    let mutable reader = iotest_reader_with(-1, IotestReadMode.failing)
    reader.failure = Option.some(value: problem)
    return reader
}

function iotest_timeout_reader(handle: integer) -> IotestReader {
    return iotest_reader_with(handle, IotestReadMode.timeout_after_first)
}

function iotest_new_read_logger(prefix: string, handle: integer) -> IotestReader {
    let mutable reader = iotest_reader_with(handle, IotestReadMode.read_logger)
    reader.prefix = prefix
    return reader
}

function iotest_new_writer(handle: integer) -> IotestWriter {
    return IotestWriter(handle: handle, mode: IotestWriteMode.plain, prefix: "", remaining: 0)
}

function iotest_new_write_logger(prefix: string, handle: integer) -> IotestWriter {
    return IotestWriter(handle: handle, mode: IotestWriteMode.write_logger, prefix: prefix, remaining: 0)
}

function iotest_truncate_writer(handle: integer, limit: integer) -> IotestWriter {
    return IotestWriter(handle: handle, mode: IotestWriteMode.truncating, prefix: "", remaining: limit)
}

function iotest_io_error(problem: Error) -> Error {
    return problem
}

function iotest_reader_read(mutable reader: IotestReader, max_bytes: integer) -> (Bytes, Option<Error>) {
    let mutable mode = reader.mode
    when mode is {
        IotestReadMode.failing => {
            when reader.failure is {
                Option.some(value: problem) => { return (bytes.new(), Option.some(value: problem)) }
                Option.none => {
                    return (bytes.new(), Option.some(value: errors.new(
                        kind: ErrorKind.io_failure,
                        message: "iotest: failing reader")))
                }
            }
        }
        IotestReadMode.data_err => {
            if reader.delivered then {
                return (bytes.new(), Option.some(value: errorx.io_eof()))
            }
            let all = io.read_all(reader.handle)
            when all is {
                Result.ok(value: data) => {
                    reader.delivered = true
                    return (data, Option.some(value: errorx.io_eof()))
                }
                Result.error(problem: e) => {
                    reader.delivered = true
                    return (bytes.new(), Option.some(value: e))
                }
            }
        }
        IotestReadMode.timeout_after_first => {
            if reader.reads >= 1 then {
                reader.reads += 1
                return (bytes.new(), Option.some(value: errorx.io_timeout()))
            }
            reader.reads += 1
        }
        IotestReadMode.one_byte => { }
        IotestReadMode.half => { }
        IotestReadMode.read_logger => { }
    }
    let mutable request = max_bytes
    if max_bytes <= 0 then {
        request = 1
    }
    when mode is {
        IotestReadMode.one_byte => { request = 1 }
        IotestReadMode.half => {
            request = max_bytes / 2
            if request < 1 then { request = 1 }
        }
        IotestReadMode.failing => { }
        IotestReadMode.data_err => { }
        IotestReadMode.timeout_after_first => { }
        IotestReadMode.read_logger => { }
    }
    let chunk = io.read(reader.handle, request)
    let mutable data = bytes.new()
    let mutable failure = Option.none
    when chunk is {
        Result.ok(value: received) => {
            data = received
            if bytes.length(data) == 0 then {
                failure = Option.some(value: errorx.io_eof())
            }
        }
        Result.error(problem: e) => {
            failure = Option.some(value: e)
        }
    }
    when mode is {
        IotestReadMode.read_logger => {
            let logger = logging.stderr_logger()
            let mutable message = reader.prefix + ": read " + string(bytes.length(data)) + " bytes"
            when logging.info(logger, message) is {
                Result.ok(value: _) => { }
                Result.error(problem: ignored) => { }
            }
        }
        IotestReadMode.one_byte => { }
        IotestReadMode.half => { }
        IotestReadMode.data_err => { }
        IotestReadMode.failing => { }
        IotestReadMode.timeout_after_first => { }
    }
    return (data, failure)
}

function iotest_writer_write(mutable writer: IotestWriter, data: Bytes) -> (integer, Option<Error>) {
    let total = bytes.length(data)
    let mutable mode = writer.mode
    when mode is {
        IotestWriteMode.truncating => {
            if writer.remaining <= 0 then {
                return (total, Option.none)
            }
            let mutable payload = data
            if total > writer.remaining then {
                payload = bytes.slice(data, 0, writer.remaining)
            }
            let written = io.write(writer.handle, payload)
            when written is {
                Result.ok(value: count) => {
                    writer.remaining -= count
                    if writer.remaining < 0 then {
                        writer.remaining = 0
                    }
                    return (total, Option.none)
                }
                Result.error(problem: e) => { return (0, Option.some(value: e)) }
            }
        }
        IotestWriteMode.write_logger => {
            let logger = logging.stderr_logger()
            let message = writer.prefix + ": write " + string(total) + " bytes"
            when logging.info(logger, message) is {
                Result.ok(value: _) => { }
                Result.error(problem: ignored) => { }
            }
        }
        IotestWriteMode.plain => { }
    }
    let written = io.write(writer.handle, data)
    when written is {
        Result.ok(value: count) => { return (count, Option.none) }
        Result.error(problem: e) => { return (0, Option.some(value: e)) }
    }
}

function iotest_test_reader(handle: integer, content: Bytes) -> Result<unit, Error> {
    let read = io.read_all(handle)
    when read is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            if not bytes.equal(data, content) then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.invalid_data,
                    message: "iotest.TestReader: reader returned unexpected data"))
            }
            return Result.ok(value: ())
        }
    }
}
