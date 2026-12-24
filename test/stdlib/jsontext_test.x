import errors
import jsonio
import jsontext
import testing
function main() {
    testing.equal(jsontext.kind_string(JSONTEXT_KIND_BEGIN_OBJECT), "BeginObject")
    testing.is_true(jsontext.kind_valid(JSONTEXT_KIND_STRING))
    testing.is_false(jsontext.kind_valid(JSONTEXT_KIND_INVALID))
    testing.is_true(jsontext.kind_is_scalar(JSONTEXT_KIND_NUMBER))
    let opts = jsontext.options()
    let opts2 = jsontext.with_indent(opts, "  ")
    testing.equal(opts2.indent, "  ")
    let opts3 = jsontext.allow_duplicate_names(opts2)
    testing.is_true(jsontext.has_option(opts3, "AllowDuplicateNames"))
    testing.is_false(jsontext.has_option(opts, "AllowDuplicateNames"))
    let tok = JsonTextToken(kind: JSONTEXT_KIND_NUMBER, text: "42")
    when jsontext.token_int(tok) is {
        Result.ok(value: v) => { testing.equal(v, 42) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let btok = JsonTextToken(kind: JSONTEXT_KIND_TRUE, text: "true")
    when jsontext.token_bool(btok) is {
        Result.ok(value: v) => { testing.is_true(v) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let stok = JsonTextToken(kind: JSONTEXT_KIND_STRING, text: "\"a\\nb\"")
    when jsontext.token_string(stok) is {
        Result.ok(value: v) => { testing.equal(v, "a\nb") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let p = jsontext.pointer_from_string("/a~1b/0")
    when p is {
        Result.ok(value: ptr) => {
            testing.equal(ptr.tokens.length(), 2)
            testing.equal(ptr.tokens[0], "a/b")
            testing.equal(ptr.tokens[1], "0")
            let ps = jsontext.pointer_string(ptr)
            print("PS=[" + ps + "]")
            testing.equal(ps, "/a~1b/0")
            testing.is_true(jsontext.pointer_is_valid(ptr))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable st = jsonio.new_decode_state("{{\"a\": [1, true]}}")
    when jsontext.decode_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, JSONTEXT_KIND_BEGIN_OBJECT) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let v = jsontext.value(" [1, 2, 3] ")
    when v is {
        Result.ok(value: val) => {
            testing.equal(val.kind, JSONTEXT_KIND_BEGIN_ARRAY)
            when jsontext.value_compact(val) is {
                Result.ok(value: s) => { testing.equal(s, "[1,2,3]") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty_ptr = jsontext.pointer_new()
    testing.is_true(jsontext.pointer_is_valid(empty_ptr))
    when jsontext.pointer_from_string("/a~2b") is {
        Result.error(problem: e) => { testing.is_true(errors.is_kind(jsontext.pointer_from_string("/a~2b"), ErrorKind.invalid_input)) }
        Result.ok(value: ptr) => { testing.fail("invalid pointer escape was accepted") }
    }
    let bad_ptr = JsonTextPointer(tokens: ["\uFFFD"])
    testing.is_false(jsontext.pointer_is_valid(bad_ptr))
    print("jsontext ok")
}
