import bstr
import bytes
import cstr
import iobuf
import osstr
import errors
import testing
import utf8

function bytes_text(data: Bytes) -> string {
    let converted = bytes.to_string(data)
    when converted is {
        Result.ok(value: value) => { return value }
        Result.error(problem: e) => { testing.fail("bytes.to_string failed"); return "" }
    }
}

function main() {
    let data = bytes.from_string("hi there")
    testing.equal(bytes_text(iobuf.new(data)), "hi there")
    let advanced = iobuf.advance(data, 3)
    testing.equal(bytes_text(advanced), "there")
    let parts = iobuf.advance_slices([bytes.from_string("ab"), bytes.from_string("cd")], 3)
    testing.equal(bytes_text(parts[0]), "d")
    testing.equal(cstr.count_bytes(bytes.from_string("ab")), 2)
    let made = cstr.new(bytes.from_string("abc"))
    when made is {
        Result.ok(value: value) => {
            testing.equal(bytes.length(value), 4)
            testing.is_true(cstr.is_empty(bytes.from_string("")))
            let text = cstr.to_string(value)
            when text is {
                Result.ok(value: t) => { testing.equal(t, "abc") }
                Result.error(problem: e) => { testing.fail("cstr to_string") }
            }
        }
        Result.error(problem: e) => { testing.fail("cstr new failed") }
    }
    testing.equal(osstr.to_string_lossy(bytes.from_string("ok")), "ok")
    testing.is_true(osstr.is_ascii(bytes.from_string("abc")))
    testing.equal(bstr.escape_ascii(bytes.from_string("a\n")), "a\\n")
    testing.equal(bstr.escape_debug("a\n"), "a\\n")
    testing.equal(bstr.escape_unicode("A"), "\\u{{41}}")
    let bounds = bstr.char_indices("aé")
    testing.equal(bounds.length(), 2)
    let (second_offset, second_char) = bounds[1]
    testing.equal(second_offset, 1)
    testing.equal(bstr.is_char_boundary("aé", 1), true)
    testing.equal(bstr.is_char_boundary("aé", 2), false)
    testing.equal(bstr.floor_char_boundary("aé", 2), 1)
    testing.equal(bstr.ceil_char_boundary("aé", 2), 3)
    let got = bstr.get("héllo", 1, 3)
    when got is {
        Option.some(value: value) => { testing.equal(value, "él") }
        Option.none => { testing.fail("char get expected") }
    }
    let r = bstr.substr_range("abcabc", "bc")
    when r is {
        Option.some(value: pair) => {
            let (start_byte, end_byte) = pair
            testing.equal(start_byte, 1)
            testing.equal(end_byte, 3)
        }
        Option.none => { testing.fail("substr expected") }
    }
    let chunks = bstr.utf8_chunks(bytes.from_string("ab"))
    testing.equal(chunks.length(), 1)
    let stripped = bstr.strip_circumfix(bytes.from_string("(hi)"), bytes.from_string("("), bytes.from_string(")"))
    when stripped is {
        Option.some(value: value) => { testing.equal(bytes_text(value), "hi") }
        Option.none => { testing.fail("circumfix expected") }
    }
    testing.equal(bstr.string_insert("ac", 1, 'b'), "abc")
    let (popped, ch) = bstr.string_pop("ab")
    testing.equal(popped, "a")
    testing.equal(bstr.chunk_by([1, 1, 2], function(a: integer, b: integer) -> boolean { return a == b }).length(), 2)
}
