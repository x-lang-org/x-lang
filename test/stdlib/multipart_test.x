import bytes
import errors
import multipart
import testing

function main() {
    let mutable writer = multipart.new_writer()
    testing.is_true(errors.is_ok(multipart.writer_set_boundary(writer, "TESTBOUNDARY")))
    testing.equal(multipart.writer_boundary(writer), "TESTBOUNDARY")
    testing.is_true(multipart.writer_form_data_content_type(writer).length() > 0)
    let field = multipart.writer_create_form_field(writer, "name")
    testing.is_true(errors.is_ok(field))
    when field is {
        Result.ok(value: part) => { multipart.writer_append_body(writer, bytes.from_string("alice")) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let file = multipart.writer_write_part(writer, [("Content-Disposition", "form-data; name=\"upload\"; filename=\"a.txt\"")], bytes.from_string("HELLO"))
    testing.is_true(errors.is_ok(file))
    let closed = multipart.writer_close(writer)
    testing.is_true(errors.is_ok(closed))
    let mutable reader = multipart.new_reader("TESTBOUNDARY", multipart.writer_bytes(writer))
    let form = multipart.reader_read_form(reader)
    when form is {
        Result.ok(value: f) => {
            let values = multipart.form_value(f, "name")
            testing.equal(values.length(), 1)
            testing.equal(values[0], "alice")
            let files = multipart.form_file(f, "upload")
            testing.equal(files.length(), 1)
            testing.equal(files[0].filename, "a.txt")
            testing.equal(files[0].size, 5)
            let opened = multipart.file_header_open(files[0])
            when opened is {
                Result.ok(value: file_handle) => {
                    let content = multipart.file_read(file_handle, 100)
                    when content is {
                        Result.ok(value: data) => {
                            when bytes.to_string(data) is {
                                Result.ok(value: text) => { testing.equal(text, "HELLO") }
                                Result.error(problem: e) => { testing.fail(e.message) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let no_data = multipart.new_reader("OTHER", bytes.from_string("garbage"))
    let mutable reader2 = no_data
    let none_part = multipart.reader_next_part(reader2)
    when none_part is {
        Result.ok(value: maybe) => {
            when maybe is {
                Option.none => { }
                Option.some(value: p) => { testing.fail("expected no part") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("multipart ok")
}
