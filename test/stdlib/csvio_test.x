import csvio
import errors
import testing
function main() {
    let mutable r = csvio.new_reader("a,b,c\nd,e,f\n")
    when csvio.reader_read(r) is {
        Result.ok(value: rec) => {
            testing.equal(rec.length(), 3)
            testing.equal(rec[0], "a")
            testing.equal(rec[2], "c")
        }
        Result.error(problem: e) => { testing.fail(csvio.parse_error_string(e)) }
    }
    when csvio.reader_read(r) is {
        Result.ok(value: rec) => {
            testing.equal(rec.length(), 3)
            testing.equal(rec[0], "d")
        }
        Result.error(problem: e) => { testing.fail(csvio.parse_error_string(e)) }
    }
    // quoted fields with commas and doubled quotes
    let mutable q = csvio.new_reader("\"a,b\",\"c\"\"d\"\n")
    when csvio.reader_read(q) is {
        Result.ok(value: rec) => {
            testing.equal(rec.length(), 2)
            testing.equal(rec[0], "a,b")
            testing.equal(rec[1], "c\"d")
        }
        Result.error(problem: e) => { testing.fail(csvio.parse_error_string(e)) }
    }
    // field count mismatch
    let mutable fc = csvio.new_reader("a,b\nc\n")
    when csvio.reader_read(fc) is {
        Result.ok(value: rec) => { testing.equal(rec.length(), 2) }
        Result.error(problem: e) => { testing.fail("first read failed") }
    }
    when csvio.reader_read(fc) is {
        Result.ok(value: rec) => { testing.fail("expected field count error") }
        Result.error(problem: e) => { testing.equal(e.kind, csvio.ERR_FIELD_COUNT) }
    }
    // writer
    let mutable w = csvio.new_writer()
    csvio.writer_write(w, ["a,b", "c\"d", "plain"])
    testing.equal(csvio.writer_flush(w), "\"a,b\",\"c\"\"d\",plain\n")
    // lazy quotes
    let mutable lq = csvio.new_reader("\"unterminated\n")
    lq.lazy_quotes = true
    when csvio.reader_read(lq) is {
        Result.ok(value: rec) => { testing.equal(rec.length(), 1) }
        Result.error(problem: e) => { testing.fail(csvio.parse_error_string(e)) }
    }
    // comment line
    let mutable cm = csvio.new_reader("# comment\na,b\n")
    cm.comment = 35
    when csvio.reader_read(cm) is {
        Result.ok(value: rec) => {
            testing.equal(rec[0], "a")
            testing.equal(rec[1], "b")
        }
        Result.error(problem: e) => { testing.fail(csvio.parse_error_string(e)) }
    }
    // Regression: comment-only input must report EOF after comment skipping.
    let mutable co = csvio.new_reader("# comment")
    co.comment = 35
    when csvio.reader_read(co) is {
        Result.ok(value: rec) => { testing.fail("comment-only input produced a record") }
        Result.error(problem: e) => { testing.equal(e.kind, "EOF") }
    }
    let mutable co2 = csvio.new_reader("# one\n# two\n")
    co2.comment = 35
    when csvio.reader_read(co2) is {
        Result.ok(value: rec) => { testing.fail("multi-comment-only input produced a record") }
        Result.error(problem: e) => { testing.equal(e.kind, "EOF") }
    }
    // Regression: invalid comment delimiters (including comma reuse) fail.
    let mutable bad_comment = csvio.new_reader("a,b\n")
    bad_comment.comment = 34
    when csvio.reader_read(bad_comment) is {
        Result.ok(value: rec) => { testing.fail("invalid quote comment delimiter accepted") }
        Result.error(problem: e) => { testing.equal(e.kind, "invalid delimiter") }
    }
    let mutable same_comment = csvio.new_reader("a,b\n")
    same_comment.comment = 44
    when csvio.reader_read(same_comment) is {
        Result.ok(value: rec) => { testing.fail("comment equal to comma accepted") }
        Result.error(problem: e) => { testing.equal(e.kind, "invalid delimiter") }
    }
    print("csvio ok")
}
