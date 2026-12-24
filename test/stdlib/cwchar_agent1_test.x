import bytes
import cstdio
import cwchar
import errors
import testing

function main() {
    testing.equal(cwchar.btowc(bytes.from_string("A")), 65)
    testing.equal(cwchar.btowc(bytes.from_string("\xFF")), cwchar.WEOF)
    testing.equal(cwchar.wctob('A'), 65)
    testing.equal(cwchar.wctob('世'), cwchar.WEOF)
    when cwchar.mbrtowc(bytes.from_string("é"), 0) is {
        Result.ok(value: pair) => {
            let (ch, next) = pair
            testing.equal(ch, 'é')
            testing.equal(next, 2)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(bytes.length(cwchar.wcrtomb('世')), 3)
    when cwchar.mbrtoc16("A") is {
        Result.ok(value: p) => {
            let (unit, used) = p
            testing.equal(unit, 65)
            testing.equal(used, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c16rtomb(65) is {
        Result.ok(value: text) => { testing.equal(text, "A") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c16rtomb(55296) is {
        Result.ok(value: text) => { testing.fail("surrogate") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_data)) }
    }
    when cwchar.mbrtoc8(bytes.from_string("Z")) is {
        Result.ok(value: p) => {
            let (code, next) = p
            testing.equal(code, 90)
            testing.equal(next, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c8rtomb(65) is {
        Result.ok(value: data) => { testing.is_true(errors.is_ok(bytes.to_string(data))) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(cwchar.mbsinit(cwchar.mbstate_zero()))
    testing.equal(cwchar.wcslen("hello"), 5)
    testing.equal(cwchar.wcslen("ab\0cd"), 2)
    testing.equal(cwchar.wcsnlen("hello", 3), 3)
    let buf = bytes.new()
    bytes.append_byte_times(buf, 0, 64)
    when cwchar.wcscpy(buf, "hi") is {
        Result.ok(value: n) => { testing.equal(n, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cwchar.wide_from_bytes(buf), "hi")
    when cwchar.wcsncpy(buf, "hello", 3) is {
        Result.ok(value: n) => { testing.equal(n, 3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(cwchar.wcsncmp("abc", "abd", 2), 0)
    testing.equal(cwchar.wcsncmp("abc", "abd", 3), -1)
    testing.equal(cwchar.wmemcmp([1, 2, 3], [1, 2, 4], 2), 0)
    testing.equal(cwchar.wmemcmp([1, 2, 3], [1, 2, 4], 3), -1)
    testing.equal(cwchar.wcsncat("ab", "cdef", 2), "abcd")
    testing.equal(cwchar.wcsspn("abcde", "abc"), 3)
    testing.equal(cwchar.wcscspn("abcde", "de"), 3)
    when cwchar.wcscpy_s(buf, 2, "hi") is {
        Result.ok(value: n) => { testing.fail("too small") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    let w = cwchar.wctrans("toupper")
    when w is {
        Result.ok(value: d) => { testing.equal(cwchar.towctrans('a', d), 'A') }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let alpha = cwchar.wctype("alpha")
    when alpha is {
        Result.ok(value: desc) => {
            testing.is_true(cwchar.iswctype('x', desc))
            testing.is_false(cwchar.iswctype('1', desc))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let blank = cwchar.wctype("blank")
    when blank is {
        Result.ok(value: bdesc) => { testing.is_true(cwchar.iswctype(' ', bdesc)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.wprintf("%d-%s", [CFormatValue.fmt_int(value: 7), CFormatValue.fmt_text(value: "x")]) is {
        Result.ok(value: text) => { testing.equal(text, "7-x") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.swscanf("12 3.5", "%d %f") is {
        Result.ok(value: v) => {
            testing.equal(v.ints[0], 12)
            testing.close_enough(v.floats[0], 3.5, 0.0001)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("cwchar ok")
}
