import bytes
import gobytesx
import testing
import unicode_casetables
function main() {
    let mutable b = gobytesx.new_buffer(bytes.from_string("hello"))
    testing.equal(gobytesx.buffer_len(b), 5)
    testing.is_true(gobytesx.buffer_cap(b) >= 5)
    testing.equal(gobytesx.buffer_string(b), "hello")
    let first = gobytesx.buffer_read(b, 2)
    testing.equal(bytes.length(first), 2)
    testing.equal(gobytesx.buffer_len(b), 3)
    gobytesx.buffer_write_string(b, "!")
    testing.equal(gobytesx.buffer_string(b), "llo!")
    gobytesx.buffer_reset(b)
    gobytesx.buffer_write_string(b, "abc,def")
    testing.equal(gobytesx.buffer_read_string(b, 44), "abc,")
    testing.equal(gobytesx.buffer_string(b), "def")
    let mutable b2 = gobytesx.new_buffer_string("xyz")
    gobytesx.buffer_write_rune(b2, 233)
    testing.equal(bytes.length(bytes.slice(b2.data, 0, bytes.length(b2.data))), 5)
    gobytesx.buffer_truncate(b2, 3)
    testing.equal(gobytesx.buffer_len(b2), 3)
    let peeked = gobytesx.buffer_peek(b2, 2)
    testing.equal(bytes.length(peeked), 2)
    testing.equal(gobytesx.buffer_len(b2), 3)
    let nexted = gobytesx.buffer_next(b2, 1)
    testing.equal(bytes.length(nexted), 1)
    let mutable r = gobytesx.new_reader(bytes.from_string("abcdef"))
    testing.equal(gobytesx.reader_len(r), 6)
    testing.equal(gobytesx.reader_size(r), 6)
    let chunk = gobytesx.reader_read(r, 3)
    testing.equal(bytes.length(chunk), 3)
    testing.equal(gobytesx.reader_len(r), 3)
    when gobytesx.reader_read_byte(r) is {
        Option.some(value: v) => { testing.equal(v, 100) }
        Option.none => { testing.is_true(false) }
    }
    testing.is_true(gobytesx.reader_unread_byte(r))
    let dst = bytes.new()
    testing.equal(gobytesx.reader_write_to(r, dst), 3)
    testing.equal(gobytesx.reader_len(r), 0)
    let cases = unicode_casetables.case_ranges()
    let up = gobytesx.to_upper_special(cases, bytes.from_string("abc"))
    testing.equal(bytes.length(up), 3)
    testing.is_true(gobytesx.ERRTOOLARGE.length() > 0)
    testing.equal(gobytesx.MINREAD, 512)
    print("gobytesx ok")
}
