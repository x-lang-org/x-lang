import gostrings
import testing

function main() {
    let r = gostrings.new_reader("héllo")
    testing.equal(gostrings.reader_len(r), 6)
    testing.equal(gostrings.reader_size(r), 6)
    // Read clamps a request that would split a multi-byte scalar.
    testing.equal(gostrings.reader_read(r, 2), "h")
    testing.equal(gostrings.reader_len(r), 5)
    testing.equal(gostrings.reader_read(r, 2), "é")
    testing.equal(gostrings.reader_len(r), 3)
    when gostrings.reader_read_rune(r) is {
        Option.some(value: v) => { testing.equal(v, 108) }
        Option.none => { testing.fail("read_rune expected l") }
    }
    testing.equal(gostrings.reader_read(r, 10), "lo")
    testing.equal(gostrings.reader_len(r), 0)
    when gostrings.reader_read_rune(r) is {
        Option.some(value: v) => { testing.fail("read_rune expected EOF") }
        Option.none => { }
    }

    // Byte-accurate reads and rune decoding of multi-byte scalars.
    let b = gostrings.new_reader("é中")
    when gostrings.reader_read_byte(b) is {
        Option.some(value: v) => { testing.equal(v, 195) }
        Option.none => { testing.fail("read_byte expected 0xC3") }
    }
    // Mid-scalar rune read yields U+FFFD and consumes one byte.
    when gostrings.reader_read_rune(b) is {
        Option.some(value: v) => { testing.equal(v, 65533) }
        Option.none => { testing.fail("mid-scalar rune expected replacement") }
    }
    // Now at the start of 中: decode the three-byte scalar and unread it.
    when gostrings.reader_read_rune(b) is {
        Option.some(value: v) => { testing.equal(v, 20013) }
        Option.none => { testing.fail("read_rune expected 中") }
    }
    testing.equal(gostrings.reader_len(b), 0)
    testing.is_true(gostrings.reader_unread_rune(b))
    testing.equal(gostrings.reader_len(b), 3)

    let c = gostrings.new_reader("aé")
    when gostrings.reader_read_rune(c) is {
        Option.some(value: v) => { testing.equal(v, 97) }
        Option.none => { testing.fail("read_rune expected a") }
    }
    when gostrings.reader_read_rune(c) is {
        Option.some(value: v) => { testing.equal(v, 233) }
        Option.none => { testing.fail("read_rune expected é") }
    }
    testing.equal(gostrings.reader_len(c), 0)
    testing.is_true(gostrings.reader_unread_rune(c))
    testing.equal(gostrings.reader_len(c), 2)
    when gostrings.reader_seek(c, 0, 2) is {
        Result.ok(value: pos) => { testing.equal(pos, 3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(gostrings.reader_read_at(c, 1, 2), "é")
    print("gostrings utf8 ok")
}
