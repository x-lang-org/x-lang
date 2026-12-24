import testx
import errors
import testing

function main() {
    testx.expect_string_starts_with("hello world", "hello")
    testx.expect_string_ends_with("hello world", "world")
    let bad = errors.new(kind: ErrorKind.not_found, message: "missing")
    testx.expect_error(Result.error(problem: bad), ErrorKind.not_found)
    print("testx ok")
}
