import bigint
import bytes
import errors
import math
import testing

function expect_bigint(result: Result<BigInt, Error>, expected: string, label: string) {
    when result is {
        Result.ok(value: v) => { testing.equal(bigint.to_string(v), expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": unexpected error " + e.message) }
    }
}

function expect_text(result: Result<string, Error>, expected: string, label: string) {
    when result is {
        Result.ok(value: v) => { testing.equal(v, expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": unexpected error " + e.message) }
    }
}

function expect_kind<T>(result: Result<T, Error>, kind: ErrorKind, label: string) {
    testing.is_true(errors.is_kind(result, kind), label + ": expected error kind")
}

function make_bytes(values: [integer]) -> Bytes {
    let out = bytes.new(values.length())
    let mutable index = 0
    while index < values.length() {
        bytes.append(out, values[index])
        index += 1
    }
    return out
}

function expect_bytes(actual: Bytes, expected: [integer], label: string) {
    testing.equal(bytes.length(actual), expected.length(), label + ": length")
    let mutable index = 0
    while index < expected.length() {
        let item = bytes.get(actual, index)
        when item is {
            Option.some(value: v) => { testing.equal(v, expected[index], label + ": byte") }
            Option.none => { testing.fail(label + ": missing byte") }
        }
        index += 1
    }
}

function main() {
    // ------------------------------------------------------- parse_base
    expect_bigint(bigint.parse_base("1010", 2), "10", "parse_base binary")
    expect_bigint(bigint.parse_base("-ff", 16), "-255", "parse_base lowercase hex")
    expect_bigint(bigint.parse_base("+1z", 36), "71", "parse_base base36 plus")
    expect_bigint(bigint.parse_base("Z", 36), "35", "parse_base uppercase letter")
    expect_bigint(bigint.parse_base("Ff", 16), "255", "parse_base mixed case hex")
    expect_bigint(bigint.parse_base("a", 11), "10", "parse_base digit equal to base-1")
    expect_bigint(bigint.parse_base("000123", 10), "123", "parse_base leading zeros")
    expect_bigint(bigint.parse_base("-000", 10), "0", "parse_base negative zero")
    expect_bigint(bigint.parse_base("0", 2), "0", "parse_base zero")
    expect_bigint(bigint.parse_base("123456789012345678901234567890", 10), "123456789012345678901234567890", "parse_base large decimal")

    expect_kind(bigint.parse_base("", 10), ErrorKind.invalid_input, "parse_base empty")
    expect_kind(bigint.parse_base("+", 10), ErrorKind.invalid_input, "parse_base lone plus")
    expect_kind(bigint.parse_base("-", 10), ErrorKind.invalid_input, "parse_base lone minus")
    expect_kind(bigint.parse_base("12", 1), ErrorKind.invalid_input, "parse_base base too small")
    expect_kind(bigint.parse_base("12", 37), ErrorKind.invalid_input, "parse_base base too large")
    expect_kind(bigint.parse_base("2", 2), ErrorKind.invalid_input, "parse_base invalid binary digit")
    expect_kind(bigint.parse_base("1A", 10), ErrorKind.invalid_input, "parse_base letter in decimal")
    expect_kind(bigint.parse_base("g", 16), ErrorKind.invalid_input, "parse_base invalid hex digit")
    expect_kind(bigint.parse_base(" 12", 10), ErrorKind.invalid_input, "parse_base leading whitespace")
    expect_kind(bigint.parse_base("12 ", 10), ErrorKind.invalid_input, "parse_base trailing whitespace")
    expect_kind(bigint.parse_base("1_0", 10), ErrorKind.invalid_input, "parse_base underscore")

    // -------------------------------------------- to_string_base / roundtrip
    let v = bigint.parse("123456789012345678901234567890")
    let expected_binary = "1100011101110100100001111111101101100001101110011111000001110111001001110001111110000101011010010"
    expect_text(bigint.to_string_base(v, 2), expected_binary, "to_string_base base2")
    expect_text(bigint.to_string_base(v, 10), "123456789012345678901234567890", "to_string_base base10")
    expect_text(bigint.to_string_base(v, 16), "18ee90ff6c373e0ee4e3f0ad2", "to_string_base base16 lower")
    expect_text(bigint.to_string_base(v, 16, true), "18EE90FF6C373E0EE4E3F0AD2", "to_string_base base16 upper")
    expect_text(bigint.to_string_base(v, 36), "byw97um9s91dlz68tsi", "to_string_base base36 lower")
    expect_text(bigint.to_string_base(v, 36, true), "BYW97UM9S91DLZ68TSI", "to_string_base base36 upper")
    expect_text(bigint.to_string_base(bigint.from_integer(255), 2), "11111111", "to_string_base 255 binary")
    expect_text(bigint.to_string_base(bigint.from_integer(-255), 16), "-ff", "to_string_base negative")
    expect_text(bigint.to_string_base(bigint.from_integer(0), 2), "0", "to_string_base zero base2")
    expect_text(bigint.to_string_base(bigint.from_integer(0), 36, true), "0", "to_string_base zero base36")
    expect_kind(bigint.to_string_base(v, 1), ErrorKind.invalid_input, "to_string_base base too small")
    expect_kind(bigint.to_string_base(v, 37), ErrorKind.invalid_input, "to_string_base base too large")

    let bases = [2, 3, 8, 10, 16, 36]
    let mutable base_index = 0
    while base_index < bases.length() {
        let base = bases[base_index]
        let encoded = bigint.to_string_base(v, base)
        when encoded is {
            Result.ok(value: text) => {
                expect_bigint(bigint.parse_base(text, base), "123456789012345678901234567890", "roundtrip base {string(base)}")
            }
            Result.error(problem: e) => { testing.fail("to_string_base failed: " + e.message) }
        }
        base_index += 1
    }

    // ------------------------------------------- bit_length / trailing zeros / bit
    testing.equal(bigint.bit_length(bigint.from_integer(0)), 0)
    testing.equal(bigint.bit_length(bigint.from_integer(1)), 1)
    testing.equal(bigint.bit_length(bigint.from_integer(2)), 2)
    testing.equal(bigint.bit_length(bigint.from_integer(255)), 8)
    testing.equal(bigint.bit_length(bigint.from_integer(-255)), 8)
    testing.equal(bigint.bit_length(v), 97)
    testing.equal(bigint.bit_length(bigint.parse("9223372036854775807")), 63)
    testing.equal(bigint.bit_length(bigint.parse("9223372036854775808")), 64)
    testing.equal(bigint.bit_length(bigint.parse("18446744073709551615")), 64)

    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(0)), 0)
    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(1)), 0)
    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(2)), 1)
    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(8)), 3)
    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(12)), 2)
    testing.equal(bigint.trailing_zero_bits(bigint.from_integer(-12)), 2)
    testing.equal(bigint.trailing_zero_bits(v), 1)
    testing.equal(bigint.trailing_zero_bits(bigint.parse("9223372036854775808")), 63)
    testing.equal(bigint.trailing_zero_bits(bigint.parse("18446744073709551615")), 0)

    testing.equal(bigint.bit(bigint.from_integer(0), 0), 0)
    testing.equal(bigint.bit(bigint.from_integer(0), 50), 0)
    testing.equal(bigint.bit(v, 0), 0)
    testing.equal(bigint.bit(v, 1), 1)
    testing.equal(bigint.bit(v, 4), 1)
    testing.equal(bigint.bit(v, 6), 1)
    testing.equal(bigint.bit(v, 96), 1)
    testing.equal(bigint.bit(v, 97), 0)
    testing.equal(bigint.bit(bigint.from_integer(255), 7), 1)
    testing.equal(bigint.bit(bigint.from_integer(255), 8), 0)
    testing.equal(bigint.bit(bigint.from_integer(-255), 7), 1)
    testing.equal(bigint.bit(bigint.from_integer(1), 100), 0)

    // ------------------------------------------------------- int64 / uint64
    testing.is_true(bigint.is_int64(bigint.parse("9223372036854775807")))
    testing.is_false(bigint.is_int64(bigint.parse("9223372036854775808")))
    testing.is_true(bigint.is_int64(bigint.parse("-9223372036854775808")))
    testing.is_false(bigint.is_int64(bigint.parse("-9223372036854775809")))
    testing.is_true(bigint.is_int64(bigint.from_integer(0)))
    testing.is_true(bigint.is_int64(bigint.from_integer(-1)))

    testing.is_true(bigint.is_uint64(bigint.from_integer(0)))
    testing.is_false(bigint.is_uint64(bigint.from_integer(-1)))
    testing.is_true(bigint.is_uint64(bigint.parse("9223372036854775807")))
    testing.is_true(bigint.is_uint64(bigint.parse("9223372036854775808")))
    testing.is_true(bigint.is_uint64(bigint.parse("18446744073709551615")))
    testing.is_false(bigint.is_uint64(bigint.parse("18446744073709551616")))
    testing.is_false(bigint.is_uint64(bigint.parse("-9223372036854775808")))

    // ------------------------------------------------------- bytes / set_bytes
    expect_bytes(bigint.bytes(bigint.from_integer(0)), [], "bytes zero")
    expect_bytes(bigint.bytes(bigint.from_integer(255)), [255], "bytes 255")
    expect_bytes(bigint.bytes(bigint.from_integer(256)), [1, 0], "bytes 256")
    expect_bytes(bigint.bytes(bigint.from_integer(65536)), [1, 0, 0], "bytes 65536")
    expect_bytes(bigint.bytes(bigint.from_integer(-65536)), [1, 0, 0], "bytes negative abs")
    expect_bytes(bigint.bytes(v), [1, 142, 233, 15, 246, 195, 115, 224, 238, 78, 63, 10, 210], "bytes large")
    expect_bytes(bigint.bytes(bigint.parse("9223372036854775808")), [128, 0, 0, 0, 0, 0, 0, 0], "bytes 2^63")

    testing.equal(bigint.to_string(bigint.set_bytes(bytes.new())), "0")
    testing.equal(bigint.to_string(bigint.set_bytes(make_bytes([0, 0, 1]))), "1")
    testing.equal(bigint.to_string(bigint.set_bytes(make_bytes([255]))), "255")
    testing.equal(bigint.to_string(bigint.set_bytes(make_bytes([1, 0]))), "256")
    testing.equal(bigint.to_string(bigint.set_bytes(make_bytes([1, 142, 233, 15, 246, 195, 115, 224, 238, 78, 63, 10, 210]))), "123456789012345678901234567890")
    expect_bytes(bigint.bytes(bigint.set_bytes(make_bytes([1, 142, 233, 15, 246, 195, 115, 224, 238, 78, 63, 10, 210]))), [1, 142, 233, 15, 246, 195, 115, 224, 238, 78, 63, 10, 210], "bytes roundtrip")

    // ------------------------------------------------------- float64
    testing.equal(bigint.float64(bigint.from_integer(0)), 0.0)
    testing.equal(bigint.float64(bigint.from_integer(1)), 1.0)
    testing.equal(bigint.float64(bigint.from_integer(-42)), -42.0)
    testing.close_enough(bigint.float64(bigint.parse("1000000000000000000")), 1.0e18, 1.0, "float64 1e18")
    testing.close_enough(bigint.float64(v), 1.2345678901234568e+29, 1.0e15, "float64 large")
    testing.close_enough(bigint.float64(bigint.negate(v)), -1.2345678901234568e+29, 1.0e15, "float64 negative large")
    testing.close_enough(bigint.float64(bigint.pow(bigint.from_integer(2), 100)), 1.2676506002282294e+30, 1.0e16, "float64 2^100")
    testing.close_enough(bigint.float64(bigint.from_integer(9007199254740993)), 9007199254740992.0, 0.5, "float64 2^53+1")
    testing.is_true(math.is_infinite(bigint.float64(bigint.pow(bigint.from_integer(10), 400))))
    testing.is_true(bigint.float64(bigint.pow(bigint.from_integer(10), 400)) > 0.0)
    testing.is_true(math.is_infinite(bigint.float64(bigint.negate(bigint.pow(bigint.from_integer(10), 400)))))
    testing.is_true(bigint.float64(bigint.negate(bigint.pow(bigint.from_integer(10), 400))) < 0.0)

    // ------------------------------------------------------- binomial
    testing.equal(bigint.to_string(bigint.binomial(10, 3)), "120")
    testing.equal(bigint.to_string(bigint.binomial(100, 2)), "4950")
    testing.equal(bigint.to_string(bigint.binomial(50, 25)), "126410606437752")
    testing.equal(bigint.to_string(bigint.binomial(100, 99)), "100")
    testing.equal(bigint.to_string(bigint.binomial(100, 1)), "100")
    testing.equal(bigint.to_string(bigint.binomial(100, 0)), "1")
    testing.equal(bigint.to_string(bigint.binomial(0, 0)), "1")
    testing.equal(bigint.to_string(bigint.binomial(100, 50)), "100891344545564193334812497256")
    testing.equal(bigint.to_string(bigint.binomial(10, -1)), "0")
    testing.equal(bigint.to_string(bigint.binomial(10, 11)), "0")
    testing.equal(bigint.to_string(bigint.binomial(-1, 0)), "0")

    // ------------------------------------------------------- mul_range
    testing.equal(bigint.to_string(bigint.mul_range(1, 10)), "3628800")
    testing.equal(bigint.to_string(bigint.mul_range(5, 10)), "151200")
    testing.equal(bigint.to_string(bigint.mul_range(20, 25)), "127512000")
    testing.equal(bigint.to_string(bigint.mul_range(5, 5)), "5")
    testing.equal(bigint.to_string(bigint.mul_range(1, 25)), "15511210043330985984000000")
    testing.equal(bigint.to_string(bigint.mul_range(0, 0)), "0")
    testing.equal(bigint.to_string(bigint.mul_range(0, 5)), "0")
    testing.equal(bigint.to_string(bigint.mul_range(-2, 2)), "0")
    testing.equal(bigint.to_string(bigint.mul_range(1, 0)), "1")
    testing.equal(bigint.to_string(bigint.mul_range(-4, -1)), "24")
    testing.equal(bigint.to_string(bigint.mul_range(-5, -3)), "-60")
    testing.equal(bigint.to_string(bigint.mul_range(-3, -3)), "-3")
    testing.equal(bigint.to_string(bigint.mul_range(7, 3)), "1")

    // ------------------------------------------------------- mod_inverse
    expect_bigint(bigint.mod_inverse(bigint.from_integer(3), bigint.from_integer(11)), "4", "mod_inverse 3 mod 11")
    expect_bigint(bigint.mod_inverse(bigint.from_integer(8), bigint.from_integer(11)), "7", "mod_inverse 8 mod 11")
    expect_bigint(bigint.mod_inverse(bigint.from_integer(-3), bigint.from_integer(11)), "7", "mod_inverse -3 mod 11")
    expect_bigint(bigint.mod_inverse(bigint.from_integer(-1), bigint.from_integer(100)), "99", "mod_inverse -1 mod 100")
    expect_bigint(bigint.mod_inverse(bigint.from_integer(1), bigint.from_integer(100)), "1", "mod_inverse 1 mod 100")
    expect_bigint(bigint.mod_inverse(bigint.from_integer(0), bigint.from_integer(1)), "0", "mod_inverse 0 mod 1")
    expect_bigint(bigint.mod_inverse(bigint.from_integer(1234567), bigint.from_integer(1000000007)), "989145189", "mod_inverse large modulus")
    expect_bigint(bigint.mod_inverse(v, bigint.from_integer(1000000007)), "700683479", "mod_inverse huge value")
    expect_kind(bigint.mod_inverse(bigint.from_integer(2), bigint.from_integer(4)), ErrorKind.invalid_input, "mod_inverse non-coprime")
    expect_kind(bigint.mod_inverse(bigint.from_integer(14), bigint.from_integer(21)), ErrorKind.invalid_input, "mod_inverse gcd 7")
    expect_kind(bigint.mod_inverse(bigint.from_integer(0), bigint.from_integer(5)), ErrorKind.invalid_input, "mod_inverse zero value")
    expect_kind(bigint.mod_inverse(bigint.from_integer(3), bigint.from_integer(0)), ErrorKind.invalid_input, "mod_inverse zero modulus")
    expect_kind(bigint.mod_inverse(bigint.from_integer(3), bigint.from_integer(-11)), ErrorKind.invalid_input, "mod_inverse negative modulus")

    print("bigint extensions ok")
}
