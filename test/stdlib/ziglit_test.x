import testing
import ziglit

function main() {
    let parsed = ziglit.parse_char_literal("'A'")
    testing.is_true(parsed.success)
    testing.equal(parsed.code, 65)
    let w = ziglit.parse_write("\"hi\\n\\x41\"")
    testing.is_true(w.success)
    testing.equal(w.value, "hi\nA")
    let bad = ziglit.parse_write("\"bad\\q\"")
    testing.is_false(bad.success)
    testing.equal(bad.error.kind, "invalid_escape_character")
    let n = ziglit.parse_number_literal("0xff")
    testing.equal(n.tag, "int")
    testing.equal(n.base, 16)
    testing.equal(n.int_value, 255)
    let f = ziglit.parse_number_literal("1.5e2")
    testing.equal(f.tag, "float")
    let f2 = ziglit.parse_number_literal("1_000")
    testing.equal(f2.int_value, 1000)
    print("ziglit ok")
}
