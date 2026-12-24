import zigsrc
import testing
import hex
import strings

function main() {
    testing.is_true(zigsrc.is_valid_id("hello_world"))
    testing.is_true(zigsrc.is_valid_id("_x1"))
    testing.is_false(zigsrc.is_valid_id("1abc"))
    testing.is_false(zigsrc.is_valid_id("hello world"))
    testing.is_false(zigsrc.is_valid_id("const"))
    testing.is_false(zigsrc.is_valid_id("u8"))
    testing.is_false(zigsrc.is_valid_id(""))
    testing.is_true(zigsrc.is_underscore("_"))
    testing.is_false(zigsrc.is_underscore("__"))
    testing.is_true(zigsrc.is_primitive("void"))
    testing.is_true(zigsrc.is_primitive("i7"))
    testing.is_true(zigsrc.is_primitive("u65535"))
    testing.is_false(zigsrc.is_primitive("u65536"))
    testing.is_false(zigsrc.is_primitive("i-1"))
    testing.is_false(zigsrc.is_primitive("alpha"))
    testing.is_true(zigsrc.is_up_dir(".."))
    testing.is_true(zigsrc.is_up_dir("../x"))
    testing.is_false(zigsrc.is_up_dir("a/.."))

    testing.equal(zigsrc.escape_char('\n'), "\\n")
    testing.equal(zigsrc.escape_char('\t'), "\\t")
    testing.equal(zigsrc.escape_char('\\'), "\\\\")
    testing.equal(zigsrc.escape_char('a'), "a")
    testing.equal(zigsrc.string_escape("a\nb"), "a\\nb")

    when zigsrc.parse_char_literal("'a'") is {
        Result.ok(value: ch) => { testing.is_true(ch == 'a') }
        Result.error(problem: e) => { testing.fail("char literal parse failed: " + e.message) }
    }
    when zigsrc.parse_char_literal("'\\n'") is {
        Result.ok(value: ch) => { testing.equal(ch as integer, 10) }
        Result.error(problem: e) => { testing.fail("escape char parse failed: " + e.message) }
    }
    when zigsrc.parse_char_literal("'\\x41'") is {
        Result.ok(value: ch) => { testing.equal(ch as integer, 65) }
        Result.error(problem: e) => { testing.fail("hex char parse failed: " + e.message) }
    }
    when zigsrc.parse_char_literal("'ab'") is {
        Result.ok(value: ignored) => { testing.fail("multi-char literal accepted") }
        Result.error(problem: ignored) => { }
    }
    when zigsrc.parse_string_literal("\"hi\\n\"") is {
        Result.ok(value: text) => { testing.equal(text, "hi\n") }
        Result.error(problem: e) => { testing.fail("string literal parse failed: " + e.message) }
    }

    when zigsrc.parse_number_literal("1_000_000") is {
        Result.ok(value: v) => { testing.equal(v, 1000000) }
        Result.error(problem: e) => { testing.fail("decimal literal parse failed: " + e.message) }
    }
    when zigsrc.parse_number_literal("0xff") is {
        Result.ok(value: v) => { testing.equal(v, 255) }
        Result.error(problem: e) => { testing.fail("hex literal parse failed: " + e.message) }
    }
    when zigsrc.parse_number_literal("0b1010") is {
        Result.ok(value: v) => { testing.equal(v, 10) }
        Result.error(problem: e) => { testing.fail("binary literal parse failed: " + e.message) }
    }
    when zigsrc.parse_number_literal("0o17") is {
        Result.ok(value: v) => { testing.equal(v, 15) }
        Result.error(problem: e) => { testing.fail("octal literal parse failed: " + e.message) }
    }
    when zigsrc.parse_float_literal("1_2.5") is {
        Result.ok(value: v) => { testing.is_true(v > 12.4 and v < 12.6) }
        Result.error(problem: e) => { testing.fail("float literal parse failed: " + e.message) }
    }

    let (line, column) = zigsrc.find_line_column("one\ntwo\nthree", 8)
    testing.equal(line, 3)
    testing.equal(column, 1)
    testing.equal(zigsrc.line_delta("one\ntwo\nthree", 0, 10), 2)

    let build = zigsrc.build_id_parse("0123456789abcdef0123456789abcdef01234567")
    when build is {
        Result.ok(value: id) => {
            testing.equal(zigsrc.build_id_format(id), "0123456789abcdef0123456789abcdef01234567")
            testing.is_true(zigsrc.build_id_eql(id, id))
        }
        Result.error(problem: e) => { testing.fail("build id parse failed: " + e.message) }
    }
    when zigsrc.build_id_parse("abcd") is {
        Result.ok(value: ignored) => { testing.fail("short build id accepted") }
        Result.error(problem: ignored) => { }
    }

    let parsed = zigsrc.semver_parse("1.2.3-beta.2+build5")
    when parsed is {
        Result.ok(value: v) => {
            testing.equal(v.major, 1)
            testing.equal(v.minor, 2)
            testing.equal(v.patch, 3)
            testing.equal(v.prerelease, "beta.2")
            testing.equal(v.build, "build5")
            testing.equal(zigsrc.semver_format(v), "1.2.3-beta.2+build5")
        }
        Result.error(problem: e) => { testing.fail("semver parse failed: " + e.message) }
    }
    when zigsrc.semver_parse("bad") is {
        Result.ok(value: ignored) => { testing.fail("bad semver accepted") }
        Result.error(problem: ignored) => { }
    }
    when zigsrc.semver_parse("1.2.3") is {
        Result.ok(value: a) => {
            when zigsrc.semver_parse("1.2.4") is {
                Result.ok(value: b) => {
                    testing.equal(zigsrc.semver_order(a, b), -1)
                    testing.equal(zigsrc.semver_order(b, a), 1)
                    testing.equal(zigsrc.semver_order(a, a), 0)
                    let range = SemVerRange(minimum: a, maximum: b, has_minimum: true, has_maximum: true)
                    testing.is_true(zigsrc.semver_range_includes_version(range, a))
                    testing.is_true(zigsrc.semver_range_includes_version(range, b))
                    testing.is_true(zigsrc.semver_range_is_at_least(range, b))
                }
                Result.error(problem: e) => { testing.fail("semver parse failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("semver parse failed: " + e.message) }
    }
    print("zigsrc ok")
}
