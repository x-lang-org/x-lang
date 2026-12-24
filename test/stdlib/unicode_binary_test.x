import binary
import bytes
import errors
import strings
import testing
import unicode

function hex_of(data: Bytes) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < bytes.length(data) {
        let v = _runtime_bytes_get(data, i)
        let digits = "0123456789abcdef"
        out.append_char(digits[v >> 4])
        out.append_char(digits[v & 15])
        i += 1
    }
    return out.to_string()
}

function make_bytes(values: [integer]) -> Bytes {
    let out = bytes.new(values.length())
    let mutable i = 0
    while i < values.length() {
        bytes.append(out, values[i])
        i += 1
    }
    return out
}

function main() {
    // Unicode scalar properties and mappings
    testing.is_true(unicode.is_letter('A'))
    testing.is_true(unicode.is_letter('世'))
    testing.is_true(unicode.is_upper('A'))
    testing.is_true(unicode.is_lower('a'))
    testing.is_true(unicode.is_decimal_digit('7'))
    testing.is_false(unicode.is_decimal_digit('a'))
    testing.is_true(unicode.is_whitespace(' '))
    testing.is_true(unicode.is_whitespace('\u3000'))
    testing.is_false(unicode.is_whitespace('x'))
    testing.is_true(unicode.is_punctuation('!'))
    testing.is_true(unicode.is_symbol('+'))
    testing.is_true(unicode.is_mark('\u0301'))
    testing.is_true(unicode.is_separator(' '))
    testing.is_true(unicode.is_control('\n'))
    testing.equal(unicode.to_upper('a'), 'A')
    testing.equal(unicode.to_lower('A'), 'a')
    testing.equal(unicode.to_upper('é'), 'É')
    testing.equal(unicode.to_upper_text("straße"), "STRASSE")
    testing.equal(unicode.to_lower_text("İSTANBUL"), "i\u0307stanbul")
    testing.equal(unicode.case_fold("Straße"), "strasse")
    testing.equal(strings.to_upper("hello 世界"), "HELLO 世界")
    testing.equal(strings.to_lower("HeLLo"), "hello")
    testing.equal(unicode.category_name('A'), "Lu")
    testing.equal(unicode.category_name('世'), "Lo")
    testing.equal(unicode.category_name('7'), "Nd")
    testing.equal(unicode.category_name(' '), "Zs")
    testing.equal(unicode.category_name('\n'), "Cc")

    // Binary integer encodings
    when binary.encode_u16(4660) is {
        Result.ok(value: b) => { testing.equal(hex_of(b), "3412") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when binary.encode_u16(4660, ByteOrder.big) is {
        Result.ok(value: b) => { testing.equal(hex_of(b), "1234") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(binary.encode_u16(65536), ErrorKind.out_of_range))
    testing.is_true(errors.is_kind(binary.encode_u16(-1), ErrorKind.out_of_range))
    when binary.encode_u32(305419896) is {
        Result.ok(value: b) => { testing.equal(hex_of(b), "78563412") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(hex_of(binary.encode_u64(-1)), "ffffffffffffffff")
    when binary.encode_i16(-2, ByteOrder.big) is {
        Result.ok(value: b) => { testing.equal(hex_of(b), "fffe") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when binary.encode_i8(-1) is {
        Result.ok(value: b) => { testing.equal(hex_of(b), "ff") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(binary.encode_i8(128), ErrorKind.out_of_range))

    when binary.decode_u16(make_bytes([52, 18]), 0) is {
        Result.ok(value: v) => { testing.equal(v, 4660) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(binary.decode_u16(make_bytes([52, 18]), 1), ErrorKind.out_of_range))
    when binary.decode_i16(make_bytes([255, 255]), 0) is {
        Result.ok(value: v) => { testing.equal(v, -1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when binary.decode_i64(make_bytes([255, 255, 255, 255, 255, 255, 255, 255]), 0) is {
        Result.ok(value: v) => { testing.equal(v, -1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when binary.decode_f64(binary.encode_f64(-1.5, ByteOrder.big), 0, ByteOrder.big) is {
        Result.ok(value: v) => { testing.close_enough(v, -1.5, 1.0e-12) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when binary.decode_f32(binary.encode_f32(3.25), 0) is {
        Result.ok(value: v) => { testing.close_enough(v, 3.25, 1.0e-6) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(hex_of(binary.encode_varint(300)), "ac02")
    testing.equal(hex_of(binary.encode_varint(0)), "00")
    testing.equal(hex_of(binary.encode_varint(-1)), "ffffffffffffffffff01")
    when binary.decode_varint(make_bytes([172, 2])) is {
        Result.ok(value: r) => {
            testing.equal(r.value, 300)
            testing.equal(r.next_offset, 2)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when binary.decode_varint(make_bytes([255, 255, 255, 255, 255, 255, 255, 255, 255, 1])) is {
        Result.ok(value: r) => {
            testing.equal(r.value, -1)
            testing.equal(r.next_offset, 10)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(binary.decode_varint(make_bytes([128])), ErrorKind.out_of_range))
    print("unicode_binary ok")
}
