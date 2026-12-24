import bytes
import httptest
import testing

function main() {
    let mutable rec = httptest.new_recorder()
    testing.equal(rec.code, 200, "recorder default code")
    testing.is_false(rec.flushed, "recorder not flushed")
    when httptest.recorder_write_string(rec, "hello ") is {
        Result.ok(value: n) => { testing.equal(n, 6, "write string count") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when httptest.recorder_write(rec, bytes.from_string("world")) is {
        Result.ok(value: n) => { testing.equal(n, 5, "write count") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    httptest.recorder_flush(rec)
    testing.is_true(rec.flushed, "recorder flushed")
    httptest.recorder_write_header(rec, 404)
    testing.equal(rec.code, 200, "superfluous write header ignored after body")
    let result = httptest.recorder_result(rec)
    testing.equal(result.status_code, 200, "result status")
    testing.equal(result.reason, "OK", "result reason")
    when bytes.to_string(result.body) is {
        Result.ok(value: text) => { testing.equal(text, "hello world", "result body") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable rec2 = httptest.new_recorder()
    httptest.recorder_write_header(rec2, 204)
    testing.equal(rec2.code, 204, "explicit status")
    testing.is_true(rec2.wrote_header, "wrote header flag")
    when httptest.new_request("POST", "https://example.com/a/b?x=1", bytes.from_string("data")) is {
        Result.ok(value: req) => {
            testing.equal(req.method, "POST", "new request method")
            testing.equal(req.url.host, "example.com", "new request host")
            testing.equal(req.url.path, "/a/b", "new request path")
            testing.equal(req.url.query, "x=1", "new request query")
            when bytes.to_string(req.body) is {
                Result.ok(value: body) => { testing.equal(body, "data", "new request body") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("httptest ok")
}
