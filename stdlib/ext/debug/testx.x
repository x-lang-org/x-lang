// X standard library: extra testing assertions (module testx)
//
// String prefix/suffix assertions and Result error-kind assertions built on
// the core testing module, completing the common std.testing helpers.

module testx

import errors
import strings
import testing

function testx_expect_string_starts_with(text: string, prefix: string) {
    if not strings.starts_with(text, prefix) then {
        testing.fail("expected string to start with the given prefix")
    }
}

function testx_expect_string_ends_with(text: string, suffix: string) {
    if not strings.ends_with(text, suffix) then {
        testing.fail("expected string to end with the given suffix")
    }
}

function testx_expect_error<T>(result: Result<T, Error>, expected_kind: ErrorKind) {
    when result is {
        Result.ok(value: ignored) => {
            testing.fail("expected an error result, got ok")
        }
        Result.error(problem: e) => {
            if errors.kind_code(e.kind) != errors.kind_code(expected_kind) then {
                testing.fail("error kind did not match: " + e.message)
            }
        }
    }
}
