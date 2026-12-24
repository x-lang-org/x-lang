import errors
import limits
import math
import format
import parse
import testing

function default_chain(a: integer = 2, b: integer = a + 3) -> integer {
    return a * 10 + b
}

function expect_kind<T>(result: Result<T, Error>, kind: ErrorKind) {
    testing.is_true(errors_is_kind(result, kind), "expected error kind")
}

function main() {
    let ok = Result.ok(value: 7)
    let bad = Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "bad"))
    testing.is_true(errors_is_ok(ok))
    testing.is_false(errors_is_error(ok))
    testing.is_true(errors_is_error(bad))
    testing.is_true(errors_is_kind(bad, ErrorKind.invalid_input))
    testing.is_false(errors_is_kind(bad, ErrorKind.other))
    testing.equal(errors_value_or(bad, 9), 9)
    testing.is_false(errors_is_kind(ok, ErrorKind.invalid_input))
    testing.equal(errors_kind_code(ErrorKind.out_of_range), 5)

    let some = Option.some(value: 4)
    testing.is_true(errors_is_some(some))
    testing.is_false(errors_is_some(Option.none))
    testing.equal(errors_option_or(some, 1), 4)
    testing.equal(errors_option_or(Option.none, 11), 11)

    testing.equal(limits.INTEGER_MAX, 9223372036854775807)
    testing.equal(limits.INTEGER_MIN, -9223372036854775807 - 1)
    testing.equal(limits.CHARACTER_MAX, 1114111)
    testing.is_true(limits.FLOAT_EPSILON > 0.0)
    testing.is_true(limits.FLOAT_MAX > limits.FLOAT_MIN)

    testing.close_enough(math.sqrt(9.0), 3.0, 1.0e-12)
    testing.equal(math.abs(-5), 5)
    testing.close_enough(math.abs(-2.5), 2.5, 1.0e-12)
    testing.equal(math.floor(2.7), 2.0)
    testing.equal(math.ceil(2.1), 3.0)
    testing.equal(math.trunc(-2.7), -2.0)
    testing.equal(math.round(2.5), 3.0)
    testing.close_enough(math.pow(2.0, 10.0), 1024.0, 1.0e-9)
    testing.close_enough(math.hypot(3.0, 4.0), 5.0, 1.0e-12)
    testing.equal(math.min(3, 5), 3)
    testing.close_enough(math.max(2.5, 1.5), 2.5, 1.0e-12)
    testing.equal(math.clamp(10, 0, 7), 7)
    testing.equal(math.sign(-0.5), -1)
    testing.is_true(math.is_nan(math.sqrt(-1.0)))
    testing.is_true(math.is_finite(1.0))
    testing.is_true(math.is_infinite(math.log(0.0)))

    let add_ok = math.checked_add(limits.INTEGER_MAX, 0)
    testing.is_true(errors_is_some(add_ok))
    testing.is_false(errors_is_some(math.checked_add(limits.INTEGER_MAX, 1)))
    testing.is_false(errors_is_some(math.checked_sub(limits.INTEGER_MIN, 1)))
    let small_sum = math.checked_add(2, 3)
    when small_sum is {
        Option.some(value: v) => { testing.equal(v, 5) }
        Option.none => { testing.fail("checked_add should succeed") }
    }
    let mul_ok = math.checked_mul(-3, 4)
    when mul_ok is {
        Option.some(value: v) => { testing.equal(v, -12) }
        Option.none => { testing.fail("checked_mul should succeed") }
    }
    testing.is_false(errors_is_some(math.checked_mul(limits.INTEGER_MIN, -1)))
    testing.is_false(errors_is_some(math.checked_mul(-2, limits.INTEGER_MIN)))
    testing.is_false(errors_is_some(math.checked_mul(limits.INTEGER_MIN, limits.INTEGER_MIN)))
    testing.is_false(errors_is_some(math.checked_negate(limits.INTEGER_MIN)))
    testing.equal(math.wrapping_add(limits.INTEGER_MAX, 1), limits.INTEGER_MIN)
    testing.equal(math.wrapping_sub(limits.INTEGER_MIN, 1), limits.INTEGER_MAX)
    testing.equal(math.wrapping_mul(limits.INTEGER_MAX, 2), -2)
    testing.equal(math.saturating_add(limits.INTEGER_MAX, 5), limits.INTEGER_MAX)
    testing.equal(math.saturating_sub(limits.INTEGER_MIN, 5), limits.INTEGER_MIN)
    testing.equal(math.saturating_mul(-2, limits.INTEGER_MAX), limits.INTEGER_MIN)
    testing.equal(math.saturating_negate(limits.INTEGER_MIN), limits.INTEGER_MAX)

    testing.equal(format.integer(255, 16), "ff")
    testing.equal(format.integer(-255, 16), "-ff")
    testing.equal(format.integer(limits.INTEGER_MIN, 10), "-9223372036854775808")
    testing.equal(format.integer(0, 2), "0")
    testing.equal(format.fixed(12.345, 2), "12.35")
    testing.equal(format.scientific(12345.0, 2), "1.23e+04")
    testing.equal(format.padded_integer(7, 4), "0007")

    let int_ok = parse.integer("123")
    when int_ok is {
        Result.ok(value: v) => { testing.equal(v, 123) }
        Result.error(problem: e) => { testing.fail("parse.integer 123 failed") }
    }
    let int_min = parse.integer("-9223372036854775808")
    when int_min is {
        Result.ok(value: v) => { testing.equal(v, limits.INTEGER_MIN) }
        Result.error(problem: e) => { testing.fail("parse.integer min failed") }
    }
    expect_kind(parse.integer("9223372036854775808"), ErrorKind.out_of_range)
    expect_kind(parse.integer("12x"), ErrorKind.invalid_input)
    expect_kind(parse.integer(" 42 "), ErrorKind.invalid_input)
    let spaced = parse.integer(" 42 ", allow_whitespace: true)
    when spaced is {
        Result.ok(value: v) => { testing.equal(v, 42) }
        Result.error(problem: e) => { testing.fail("parse.integer whitespace failed") }
    }
    let hex = parse.integer("0xff", base: 0)
    when hex is {
        Result.ok(value: v) => { testing.equal(v, 255) }
        Result.error(problem: e) => { testing.fail("parse.integer hex failed") }
    }
    let float_ok = parse.float("  -12.5e1 ", allow_whitespace: true)
    when float_ok is {
        Result.ok(value: v) => { testing.close_enough(v, -125.0, 1.0e-12) }
        Result.error(problem: e) => { testing.fail("parse.float failed") }
    }
    expect_kind(parse.float("nan"), ErrorKind.invalid_input)
    expect_kind(parse.float("1e999"), ErrorKind.out_of_range)
    let boolean_ok = parse.boolean("true")
    when boolean_ok is {
        Result.ok(value: v) => { testing.is_true(v) }
        Result.error(problem: e) => { testing.fail("parse.boolean failed") }
    }
    expect_kind(parse.boolean("True"), ErrorKind.invalid_input)
    let char_ok = parse.character("世")
    when char_ok is {
        Result.ok(value: v) => { testing.equal(v, '世') }
        Result.error(problem: e) => { testing.fail("parse.character failed") }
    }
    expect_kind(parse.character("ab"), ErrorKind.invalid_input)

    testing.equal(default_chain(), 25)
    print("core ok")
}
