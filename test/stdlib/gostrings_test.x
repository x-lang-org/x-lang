import bytes
import gostrings
import strings
import testing
import unicode_casetables
function main() {
    let r = gostrings.new_reader("hello")
    testing.equal(gostrings.reader_len(r), 5)
    testing.equal(gostrings.reader_size(r), 5)
    let text = gostrings.reader_read(r, 2)
    testing.equal(text, "he")
    testing.equal(gostrings.reader_len(r), 3)
    let b = gostrings.reader_read_byte(r)
    when b is {
        Option.some(value: v) => { testing.equal(v, 108) }
        Option.none => { testing.is_true(false) }
    }
    testing.is_true(gostrings.reader_unread_byte(r))
    let rr = gostrings.reader_read_rune(r)
    testing.is_true(gostrings.reader_unread_rune(r))
    testing.equal(gostrings.reader_len(r), 3)
    // Oversized unread on an empty reader must not underflow the index.
    let empty_reader = gostrings.new_reader("")
    when gostrings.reader_seek(empty_reader, 5, 0) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { testing.fail("empty seek failed") }
    }
    testing.is_false(gostrings.reader_unread_byte(empty_reader))
    testing.equal(empty_reader.index, 0)
    testing.equal(gostrings.reader_len(empty_reader), 0)
    // Oversized unread on a non-empty reader clamps to the last byte.
    let over_reader = gostrings.new_reader("abc")
    when gostrings.reader_seek(over_reader, 10, 0) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { testing.fail("oversized seek failed") }
    }
    testing.is_true(gostrings.reader_unread_byte(over_reader))
    testing.equal(over_reader.index, 2)
    testing.equal(gostrings.reader_read(over_reader, 10), "c")
    when gostrings.reader_seek(r, 1, 0) is {
        Result.ok(value: pos) => { testing.equal(pos, 1) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(gostrings.reader_read(r, 10), "ello")
    let repl = gostrings.new_replacer(["a", "b", "b", "c"])
    testing.equal(gostrings.replacer_replace(repl, "ab"), "bc")
    testing.equal(gostrings.replacer_write_string(repl, "aba"), "bcb")
    let mutable sb = new_string_builder()
    gostrings.builder_write_string(sb, "hi")
    gostrings.builder_write_byte(sb, 33)
    testing.equal(gostrings.builder_string(sb), "hi!")
    testing.equal(gostrings.builder_len(sb), 3)
    gostrings.builder_reset(sb)
    testing.equal(gostrings.builder_len(sb), 0)
    let data = bytes.from_string("ok")
    gostrings.builder_write(sb, data)
    testing.equal(gostrings.builder_string(sb), "ok")
    let cases = unicode_casetables.case_ranges()
    testing.is_true(gostrings.to_lower_special(cases, "ABC").length() == 3)
    testing.is_true(gostrings.to_upper_special(cases, "abc").length() == 3)
    testing.is_true(gostrings.to_title_special(cases, "abc").length() == 3)
    print("gostrings ok")
}
