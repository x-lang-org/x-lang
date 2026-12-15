// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests a Go CGI program running under a Go CGI host process.
// Further, the two programs are the same binary, just checking
// their environment to figure out what mode to run in.

// X 0.0.2 — src/net/http/cgi/integration_test.x
module cgi

import bytes
import errors
import fmt
import internal.testenv
import io
import net.http
import net.http.httptest
import net.url
import os
import strings
import testing

// This test is a CGI host (testing host.go) that runs its own binary
// as a child process testing the other half of CGI (child.go).
export function test_hosting_ourselves(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.go" }
    let expected_map: {string: string} = {
        "test": "Hello CGI-in-CGI",
        "param-a": "b",
        "param-foo": "bar",
        "env-GATEWAY_INTERFACE": "CGI/1.1",
        "env-HTTP_HOST": "example.com",
        "env-PATH_INFO": "",
        "env-QUERY_STRING": "foo=bar&a=b",
        "env-REMOTE_ADDR": "1.2.3.4",
        "env-REMOTE_HOST": "1.2.3.4",
        "env-REMOTE_PORT": "1234",
        "env-REQUEST_METHOD": "GET",
        "env-REQUEST_URI": "/test.go?foo=bar&a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-SCRIPT_NAME": "/test.go",
        "env-SERVER_NAME": "example.com",
        "env-SERVER_PORT": "80",
        "env-SERVER_SOFTWARE": "go",
    }
    let mutable replay = run_cgi_test(t, h, "GET /test.go?foo=bar&a=b HTTP/1.0\nHost: example.com\n\n", expected_map)
    {
        let expected = "text/plain; charset=utf-8"
        let got = replay.header().get("Content-Type")
        if got != expected {
            t.errorf("got a Content-Type of %q; expected %q", got, expected)
        }
    }
    {
        let expected = "X-Test-Value"
        let got = replay.header().get("X-Test-Header")
        if got != expected {
            t.errorf("got a X-Test-Header of %q; expected %q", got, expected)
        }
    }
}

struct CustomWriterRecorder {
    w: io::Writer,
    export response_recorder: &httptest::ResponseRecorder,
}

export function (self_recv: CustomWriterRecorder).flush() {
    self_recv.response_recorder.flush()
}

export function (self_recv: CustomWriterRecorder).header() -> http::Header {
    return self_recv.response_recorder.header()
}

export function (self_recv: CustomWriterRecorder).result() -> &http::Response {
    return self_recv.response_recorder.result()
}

export function (self_recv: CustomWriterRecorder).write_header(code: integer) {
    self_recv.response_recorder.write_header(code)
}

export function (self_recv: CustomWriterRecorder).write_string(str: string) -> (integer, Error) {
    return self_recv.response_recorder.write_string(str)
}

export function (r: &CustomWriterRecorder).write(p: [byte]) -> (integer, Error) {
    return r.w.write(p)
}

struct LimitWriter {
    w: io::Writer,
    n: integer,
}

export function (mutable w: &LimitWriter).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if p.length() > w.n {
        p = p[..<w.n]
    }
    if p.length() > 0 {
        (n, err) = w.w.write(p)
        w.n -= n
    }
    if w.n == 0 {
        err = errors::new("past write limit")
    }
    return (n, err)
}

// If there's an error copying the child's output to the parent, test
// that we kill the child.
export function test_kill_child_after_copy_error(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let mutable h = &Handler { path: os::args[0], root: "/test.go" }
    let (req, _) = http::new_request("GET", "http://example.com/test.go?write-forever=1", nil)
    let rec = httptest::new_recorder()
    let mutable out = bytes::Buffer {}
    const WRITE_LEN = 50 << 10
    let rw = &CustomWriterRecorder { w: &LimitWriter { w: &out, n: WRITE_LEN }, response_recorder: rec }
    h.serve_http(rw, req)
    if out.len() != WRITE_LEN or out.bytes()[0] != 'a' {
        t.errorf("unexpected output: %q", out.bytes())
    }
}

// Test that a child handler writing only headers works.
// golang.org/issue/7196
export function test_child_only_headers(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.go" }
    let expected_map: {string: string} = { "_body": "" }
    let mutable replay = run_cgi_test(t, h, "GET /test.go?no-body=1 HTTP/1.0\nHost: example.com\n\n", expected_map)
    {
        let expected = "X-Test-Value"
        let got = replay.header().get("X-Test-Header")
        if got != expected {
            t.errorf("got a X-Test-Header of %q; expected %q", got, expected)
        }
    }
}

// Test that a child handler does not receive a nil Request Body.
// golang.org/issue/39190
export function test_nil_request_body(t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.go" }
    let expected_map: {string: string} = { "nil-request-body": "false" }
    _ = run_cgi_test(t, h, "POST /test.go?nil-request-body=1 HTTP/1.0\nHost: example.com\n\n", expected_map)
    _ = run_cgi_test(t, h, "POST /test.go?nil-request-body=1 HTTP/1.0\nHost: example.com\nContent-Length: 0\n\n", expected_map)
}

export function test_child_content_type(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.go" }
    let tests: [struct { name: string, body: string, want_ct: string }] = [struct { name: string, body: string, want_ct: string } { name: "no body", want_ct: "text/plain; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "html", body: "<html><head><title>test page</title></head><body>This is a body</body></html>", want_ct: "text/html; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "text", body: strings::repeat("gopher", 86), want_ct: "text/plain; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "jpg", body: "\xFF\xD8\xFF" + strings::repeat("B", 1024), want_ct: "image/jpeg" }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let expected_map: {string: string} = { "_body": tt.body }
            let req = fmt::sprintf("GET /test.go?exact-body=%s HTTP/1.0\nHost: example.com\n\n", url::query_escape(tt.body))
            let mutable replay = run_cgi_test(t, h, req, expected_map)
            {
                let got = replay.header().get("Content-Type")
                if got != tt.want_ct {
                    t.errorf("got a Content-Type of %q; expected it to start with %q", got, tt.want_ct)
                }
            }
        })
    }
}

// golang.org/issue/7198
export function test500_with_no_headers(t: &testing::T) {
    want500_test(t, "/immediate-disconnect")
}

export function test500_with_no_content_type(t: &testing::T) {
    want500_test(t, "/no-content-type")
}

export function test500_with_empty_headers(t: &testing::T) {
    want500_test(t, "/empty-headers")
}

function want500_test(mutable t: &testing::T, path: string) {
    let h = &Handler { path: os::args[0], root: "/test.go" }
    let expected_map: {string: string} = { "_body": "" }
    let replay = run_cgi_test(t, h, "GET " + path + " HTTP/1.0\nHost: example.com\n\n", expected_map)
    if replay.code != 500 {
        t.errorf("Got code %d; want 500", replay.code)
    }
}
