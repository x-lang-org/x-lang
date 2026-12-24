import ascii_char
import testing

function main() {
    testing.equal(ascii_char.NULL, 0)
    testing.equal(ascii_char.CAPITALA, 65)
    testing.equal(ascii_char.SMALLA, 97)
    testing.equal(ascii_char.DELETE, 127)
    testing.equal(ascii_char.MAX, 127)
    testing.equal(ascii_char.MIN, 0)
    let a = ascii_char.from_u8(65)
    when a is {
        Option.some(value: value) => {
            testing.is_true(ascii_char.is_ascii(value))
            testing.equal(ascii_char.to_u8(value), 65)
            testing.equal(ascii_char.to_char(value), 'A')
        }
        Option.none => { testing.fail("expected ascii some") }
    }
    testing.is_true(ascii_char.eq_ignore_case(ascii_char.CAPITALA, ascii_char.SMALLA))
    testing.equal(ascii_char.escape_ascii(ascii_char.LINEFEED), "\\n")
    testing.equal(ascii_char.escape_ascii(ascii_char.SPACE), " ")
    testing.equal(ascii_char.escape_ascii(ascii_char.NULL), "\\x00")
    let d = ascii_char.digit(ascii_char.DIGIT7)
    when d is {
        Option.some(value: value) => { testing.equal(value, 7) }
        Option.none => { testing.fail("expected digit") }
    }
    testing.equal(ascii_char.digit_unchecked(ascii_char.SMALLF), 15)
    testing.equal(ascii_char.escape_default(ascii_char.APOSTROPHE), "\\'")
}
