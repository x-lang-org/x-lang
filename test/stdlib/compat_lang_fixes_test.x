import bytes
import cmp
import cstdlib
import cthreads
import cwchar
import doccomment
import error3x
import errors
import fenv
import hashif
import jsonio
import limits
import os
import ptrx
import testing
import testing_ext
import time

function byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: v) => { return v }
        Option.none => {
            testing.fail("missing byte")
            return -1
        }
    }
}

function zeros(count: integer) -> Bytes {
    let data = bytes.new()
    bytes.append_byte_times(data, 0, count)
    return data
}

function expect_next(mutable st: JsonDecodeState, kind: integer, text: string) -> JsonDecodeState {
    when jsonio.next_token(st) is {
        Result.ok(value: token) => {
            testing.equal(token.kind, kind)
            testing.equal(token.text, text)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    return st
}

function main() {
    // limits: 64-bit long/ulong bounds and consistent unsigned sentinel.
    testing.equal(limits.LONG_MAX, 9223372036854775807)
    testing.equal(limits.LONG_MIN, -9223372036854775807 - 1)
    testing.equal(limits.ULONG_MAX, -1)
    testing.equal(limits.LONG_WIDTH, 64)
    testing.equal(limits.ULONG_WIDTH, 64)
    testing.equal(limits.LONG_MAX, limits.INT64_MAX)
    testing.equal(limits.LONG_MIN, limits.INT64_MIN)
    testing.equal(limits.ULONG_MAX, limits.UINT64_MAX)

    // cmp: NaN total order matches the documented Go-style contract.
    let nan = 0.0 / 0.0
    let inf = 1.0 / 0.0
    testing.equal(cmp.compare(nan, 0.0), 1)
    testing.equal(cmp.compare(0.0, nan), -1)
    testing.equal(cmp.compare(nan, nan), 0)
    testing.equal(cmp.compare(nan, inf), 1)
    testing.equal(cmp.compare(inf, nan), -1)

    // fenv: ALL_EXCEPT is exactly the five named exception flags.
    testing.equal(fenv.ALL_EXCEPT, 61)
    testing.equal(fenv.INVALID | fenv.DIVBYZERO | fenv.OVERFLOW | fenv.UNDERFLOW | fenv.INEXACT, 61)

    // cstdlib getenv_s: required length semantics encoded in error code.
    let env_name = "X_STDLIB_COMPAT_FIX_GETENV"
    let _ = os.remove_environment(env_name)
    when os.set_environment(env_name, "abc") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.getenv_s(3, env_name) is {
        Result.ok(value: _) => { testing.fail("buffer of size 3 must be too small for abc+NUL") }
        Result.error(problem: e) => {
            testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range))
            testing.equal(e.code, 4)
        }
    }
    when cstdlib.getenv_s(0, env_name) is {
        Result.ok(value: _) => { testing.fail("zero buffer must report required length") }
        Result.error(problem: e) => {
            testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range))
            testing.equal(e.code, 4)
        }
    }
    when cstdlib.getenv_s(4, env_name) is {
        Result.ok(value: text) => { testing.equal(text, "abc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.getenv_s(5, env_name) is {
        Result.ok(value: text) => { testing.equal(text, "abc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdlib.getenv_s(0, "X_STDLIB_COMPAT_FIX_MISSING_ENV") is {
        Result.ok(value: text) => { testing.equal(text, "") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = os.remove_environment(env_name)

    // cwchar: UTF-16 capacity counts code units, not Unicode scalars.
    let buf2 = zeros(4)
    when cwchar.wcscpy_s(buf2, 2, "\U0001F600") is {
        Result.ok(value: _) => { testing.fail("emoji needs two UTF-16 units plus NUL") }
        Result.error(problem: e) => {
            testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range))
        }
    }
    let buf3 = zeros(6)
    when cwchar.wcscpy_s(buf3, 3, "\U0001F600") is {
        Result.ok(value: n) => { testing.equal(n, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cwchar.wide_from_bytes(buf3), "\U0001F600")
    when cwchar.wcscpy(buf3, "\U0001F600") is {
        Result.ok(value: n) => { testing.equal(n, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let buf4 = zeros(8)
    when cwchar.wcsncpy_s(buf4, 4, "\U0001F600", 1) is {
        Result.ok(value: _) => { testing.fail("count 1 is smaller than two UTF-16 units") }
        Result.error(problem: e) => {
            testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range))
        }
    }
    when cwchar.wcsncpy_s(buf4, 4, "\U0001F600", 2) is {
        Result.ok(value: n) => { testing.equal(n, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cwchar.wide_from_bytes(buf4), "\U0001F600")
    when cwchar.mbrtoc16("\U0001F600") is {
        Result.ok(value: pair) => {
            let (unit, used) = pair
            testing.equal(unit, 0xD83D)
            testing.equal(used, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c16rtomb_pair(0xD83D, 0xDE00) is {
        Result.ok(value: text) => { testing.equal(text, "\U0001F600") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // cthreads thrd_sleep: fractional seconds are not truncated away.
    let start = time.monotonic()
    testing.equal(cthreads.thrd_sleep(0.05, 0), 0)
    let elapsed_ns = time.since(start).nanoseconds
    testing.is_true(elapsed_ns >= 20000000, "fractional thrd_sleep should sleep at least 20ms")

    // doccomment: repeated '#' headings and no spurious slash before '#'.
    let doc = doccomment.parse("## Subheading\n\nbody text\n")
    testing.equal(doc.headings.length(), 1)
    testing.equal(doc.headings[0].text, "Subheading")
    let link = DocLinkNode(text: "Sqrt", import_path: "math", recv: "", name: "Sqrt")
    testing.equal(doccomment.doc_link_default_url(link, "/pkg/"), "/pkg/math#Sqrt")
    let pkg_link = DocLinkNode(text: "math", import_path: "math", recv: "", name: "")
    testing.equal(doccomment.doc_link_default_url(pkg_link, "/pkg/"), "/pkg/math")

    // error3x: provide/is/downcast share one consistent type-name match.
    let err = errors.new(kind: ErrorKind.invalid_input, message: "MyType")
    testing.is_true(error3x.is(err, "MyType"))
    testing.is_false(error3x.is(err, "OtherType"))
    when error3x.downcast_ref(err, "MyType") is {
        Option.some(value: got) => { testing.equal(got.message, "MyType") }
        Option.none => { testing.fail("matching downcast_ref returned none") }
    }
    when error3x.downcast_ref(err, "OtherType") is {
        Option.some(value: _) => { testing.fail("mismatching downcast_ref returned some") }
        Option.none => { }
    }
    let req = error3x.request_new("MyType")
    error3x.provide(err, req)
    when error3x.request_ref(req, "MyType") is {
        Option.some(value: value) => { testing.equal(value, "MyType") }
        Option.none => { testing.fail("provide did not fill matching request") }
    }

    // ptrx: negative element positions normalize alignment remainder.
    let neg1 = ptrx.new([1, 2], -1)
    testing.equal(ptrx.align_offset(neg1, 16), 8)
    let neg2 = ptrx.new([1, 2], -2)
    testing.equal(ptrx.align_offset(neg2, 16), 0)
    testing.equal(ptrx.align_offset(neg1, 8), 0)
    testing.equal(ptrx.align_offset(neg1, 3), 2)

    // testing_ext: unordered examples compare output line multisets.
    let unordered_example = testing_ext.internal_example("u", function () { }, "a\nb", true)
    testing.is_true(testing_ext.run_examples([unordered_example], "b\na"))
    testing.is_false(testing_ext.run_examples([unordered_example], "a\nc"))
    testing.is_false(testing_ext.run_examples([unordered_example], "a\nb\nc"))
    let dup_example = testing_ext.internal_example("d", function () { }, "a\na", true)
    testing.is_true(testing_ext.run_examples([dup_example], "a\na"))
    testing.is_false(testing_ext.run_examples([dup_example], "a\nb"))

    // hashif: custom size uses low bytes; XOF reads advance read_pos.
    let full = hashif.hash_sum(hashif.new_hash())
    let mutable hs4 = hashif.new_hash()
    hs4.size = 4
    let low4 = hashif.hash_sum(hs4)
    testing.equal(low4.length(), 4)
    testing.equal(byte_at(low4, 0), byte_at(full, 0))
    testing.equal(byte_at(low4, 1), byte_at(full, 1))
    testing.equal(byte_at(low4, 2), byte_at(full, 2))
    testing.equal(byte_at(low4, 3), byte_at(full, 3))
    let mutable xof = hashif.new_xof()
    let out1 = zeros(4)
    when hashif.xof_read(xof, out1) is {
        Result.ok(value: n) => { testing.equal(n, 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(byte_at(out1, 0), 0x25)
    testing.equal(byte_at(out1, 1), 0x23)
    testing.equal(byte_at(out1, 2), 0x22)
    testing.equal(byte_at(out1, 3), 0x84)
    let out2 = zeros(4)
    when hashif.xof_read(xof, out2) is {
        Result.ok(value: n) => { testing.equal(n, 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(byte_at(out2, 0), 0xe4)
    testing.equal(byte_at(out2, 1), 0x9c)
    testing.equal(byte_at(out2, 2), 0xf2)
    testing.equal(byte_at(out2, 3), 0xcb)
    testing.equal(xof.read_pos, 8)

    // jsonio: dst is retained, separators are skipped, numbers/keywords strict,
    // and unquote supports full \uXXXX + surrogate pairs.
    when jsonio.compact("P", " {{ \"a\" : 1 }} ") is {
        Result.ok(value: s) => { testing.equal(s, "P{{\"a\":1}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.indent("D", "{{\"a\":1}}", "", "  ") is {
        Result.ok(value: s) => { testing.equal(s, "D{{\n  \"a\": 1\n}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable st = jsonio.new_decode_state("{{\"a\": 1, \"b\": [true,false]}}")
    st = expect_next(st, jsonio.DELIM_LEFT, "{{")
    st = expect_next(st, jsonio.TOKEN_STRING, "\"a\"")
    st = expect_next(st, jsonio.TOKEN_NUMBER, "1")
    st = expect_next(st, jsonio.TOKEN_STRING, "\"b\"")
    st = expect_next(st, jsonio.DELIM_LEFT, "[")
    st = expect_next(st, jsonio.TOKEN_BOOL, "true")
    st = expect_next(st, jsonio.TOKEN_BOOL, "false")
    st = expect_next(st, jsonio.DELIM_RIGHT, "]")
    st = expect_next(st, jsonio.DELIM_RIGHT, "}}")
    testing.is_true(errors.is_kind(jsonio.next_token(jsonio.new_decode_state("1.")), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(jsonio.next_token(jsonio.new_decode_state("1e+")), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(jsonio.next_token(jsonio.new_decode_state("01")), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(jsonio.next_token(jsonio.new_decode_state("truex")), ErrorKind.invalid_data))
    when jsonio.next_token(jsonio.new_decode_state("-12.5e+3")) is {
        Result.ok(value: token) => {
            testing.equal(token.kind, jsonio.TOKEN_NUMBER)
            testing.equal(token.text, "-12.5e+3")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.unquote_string("\"a\\u0041\"") is {
        Result.ok(value: s) => { testing.equal(s, "aA") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.unquote_string("\"\\u4e2d\"") is {
        Result.ok(value: s) => { testing.equal(s, "中") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.unquote_string("\"\\uD83D\\uDE00\"") is {
        Result.ok(value: s) => { testing.equal(s, "\U0001F600") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.unquote_string("\"\\b\\f\"") is {
        Result.ok(value: s) => {
            testing.equal(s.length(), 2)
            testing.equal(s[0] as integer, 8)
            testing.equal(s[1] as integer, 12)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(jsonio.unquote_string("\"\\x\""), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(jsonio.unquote_string("\"\\uD800\""), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(jsonio.unquote_string("\"\\uD83D\\u0041\""), ErrorKind.invalid_input))
    print("compat_lang_fixes ok")
}
