// X standard library: HTTP test helpers (module httptest)
//
// Implements ResponseRecorder (Header/Write/WriteHeader/WriteString/Flush/
// Result) and NewRequest for building http requests, mirroring the core
// recorder behavior of Go's net/http/httptest package.

module httptest

import bytes
import errors
import http

constant HTTPTEST_DEFAULT_REMOTE_ADDR = "127.0.0.1:1234"

record HttptestResponseRecorder {
    code: integer,
    headers: HttpHeaders,
    body: Bytes,
    wrote_header: boolean,
    flushed: boolean,
    header_calls: integer,
}

function httptest_new_recorder() -> HttptestResponseRecorder {
    return HttptestResponseRecorder(code: 200, headers: http.headers(), body: bytes.new(), wrote_header: false, flushed: false, header_calls: 0)
}

function httptest_recorder_header(mutable rec: HttptestResponseRecorder) -> HttpHeaders {
    rec.header_calls += 1
    return rec.headers
}

function httptest_recorder_write_header(mutable rec: HttptestResponseRecorder, code: integer) {
    if rec.wrote_header then { return }
    rec.code = code
    rec.wrote_header = true
}

function httptest_recorder_write(mutable rec: HttptestResponseRecorder, data: Bytes) -> Result<integer, Error> {
    if not rec.wrote_header then {
        httptest_recorder_write_header(rec, 200)
    }
    bytes.append_bytes(rec.body, data)
    return Result.ok(value: bytes.length(data))
}

function httptest_recorder_write_string(mutable rec: HttptestResponseRecorder, text: string) -> Result<integer, Error> {
    if not rec.wrote_header then {
        httptest_recorder_write_header(rec, 200)
    }
    bytes.append_string(rec.body, text)
    return Result.ok(value: text.length())
}

function httptest_recorder_flush(mutable rec: HttptestResponseRecorder) {
    if not rec.wrote_header then {
        httptest_recorder_write_header(rec, 200)
    }
    rec.flushed = true
}

function httptest_recorder_result(rec: HttptestResponseRecorder) -> HttpResponse {
    return HttpResponse(status_code: rec.code, reason: http.reason_phrase(rec.code), headers: rec.headers, body: rec.body)
}

function httptest_new_request(method: string, target: string, body: Bytes) -> Result<HttpRequest, Error> {
    let parsed = http.parse_url(target)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: url) => {
            return Result.ok(value: HttpRequest(method: method, url: url, headers: http.headers(), body: body))
        }
    }
}
