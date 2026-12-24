import errors
import jsonio
import testing
function main() {
    testing.is_true(jsonio.valid("{{\"a\": 1, \"b\": [true, null]}}"))
    testing.is_false(jsonio.valid("{{\"a\": }}"))
    testing.is_false(jsonio.valid(""))
    when jsonio.compact("", " {{ \"a\" : 1 , \"b\" : [ 2 , 3 ] }} ") is {
        Result.ok(value: s) => { testing.equal(s, "{{\"a\":1,\"b\":[2,3]}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(jsonio.compact("", "bogus"), ErrorKind.invalid_data))
    when jsonio.indent("", "{{\"a\":[1,2]}}", "", "  ") is {
        Result.ok(value: s) => {
            let expected = "{{\n  \"a\": [\n    1,\n    2\n  ]\n}}"
            testing.equal(s, expected)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(jsonio.html_escape("<a href=\"x\">&</a>"), "\\u003ca href=\"x\"\\u003e\\u0026\\u003c/a\\u003e")
    let mutable st = jsonio.new_decode_state("{{\"a\": 1, \"b\": \"x\"}}")
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.DELIM_LEFT); testing.equal(t.text, "{{") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.TOKEN_STRING); testing.equal(t.text, "\"a\"") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.TOKEN_NUMBER); testing.equal(t.text, "1") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("jsonio ok")
}
