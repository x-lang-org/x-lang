import errors
import jsoncore
import testing
function main() {
    testing.equal(jsoncore.escape_for_html("<a>&</a>"), "\\u003ca\\u003e\\u0026\\u003c/a\\u003e")
    testing.equal(jsoncore.quote("a\"b\n"), "\"a\\\"b\\n\"")
    when jsoncore.unquote("\"a\\\"b\\n\\u0041\"") is {
        Result.ok(value: s) => { testing.equal(s, "a\"b\nA") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(jsoncore.unquote("bad"), ErrorKind.invalid_input))
    let e = JsonSyntaxErrorInfo(offset: 3, message: "x")
    testing.equal(jsoncore.syntax_error_string(e), "invalid character x at offset 3")
    testing.equal(jsoncore.unsupported_type_error_string(JsonUnsupportedTypeErrorInfo(type_name: "int")), "json: unsupported type: int")
    testing.equal(jsoncore.marshal_bool(true), "true")
    testing.equal(jsoncore.marshal_int(42), "42")
    // Regression: a trailing backslash before the closing quote is not a
    // valid JSON string body.
    let mutable trailing = new_string_builder()
    trailing.append_char('"')
    trailing.append_char('\\')
    trailing.append_char('"')
    testing.is_true(errors.is_kind(jsoncore.unquote(trailing.to_string()), ErrorKind.invalid_input))
    let mutable trailing_ab = new_string_builder()
    trailing_ab.append_char('"')
    trailing_ab.append_char('a')
    trailing_ab.append_char('\\')
    trailing_ab.append_char('"')
    testing.is_true(errors.is_kind(jsoncore.unquote(trailing_ab.to_string()), ErrorKind.invalid_input))
    print("jsoncore ok")
}
