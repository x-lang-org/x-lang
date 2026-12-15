// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests for package cgi

// X 0.0.2 — src/net/http/cgi/host_test.x
module cgi

import bufio
import fmt
import internal.testenv
import io
import net
import net.http
import net.http.httptest
import os
import path.filepath
import regexp
import runtime
import slices
import strings
import testing
import time

// test_main executes the test binary as the cgi server if
// SERVER_SOFTWARE is set, and runs the tests otherwise.
export function test_main(mutable m: &testing::M) {
    if os::getenv("SERVER_SOFTWARE") != "" {
        cgi_main()
        os::exit(0)
    }
    os::exit(m.run())
}

function new_request(httpreq: string) -> &http::Request {
    let buf = bufio::new_reader(strings::new_reader(httpreq))
    let (mutable req, err) = http::read_request(buf)
    if err != nil {
        panic("cgi: bogus http request in test: " + httpreq)
    }
    req.remote_addr = "1.2.3.4:1234"
    return req
}

function run_cgi_test(t: &testing::T, mutable h: &Handler, httpreq: string, expected_map: {string: string}, checks: [({string: string}) -> unit]...) -> &httptest::ResponseRecorder {
    let rw = httptest::new_recorder()
    let req = new_request(httpreq)
    h.serve_http(rw, req)
    run_response_checks(t, rw, expected_map, checks...)
    return rw
}

function run_response_checks(mutable t: &testing::T, mutable rw: &httptest::ResponseRecorder, expected_map: {string: string}, checks: [({string: string}) -> unit]...) {
    let mutable m = ({string: string})::new()
    m["_body"] = rw.body.string()
    let mutable lines_read = 0
    label 'readlines:
    loop {
        let (line, err) = rw.body.read_string('\n')
        when {
            err == io::eof => {
                break 'readlines
            }
            err != nil => {
                t.fatalf("unexpected error reading from CGI: %v", err)
            }
        }
        lines_read += 1
        let trimmed_line = strings::trim_right(line, "\r\n")
        let (k, v, ok) = strings::cut(trimmed_line, "=")
        if not ok {
            t.fatalf("Unexpected response from invalid line number %v: %q; existing map=%v", lines_read, line, m)
        }
        m[k] = v
    }
    for (key, expected) in expected_map {
        let mutable got = m[key]
        if key == "cwd" {
            let (fi1, _) = os::stat(got)
            let (fi2, _) = os::stat(expected)
            if os::same_file(fi1, fi2) {
                got = expected
            }
        }
        if got != expected {
            t.errorf("for key %q got %q; expected %q", key, got, expected)
        }
    }
    for check in checks {
        check(m)
    }
}

export function test_cgi_basic_get(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.cgi" }
    let expected_map: {string: string} = {
        "test": "Hello CGI",
        "param-a": "b",
        "param-foo": "bar",
        "env-GATEWAY_INTERFACE": "CGI/1.1",
        "env-HTTP_HOST": "example.com:80",
        "env-PATH_INFO": "",
        "env-QUERY_STRING": "foo=bar&a=b",
        "env-REMOTE_ADDR": "1.2.3.4",
        "env-REMOTE_HOST": "1.2.3.4",
        "env-REMOTE_PORT": "1234",
        "env-REQUEST_METHOD": "GET",
        "env-REQUEST_URI": "/test.cgi?foo=bar&a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-SCRIPT_NAME": "/test.cgi",
        "env-SERVER_NAME": "example.com",
        "env-SERVER_PORT": "80",
        "env-SERVER_SOFTWARE": "go",
    }
    let mutable replay = run_cgi_test(t, h, "GET /test.cgi?foo=bar&a=b HTTP/1.0\nHost: example.com:80\n\n", expected_map)
    {
        let expected = "text/html"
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

export function test_cgi_env_i_pv6(t: &testing::T) {
    testenv::must_have_exec(t)
    let mutable h = &Handler { path: os::args[0], root: "/test.cgi" }
    let expected_map: {string: string} = {
        "test": "Hello CGI",
        "param-a": "b",
        "param-foo": "bar",
        "env-GATEWAY_INTERFACE": "CGI/1.1",
        "env-HTTP_HOST": "example.com",
        "env-PATH_INFO": "",
        "env-QUERY_STRING": "foo=bar&a=b",
        "env-REMOTE_ADDR": "2000::3000",
        "env-REMOTE_HOST": "2000::3000",
        "env-REMOTE_PORT": "12345",
        "env-REQUEST_METHOD": "GET",
        "env-REQUEST_URI": "/test.cgi?foo=bar&a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-SCRIPT_NAME": "/test.cgi",
        "env-SERVER_NAME": "example.com",
        "env-SERVER_PORT": "80",
        "env-SERVER_SOFTWARE": "go",
    }
    let rw = httptest::new_recorder()
    let mutable req = new_request("GET /test.cgi?foo=bar&a=b HTTP/1.0\nHost: example.com\n\n")
    req.remote_addr = "[2000::3000]:12345"
    h.serve_http(rw, req)
    run_response_checks(t, rw, expected_map)
}

export function test_cgi_basic_get_abs_path(mutable t: &testing::T) {
    let (abs_path, err) = filepath::abs(os::args[0])
    if err != nil {
        t.fatal(err)
    }
    testenv::must_have_exec(t)
    let h = &Handler { path: abs_path, root: "/test.cgi" }
    let expected_map: {string: string} = {
        "env-REQUEST_URI": "/test.cgi?foo=bar&a=b",
        "env-SCRIPT_FILENAME": abs_path,
        "env-SCRIPT_NAME": "/test.cgi",
    }
    run_cgi_test(t, h, "GET /test.cgi?foo=bar&a=b HTTP/1.0\nHost: example.com\n\n", expected_map)
}

export function test_path_info(t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.cgi" }
    let expected_map: {string: string} = {
        "param-a": "b",
        "env-PATH_INFO": "/extrapath",
        "env-QUERY_STRING": "a=b",
        "env-REQUEST_URI": "/test.cgi/extrapath?a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-SCRIPT_NAME": "/test.cgi",
    }
    run_cgi_test(t, h, "GET /test.cgi/extrapath?a=b HTTP/1.0\nHost: example.com\n\n", expected_map)
}

export function test_path_info_dir_root(t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/myscript//" }
    let expected_map: {string: string} = {
        "env-PATH_INFO": "/bar",
        "env-QUERY_STRING": "a=b",
        "env-REQUEST_URI": "/myscript/bar?a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-SCRIPT_NAME": "/myscript",
    }
    run_cgi_test(t, h, "GET /myscript/bar?a=b HTTP/1.0\nHost: example.com\n\n", expected_map)
}

export function test_dup_headers(t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0] }
    let expected_map: {string: string} = {
        "env-REQUEST_URI": "/myscript/bar?a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-HTTP_COOKIE": "nom=NOM; yum=YUM",
        "env-HTTP_X_FOO": "val1, val2",
    }
    run_cgi_test(t, h, "GET /myscript/bar?a=b HTTP/1.0\n" + "Cookie: nom=NOM\n" + "Cookie: yum=YUM\n" + "X-Foo: val1\n" + "X-Foo: val2\n" + "Host: example.com\n\n", expected_map)
}

// Issue 16405: CGI+http.Transport differing uses of HTTP_PROXY.
// Verify we don't set the HTTP_PROXY environment variable.
// Hope nobody was depending on it. It's not a known header, though.
export function test_drop_proxy_header(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0] }
    let expected_map: {string: string} = {
        "env-REQUEST_URI": "/myscript/bar?a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-HTTP_X_FOO": "a",
    }
    run_cgi_test(t, h, "GET /myscript/bar?a=b HTTP/1.0\n" + "X-Foo: a\n" + "Proxy: should_be_stripped\n" + "Host: example.com\n\n", expected_map, function(req_info: {string: string}) {
        {
            let (v, ok) = req_info["env-HTTP_PROXY"]
            if ok {
                t.errorf("HTTP_PROXY = %q; should be absent", v)
            }
        }
    })
}

export function test_path_info_no_root(t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "" }
    let expected_map: {string: string} = {
        "env-PATH_INFO": "/bar",
        "env-QUERY_STRING": "a=b",
        "env-REQUEST_URI": "/bar?a=b",
        "env-SCRIPT_FILENAME": os::args[0],
        "env-SCRIPT_NAME": "",
    }
    run_cgi_test(t, h, "GET /bar?a=b HTTP/1.0\nHost: example.com\n\n", expected_map)
}

export function test_cgi_basic_post(t: &testing::T) {
    testenv::must_have_exec(t)
    let post_req = "POST /test.cgi?a=b HTTP/1.0\nHost: example.com\nContent-Type: application/x-www-form-urlencoded\nContent-Length: 15\n\npostfoo=postbar"
    let h = &Handler { path: os::args[0], root: "/test.cgi" }
    let expected_map: {string: string} = {
        "test": "Hello CGI",
        "param-postfoo": "postbar",
        "env-REQUEST_METHOD": "POST",
        "env-CONTENT_LENGTH": "15",
        "env-REQUEST_URI": "/test.cgi?a=b",
    }
    run_cgi_test(t, h, post_req, expected_map)
}

function chunk(s: string) -> string {
    return fmt::sprintf("%x\r\n%s\r\n", s.length(), s)
}

// The CGI spec doesn't allow chunked requests.
export function test_cgi_post_chunked(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let post_req = "POST /test.cgi?a=b HTTP/1.1\nHost: example.com\nContent-Type: application/x-www-form-urlencoded\nTransfer-Encoding: chunked\n\n" + chunk("postfoo") + chunk("=") + chunk("postbar") + chunk("")
    let h = &Handler { path: os::args[0], root: "/test.cgi" }
    let expected_map = ({string: string})::new()
    let resp = run_cgi_test(t, h, post_req, expected_map)
    {
        let got = resp.code
        let expected = http::STATUS_BAD_REQUEST
        if got != expected {
            t.fatalf("Expected %v response code from chunked request body; got %d", expected, got)
        }
    }
}

export function test_redirect(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.cgi" }
    let mutable rec = run_cgi_test(t, h, "GET /test.cgi?loc=http://foo.com/ HTTP/1.0\nHost: example.com\n\n", nil)
    {
        let e = 302
        let g = rec.code
        if e != g {
            t.errorf("expected status code %d; got %d", e, g)
        }
    }
    {
        let e = "http://foo.com/"
        let g = rec.header().get("Location")
        if e != g {
            t.errorf("expected Location header of %q; got %q", e, g)
        }
    }
}

export function test_internal_redirect(t: &testing::T) {
    testenv::must_have_exec(t)
    let base_handler = function(rw: http::ResponseWriter, req: &http::Request) {
        fmt::fprintf(rw, "basepath=%s\n", req.url.path)
        fmt::fprintf(rw, "remoteaddr=%s\n", req.remote_addr)
    } as http::HandlerFunc
    let h = &Handler { path: os::args[0], root: "/test.cgi", path_location_handler: base_handler }
    let expected_map: {string: string} = { "basepath": "/foo", "remoteaddr": "1.2.3.4:1234" }
    run_cgi_test(t, h, "GET /test.cgi?loc=/foo HTTP/1.0\nHost: example.com\n\n", expected_map)
}

// test_copy_error tests that we kill the process if there's an error copying
// its output. (for example, from the client having gone away)
// If we fail to do so, the test will time out (and dump its tasks) with a
// call to `Handler.serve_http` blocked on a deferred call to [exec.Cmd.Wait].
export function test_copy_error(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let h = &Handler { path: os::args[0], root: "/test.cgi" }
    let mutable ts = httptest::new_server(h)
    defer ts.close()
    let (conn, mutable err) = net::dial("tcp", ts.listener.addr().string())
    if err != nil {
        t.fatal(err)
    }
    let (mutable req, _) = http::new_request("GET", "http://example.com/test.cgi?bigresponse=1", nil)
    err = req.write(conn)
    if err != nil {
        t.fatalf("Write: %v", err)
    }
    let (res, _re_0_1) = http::read_response(bufio::new_reader(conn), req)
    err = _re_0_1
    if err != nil {
        t.fatalf("ReadResponse: %v", err)
    }
    defer res.body.close()
    let buf: [byte; 5000] = ([byte; 5000])::zero()
    let (n, _re_1_1) = io::read_full(res.body, buf[..])
    err = _re_1_1
    if err != nil {
        t.fatalf("ReadFull: %d bytes, %v", n, err)
    }
    if not handler_running() {
        t.fatalf("pre-conn.Close, expected handler to still be running")
    }
    conn.close()
    let closed = time::now()
    let mutable next_sleep = 1 * time::MILLISECOND
    loop {
        time::sleep(next_sleep)
        next_sleep *= 2
        if not handler_running() {
            break
        }
        t.logf("handler still running %v after conn.Close", time::since(closed))
    }
}

// handler_running reports whether any task is currently running
// `Handler.serve_http`.
function handler_running() -> boolean {
    let mutable r = regexp::must_compile("net/http/cgi\\.\\(\\*Handler\\)\\.serve_http")
    let mutable buf = ([byte])::with_length(64 << 10)
    loop {
        let n = runtime::stack(buf, true)
        if n < buf.length() {
            return r.match(buf[..<n])
        }
        buf = ([byte])::with_length(2 * buf.length())
    }
}

export function test_dir(t: &testing::T) {
    testenv::must_have_exec(t)
    let (mutable cwd, _) = os::getwd()
    let mutable h = &Handler { path: os::args[0], root: "/test.cgi", dir: cwd }
    let mutable expected_map: {string: string} = { "cwd": cwd }
    run_cgi_test(t, h, "GET /test.cgi HTTP/1.0\nHost: example.com\n\n", expected_map)
    (cwd, _) = os::getwd()
    (cwd, _) = filepath::split(os::args[0])
    h = &Handler { path: os::args[0], root: "/test.cgi" }
    expected_map = { "cwd": cwd }
    run_cgi_test(t, h, "GET /test.cgi HTTP/1.0\nHost: example.com\n\n", expected_map)
}

export function test_env_override(t: &testing::T) {
    testenv::must_have_exec(t)
    let (cgifile, _) = filepath::abs("testdata/test.cgi")
    let (cwd, _) = os::getwd()
    let h = &Handler {
        path: os::args[0],
        root: "/test.cgi",
        dir: cwd,
        env: ["SCRIPT_FILENAME=" + cgifile, "REQUEST_URI=/foo/bar", "PATH=/wibble"],
    }
    let expected_map: {string: string} = { "cwd": cwd, "env-SCRIPT_FILENAME": cgifile, "env-REQUEST_URI": "/foo/bar", "env-PATH": "/wibble" }
    run_cgi_test(t, h, "GET /test.cgi HTTP/1.0\nHost: example.com\n\n", expected_map)
}

export function test_handler_stderr(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let mutable stderr = strings::Builder {}
    let mutable h = &Handler { path: os::args[0], root: "/test.cgi", stderr: &stderr }
    let rw = httptest::new_recorder()
    let req = new_request("GET /test.cgi?writestderr=1 HTTP/1.0\nHost: example.com\n\n")
    h.serve_http(rw, req)
    {
        let got = stderr.string()
        let want = "Hello, stderr!\n"
        if got != want {
            t.errorf("Stderr = %q; want %q", got, want)
        }
    }
}

export function test_remove_leading_duplicates(mutable t: &testing::T) {
    let tests: [struct { env: [string], want: [string] }] = [struct { env: [string], want: [string] } { env: ["a=b", "b=c", "a=b2"], want: ["b=c", "a=b2"] }, struct { env: [string], want: [string] } { env: ["a=b", "b=c", "d", "e=f"], want: ["a=b", "b=c", "d", "e=f"] }]
    for tt in tests {
        let got = remove_leading_duplicates(tt.env)
        if not slices::equal(got, tt.want) {
            t.errorf("removeLeadingDuplicates(%q) = %q; want %q", tt.env, got, tt.want)
        }
    }
}
