import cstdio
import errors
import testing

function expect_printf(format_text: string, args: [CFormatValue], expected: string) {
    when cstdio.printf(format_text, args) is {
        Result.ok(value: text) => { testing.equal(text, expected) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    expect_printf("%d", [CFormatValue.fmt_int(value: -42)], "-42")
    expect_printf("%+d", [CFormatValue.fmt_int(value: 7)], "+7")
    expect_printf("% d", [CFormatValue.fmt_int(value: 7)], " 7")
    expect_printf("%05d", [CFormatValue.fmt_int(value: 42)], "00042")
    expect_printf("%-5d|", [CFormatValue.fmt_int(value: 42)], "42   |")
    expect_printf("%#x", [CFormatValue.fmt_int(value: 255)], "0xff")
    expect_printf("%#X", [CFormatValue.fmt_int(value: 255)], "0XFF")
    expect_printf("%#o", [CFormatValue.fmt_int(value: 8)], "010")
    expect_printf("%.4x", [CFormatValue.fmt_int(value: 10)], "000a")
    expect_printf("%u", [CFormatValue.fmt_int(value: 0)], "0")
    expect_printf("%u", [CFormatValue.fmt_int(value: -1)], "18446744073709551615")
    expect_printf("%llu", [CFormatValue.fmt_int(value: -2)], "18446744073709551614")
    expect_printf("%lld", [CFormatValue.fmt_int(value: -9223372036854775807)], "-9223372036854775807")
    expect_printf("%d %d %s %c", [CFormatValue.fmt_int(value: 1), CFormatValue.fmt_int(value: 2), CFormatValue.fmt_text(value: "hi"), CFormatValue.fmt_char(value: 'Z')], "1 2 hi Z")
    expect_printf("%.3s", [CFormatValue.fmt_text(value: "abcdef")], "abc")
    expect_printf("%8.3s|", [CFormatValue.fmt_text(value: "abcdef")], "     abc|")
    expect_printf("%*d", [CFormatValue.fmt_int(value: 5), CFormatValue.fmt_int(value: 9)], "    9")
    expect_printf("%.*f", [CFormatValue.fmt_int(value: 2), CFormatValue.fmt_float(value: 3.14159)], "3.14")
    expect_printf("%f", [CFormatValue.fmt_float(value: 1.5)], "1.500000")
    expect_printf("%e", [CFormatValue.fmt_float(value: 1234.5)], "1.234500e+03")
    expect_printf("%E", [CFormatValue.fmt_float(value: 1234.5)], "1.234500E+03")
    expect_printf("%g", [CFormatValue.fmt_float(value: 0.0001)], "0.0001")
    expect_printf("%g", [CFormatValue.fmt_float(value: 1234567.0)], "1.23457e+06")
    expect_printf("%.3g", [CFormatValue.fmt_float(value: 100.0)], "100")
    expect_printf("%a", [CFormatValue.fmt_float(value: 1.5)], "0x1.8p+0")
    expect_printf("%#a", [CFormatValue.fmt_float(value: 1.5)], "0x1.8000000000000p+0")
    expect_printf("%p", [CFormatValue.fmt_int(value: 16)], "0x10")
    expect_printf("%p", [CFormatValue.fmt_int(value: 0)], "(nil)")
    expect_printf("%+f %f", [CFormatValue.fmt_float(value: 1.0), CFormatValue.fmt_float(value: -1.0)], "+1.000000 -1.000000")
    expect_printf("100%%", [], "100%")
    when cstdio.snprintf(5, "%d", [CFormatValue.fmt_int(value: 1234567)]) is {
        Result.ok(value: text) => { testing.equal(text, "12345") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdio.sscanf("42 3.5 hello", "%d %f %s") is {
        Result.ok(value: v) => {
            testing.equal(v.ints[0], 42)
            testing.close_enough(v.floats[0], 3.5, 0.0001)
            testing.equal(v.texts[0], "hello")
            testing.equal(v.consumed, 12)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdio.sscanf("0x1f -17 abc", "%i %d %*s") is {
        Result.ok(value: v) => {
            testing.equal(v.ints[0], 31)
            testing.equal(v.ints[1], -17)
            testing.equal(v.texts.length(), 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdio.sscanf("abcdef", "%3c") is {
        Result.ok(value: v) => {
            testing.equal(v.texts[0], "abc")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("cstdio ok")
}
