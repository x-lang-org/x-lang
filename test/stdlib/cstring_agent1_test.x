import bytes
import cstring
import errors
import testing

function main() {
    testing.equal(cstring.strspn("abcde", "abc"), 3)
    testing.equal(cstring.strspn("xyz", "abc"), 0)
    testing.equal(cstring.strcspn("abcde", "de"), 3)
    testing.equal(cstring.strcspn("abc", "xyz"), 3)
    testing.equal(cstring.strncpy("abc", 5), "abc\0\0")
    testing.equal(cstring.strncpy("abcdef", 3), "abc")
    testing.equal(cstring.strndup("abcdef", 3), "abc")
    testing.equal(cstring.strndup("ab", 5), "ab")
    testing.equal(cstring.strnlen("abcdef", 4), 4)
    testing.equal(cstring.strnlen("abc", 40), 3)
    testing.equal(cstring.strncmp("abc", "abd", 2), 0)
    testing.equal(cstring.strncmp("abc", "abd", 3), -1)
    testing.equal(cstring.strncat("ab", "cdef", 2), "abcd")
    let dst = bytes.new()
    bytes.append_byte_times(dst, 0, 10)
    when cstring.strcpy_s(dst, 10, "hello") is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when bytes.get(dst, 5) is {
        Option.some(value: zero) => { testing.equal(zero, 0) }
        Option.none => { testing.fail("missing byte") }
    }
    when cstring.strcpy_s(dst, 3, "hello") is {
        Result.ok(value: n) => { testing.fail("should overflow") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    let src = bytes.from_string("ab")
    let buf = bytes.new()
    bytes.append_byte_times(buf, 0, 5)
    when cstring.memccpy(buf, bytes.from_string("abcde"), 255) is {
        Option.some(value: n) => { testing.fail("should not find stop") }
        Option.none => { testing.equal(bytes.length(buf), 5) }
    }
    when cstring.memccpy(buf, bytes.from_string("abcde"), 'c' as integer) is {
        Option.some(value: n) => { testing.equal(n, 3) }
        Option.none => { testing.fail("expected stop at c") }
    }
    testing.equal(cstring.strerror(errors.kind_code(ErrorKind.not_found)), "not found")
    testing.equal(cstring.strerrorlen_s(errors.kind_code(ErrorKind.permission_denied)), "permission denied".length())
    testing.equal(cstring.strerror_s(errors.kind_code(ErrorKind.not_found), 5), "not ")
    print("cstring ok")
}
