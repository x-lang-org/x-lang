import testing
import zighttpapi
import zigjsonapi
import bytes
function main() {
    testing.is_true(zighttpapi.method_safe("GET"))
    testing.is_false(zighttpapi.method_request_has_body("GET"))
    testing.is_true(zighttpapi.method_request_has_body("POST"))
    testing.equal(zighttpapi.status_class(404), 4)
    testing.equal(zighttpapi.content_encoding_from_string("GZIP"), 1)
    let chunk = zighttpapi.encode_chunked(bytes.from_string("hi"))
    let text = bytes.to_string(chunk)
    when text is {
        Result.ok(value: s) => { testing.equal(s, "2\r\nhi\r\n") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let end = bytes.to_string(zighttpapi.end_chunked())
    when end is {
        Result.ok(value: s) => { testing.equal(s, "0\r\n\r\n") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    testing.equal(zighttpapi.basic_auth_value("u", "p"), "Basic dTpw")
    testing.equal(zighttpapi.redirect_subtract_one(2), 1)
    testing.equal(zigjsonapi.line_at("a\nb", 2), 2)
    testing.equal(zigjsonapi.column_at("a\nb", 2), 1)
    testing.equal(zigjsonapi.byte_offset("a\nb", 2, 1), 2)
    testing.equal(zigjsonapi.quote("x"), "\"x\"")
    testing.is_true(zighttpapi.is_eliding("HEAD"))
    testing.is_false(zighttpapi.is_eliding("GET"))
    let proxies = zighttpapi.init_default_proxies()
    testing.is_true(proxies.length() >= 0)
    let chunked = zighttpapi.chunked_send_file("test/stdlib/ziggenerated_test.x", 5)
    when chunked is {
        Result.ok(value: data) => { testing.is_true(bytes.length(data) > 5) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let content = zighttpapi.content_length_send_file("test/stdlib/ziggenerated_test.x", 5)
    when content is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 5) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let elided = zighttpapi.eliding_send_file("test/stdlib/ziggenerated_test.x", 5)
    when elided is {
        Result.ok(value: count) => { testing.equal(count, 5) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let none_body = zighttpapi.none_send_file("test/stdlib/ziggenerated_test.x", 3)
    when none_body is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 3) }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    let response = HttpResponse(status_code: 200, reason: "OK", headers: HttpHeaders(items: []), body: bytes.from_string(""))
    let err = zighttpapi.body_err(response)
    when err is {
        Option.some(value: e) => { testing.is_true(false) }
        Option.none => { }
    }
    print("zighttpapi probe ok")
}
