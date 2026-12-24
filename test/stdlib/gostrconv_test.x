import gostrconv
import testing
function main() {
    testing.equal(gostrconv.itoa(-42), "-42")
    testing.equal(gostrconv.format_int(255, 16), "ff")
    testing.equal(gostrconv.format_bool(true), "true")
    when gostrconv.atoi("123") is {
        Result.ok(value: v) => { testing.equal(v, 123) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    when gostrconv.parse_int("0x1f", 0, 64) is {
        Result.ok(value: v) => { testing.equal(v, 31) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    when gostrconv.parse_bool("True") is {
        Result.ok(value: v) => { testing.is_true(v) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    when gostrconv.parse_float("3.5", 64) is {
        Result.ok(value: v) => { testing.equal(v, 3.5) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(gostrconv.quote("a\"b\nc"), "\"a\\\"b\\nc\"")
    when gostrconv.unquote("\"a\\\"b\\nc\"") is {
        Result.ok(value: s) => { testing.equal(s, "a\"b\nc") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(gostrconv.quote_to_ascii("é"), "\"\\u00e9\"")
    testing.equal(gostrconv.quote_rune(65), "'A'")
    testing.is_true(gostrconv.can_backquote("abc"))
    testing.is_false(gostrconv.can_backquote("a`b"))
    when gostrconv.quoted_prefix("\"ab\" rest") is {
        Result.ok(value: q) => { testing.equal(q, "\"ab\"") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(gostrconv.is_print(65), true)
    testing.equal(gostrconv.is_graphic(65), true)
    let dst = gostrconv.append_int([], 12, 10)
    testing.equal(dst.length(), 2)
    testing.equal(dst[0], 49)
    let dst2 = gostrconv.append_quote([], "hi")
    testing.equal(dst2.length(), 4)
    let cs = gostrconv.parse_complex("1+2i", 64)
    when cs is {
        Result.ok(value: c) => {
            testing.equal(c.real_part, 1.0)
            testing.equal(c.imag_part, 2.0)
        }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let ne = GoStrconvNumError(func: "Atoi", num: "x", err: gostrconv.ERRSYNTAX)
    testing.is_true(gostrconv.num_error_string(ne).length() > 0)
    testing.equal(gostrconv.INTSIZE, 64)
    print("gostrconv ok")
}
