import bufio
import bytes
import errors
import filesystem
import io
import testing

function main() {
    let created = filesystem.temporary_file()
    let mutable file_path = ""
    when created is {
        Result.ok(value: path) => { file_path = path }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.write_text(file_path, "line one\r\nline two\nthird") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable scanner = bufio.new_scanner(file.handle, ScanMode.lines)
            testing.is_true(bufio.scanner_scan(scanner))
            testing.equal(bufio.scanner_text(scanner), "line one")
            testing.is_true(bufio.scanner_scan(scanner))
            testing.equal(bufio.scanner_text(scanner), "line two")
            testing.is_true(bufio.scanner_scan(scanner))
            testing.equal(bufio.scanner_text(scanner), "third")
            testing.is_false(bufio.scanner_scan(scanner))
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Word scanning.
    when filesystem.write_text(file_path, "  alpha\tbeta\ngamma ") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable scanner = bufio.new_scanner(file.handle, ScanMode.words)
            let mutable words: [string] = []
            while bufio.scanner_scan(scanner) {
                words.push(bufio.scanner_text(scanner))
            }
            testing.equal(words.length(), 3)
            testing.equal(words[0], "alpha")
            testing.equal(words[1], "beta")
            testing.equal(words[2], "gamma")
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Byte and rune scanning plus peek/unread on a buffered reader.
    when filesystem.write_text(file_path, "hé") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = io.buffered_reader(file.handle, 16)
            when bufio.reader_peek(reader, 1) is {
                Result.ok(value: data) => { testing.equal(bytes.length(data), 1) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.equal(bufio.reader_buffered(reader), 3)
            when bufio.reader_unread_byte(reader) is {
                Result.ok(value: _) => { testing.fail("unread should fail at start") }
                Result.error(problem: _) => { }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable scanner = bufio.new_scanner(file.handle, ScanMode.runes)
            testing.is_true(bufio.scanner_scan(scanner))
            testing.equal(bufio.scanner_text(scanner), "h")
            testing.is_true(bufio.scanner_scan(scanner))
            testing.equal(bufio.scanner_text(scanner), "é")
            testing.is_false(bufio.scanner_scan(scanner))
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // ReadRune/UnreadRune over UTF-8 content.
    when filesystem.write_text(file_path, "hé") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = io.buffered_reader(file.handle, 16)
            when bufio.reader_read_rune(reader) is {
                Result.ok(value: first) => {
                    when first is {
                        Option.some(value: ch) => { testing.is_true(ch == 'h') }
                        Option.none => { testing.fail("expected rune") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let rerun = bufio.reader_unread_rune(reader)
            testing.is_true(errors.is_ok(rerun))
            when bufio.reader_read_rune(reader) is {
                Result.ok(value: first) => {
                    when first is {
                        Option.some(value: ch) => { testing.is_true(ch == 'h') }
                        Option.none => { testing.fail("expected rerun") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Invalid two-byte lead 0xC0 must consume only that byte, matching the
    // scanner/decoder threshold (0xC2 is the smallest valid 2-byte lead).
    let invalid = bytes.new()
    bytes.append(invalid, 192)
    bytes.append(invalid, 65)
    when filesystem.write_bytes(file_path, invalid) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(file_path, read: true) is {
        Result.ok(value: file) => {
            let mutable reader = io.buffered_reader(file.handle, 16)
            let first_rune = bufio.reader_read_rune(reader)
            testing.is_true(errors.is_error(first_rune))
            when bufio.reader_read_rune(reader) is {
                Result.ok(value: next) => {
                    when next is {
                        Option.some(value: ch) => { testing.is_true(ch == 'A') }
                        Option.none => { testing.fail("expected trailing ASCII rune") }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.remove_file(file_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable writer = io.buffered_writer(io.stderr(), 8)
    testing.equal(bufio.writer_available(writer), 8)
    testing.equal(bufio.writer_buffered(writer), 0)
    let buffer = bufio.writer_available_buffer(writer)
    testing.equal(bytes.length(buffer), 0)
    print("bufio ok")
}
