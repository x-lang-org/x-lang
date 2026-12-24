import errors
import mime
import testing

function main() {
    let parsed = mime.parse_media_type("Text/HTML; charset=utf-8; boundary=\"abc def\"")
    when parsed is {
        Result.ok(value: mt) => {
            testing.equal(mt.type_text, "text")
            testing.equal(mt.subtype, "html")
            testing.equal(mt.params.length(), 2)
            testing.equal(mt.params[0][0], "charset")
            testing.equal(mt.params[0][1], "utf-8")
            testing.equal(mt.params[1][0], "boundary")
            testing.equal(mt.params[1][1], "abc def")
        }
        Result.error(problem: e) => { testing.fail("parse failed: " + e.message) }
    }
    let bad = mime.parse_media_type("not-a-media-type")
    when bad is {
        Result.ok(value: mt) => { testing.fail("expected parse failure") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    let formatted = mime.format_media_type("text/plain", [["charset", "utf-8"]])
    when formatted is {
        Result.ok(value: text) => { testing.equal(text, "text/plain; charset=utf-8") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(mime.type_by_extension(".png"), "image/png")
    testing.equal(mime.type_by_extension(".json"), "application/json")
    testing.equal(mime.type_by_extension(".unknown"), "application/octet-stream")
    let decoded = mime.decode_word("=?utf-8?B?aGVsbG8=?=")
    when decoded is {
        Result.ok(value: text) => { testing.equal(text, "hello") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let quoted = mime.decode_word("=?utf-8?Q?hello_world=21?=")
    when quoted is {
        Result.ok(value: text) => { testing.equal(text, "hello world!") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let tricky = "a \"quoted\" \\ path"
    let tricky_formatted = mime.format_media_type("text/plain", [["name", tricky]])
    when tricky_formatted is {
        Result.ok(value: text) => {
            let reparsed = mime.parse_media_type(text)
            when reparsed is {
                Result.ok(value: mt) => {
                    testing.equal(mt.params.length(), 1)
                    testing.equal(mt.params[0][1], tricky)
                }
                Result.error(problem: e) => { testing.fail("parse failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let escaped = mime.parse_media_type("text/plain; x=\"a\\\\b\\\"c\"")
    when escaped is {
        Result.ok(value: mt) => { testing.equal(mt.params[0][1], "a\\b\"c") }
        Result.error(problem: e) => { testing.fail("parse failed: " + e.message) }
    }
    write_string("mime_test ok\n")
}
