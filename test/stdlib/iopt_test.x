import bytes
import errors
import filesystem
import iopt
import testing

function main() {
    // In-memory pipe.
    let mutable pipe = iopt.pipe()
    when iopt.pipe_write(pipe, bytes.from_string("hello")) is {
        Result.ok(value: count) => { testing.equal(count, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when iopt.pipe_read(pipe, 2) is {
        Result.ok(value: data) => {
            testing.equal(errors.value_or(bytes.to_string(data), ""), "he")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when iopt.pipe_read(pipe, 10) is {
        Result.ok(value: data) => {
            testing.equal(errors.value_or(bytes.to_string(data), ""), "llo")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when iopt.pipe_read(pipe, 10) is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    iopt.pipe_close_write(pipe)
    iopt.pipe_close_read(pipe)

    // MultiWriter and TeeReader over temp files.
    let first = filesystem.temporary_file()
    let second = filesystem.temporary_file()
    let mutable path_a = ""
    let mutable path_b = ""
    when first is {
        Result.ok(value: path) => { path_a = path }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when second is {
        Result.ok(value: path) => { path_b = path }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(path_a, read: true, write: true) is {
        Result.ok(value: file_a) => {
            when filesystem.open(path_b, read: true, write: true) is {
                Result.ok(value: file_b) => {
                    let writer = iopt.multi_writer([file_a.handle, file_b.handle])
                    when iopt.multi_writer_write(writer, bytes.from_string("multi")) is {
                        Result.ok(value: count) => { testing.equal(count, 5) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let tee = iopt.tee_reader(file_a.handle, file_b.handle)
                    when filesystem.file_seek(file_a, 0, 0) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    when iopt.tee_reader_read(tee, 3) is {
                        Result.ok(value: data) => {
                            testing.equal(errors.value_or(bytes.to_string(data), ""), "mul")
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    filesystem.file_close(file_a)
                    filesystem.file_close(file_b)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.read_text(path_a) is {
        Result.ok(value: text) => { testing.equal(text, "multi") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.read_text(path_b) is {
        Result.ok(value: text) => { testing.equal(text, "multimul") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // SectionReader and OffsetWriter.
    when filesystem.write_text(path_a, "0123456789") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.open(path_a, read: true, write: true) is {
        Result.ok(value: file) => {
            let mutable section = iopt.new_section_reader(file.handle, 2, 5)
            testing.equal(iopt.section_reader_size(section), 5)
            when iopt.section_reader_read(section, 3) is {
                Result.ok(value: data) => {
                    testing.equal(errors.value_or(bytes.to_string(data), ""), "234")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when iopt.section_reader_seek(section, 0, 0) is {
                Result.ok(value: position) => { testing.equal(position, 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when iopt.section_reader_read_at(section, 1, 2) is {
                Result.ok(value: data) => {
                    testing.equal(errors.value_or(bytes.to_string(data), ""), "34")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let mutable writer = iopt.new_offset_writer(file.handle, 2)
            when iopt.offset_writer_write(writer, bytes.from_string("AB")) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when filesystem.read_text(path_a) is {
        Result.ok(value: text) => { testing.equal(text, "01AB456789") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // NopCloser and Discard.
    when filesystem.open(path_a, read: true) is {
        Result.ok(value: file) => {
            let closer = iopt.nop_closer(file.handle)
            when iopt.nop_closer_read(closer, 2) is {
                Result.ok(value: data) => {
                    testing.equal(errors.value_or(bytes.to_string(data), ""), "01")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when iopt.nop_closer_close(closer) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when iopt.read_at_least(file.handle, 3) is {
                Result.ok(value: data) => {
                    testing.equal(errors.value_or(bytes.to_string(data), ""), "AB4")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when iopt.discard() is {
        Result.ok(value: handle) => { testing.is_true(handle >= 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    filesystem.remove_file(path_a)
    filesystem.remove_file(path_b)
    // LimitedReader decrements its remaining budget.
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
    when filesystem.open(path, read: true) is {
        Result.ok(value: file) => {
            let mutable limited = iopt.limited_reader(file.handle, 3)
            let first = iopt.limited_reader_read(limited, 2)
            when first is {
                Result.ok(value: chunk) => { testing.equal(bytes.length(chunk), 2) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let second = iopt.limited_reader_read(limited, 5)
            when second is {
                Result.ok(value: chunk) => { testing.equal(bytes.length(chunk), 1) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            let third = iopt.limited_reader_read(limited, 5)
            when third is {
                Result.ok(value: chunk) => { testing.equal(bytes.length(chunk), 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            filesystem.file_close(file)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    filesystem.remove_file(path)
    print("iopt ok")
}
