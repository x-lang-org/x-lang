import bytes
import errorx
import errors
import filesystem
import io
import iotest
import testing

function main() {
    let created = filesystem.temporary_file()
    let mutable path = ""
    when created is {
        Result.ok(value: p) => { path = p }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.write_text(path, "abcdef") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // OneByteReader
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = iotest.one_byte_reader(file.handle)
            let (chunk, problem) = iotest.reader_read(reader, 10)
            testing.equal(bytes.length(chunk), 1)
            testing.is_none(problem)
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // HalfReader
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = iotest.half_reader(file.handle)
            let (chunk, problem) = iotest.reader_read(reader, 4)
            testing.equal(bytes.length(chunk), 2)
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // DataErrReader returns all data with EOF on the same call.
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = iotest.data_err_reader(file.handle)
            let (chunk, problem) = iotest.reader_read(reader, 2)
            testing.equal(bytes.length(chunk), 6)
            when problem is {
                Option.some(value: problem) => {
                    testing.equal(problem.code, 1001)
                }
                Option.none => { testing.fail("expected EOF with data") }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // ErrReader
    let failure = errors.new(kind: ErrorKind.io_failure, message: "boom")
    let mutable failing = iotest.err_reader(failure)
    let (failed_bytes, failed_err) = iotest.reader_read(failing, 4)
    testing.equal(bytes.length(failed_bytes), 0)
    when failed_err is {
        Option.some(value: problem) => { testing.equal(problem.message, "boom") }
        Option.none => { testing.fail("expected failure") }
    }
    // TimeoutReader fails with ErrTimeout on the second read.
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = iotest.timeout_reader(file.handle)
            let (first_data, first_err) = iotest.reader_read(reader, 3)
            testing.equal(bytes.length(first_data), 3)
            let (second_data, second_err) = iotest.reader_read(reader, 3)
            when second_err is {
                Option.some(value: problem) => { testing.equal(problem.code, 1007) }
                Option.none => { testing.fail("expected timeout") }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // TruncateWriter writes at most limit bytes, returns the original length
    // on success (Go iotest.TruncateWriter behavior), and keeps the remaining
    // budget when the underlying write fails.
    when filesystem.open(path, read: false, write: true, truncate: true) is {
        Result.ok(value: file) => {
            let mutable writer = iotest.truncate_writer(file.handle, 3)
            let (written, write_err) = iotest.writer_write(writer, bytes.from_string("abcdef"))
            testing.equal(written, 6)
            testing.is_none(write_err)
            testing.equal(writer.remaining, 0)
            let (again, again_err) = iotest.writer_write(writer, bytes.from_string("zz"))
            testing.equal(again, 2)
            testing.is_none(again_err)
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable failed_writer = iotest.truncate_writer(-1, 5)
    let (failed_write_count, failed_write_err) = iotest.writer_write(failed_writer, bytes.from_string("abc"))
    testing.equal(failed_write_count, 0)
    testing.is_some(failed_write_err)
    testing.equal(failed_writer.remaining, 5)
    when filesystem.read_text(path) is {
        Result.ok(value: text) => { testing.equal(text, "abc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // TestReader
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            errors.is_ok(iotest.test_reader(file.handle, bytes.from_string("abc")))
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            errors.is_error(iotest.test_reader(file.handle, bytes.from_string("wrong")))
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Read logger wrapper still returns the underlying data.
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = iotest.new_read_logger("iotest", file.handle)
            let (chunk, problem) = iotest.reader_read(reader, 2)
            testing.equal(bytes.length(chunk), 2)
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(errorx.io_timeout().message, "timeout")
    filesystem.remove_file(path)
    print("iotest ok")
}
