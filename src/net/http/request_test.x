// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/request_test.go
module http_test

import bufio
import bytes
import context
import crypto.rand
import encoding.base64
import encoding.json
import errors
import fmt
import io
import math
import mime.multipart
import net.http
import net.http as .
import net.http.httptest
import net.url
import os
import reflect
import regexp
import slices
import strings
import testing

export function test_query(mutable t: &testing::T) {
    let mutable req = &Request { method: "GET" }
    (req.url, _) = url::parse("http://www.google.com/search?q=foo&q=bar")
    {
        let q = req.form_value("q")
        if q != "foo" {
            t.common.errorf("req.FormValue(\"q\") = %q, want \"foo\"", q)
        }
    }
}

// Issue #25192: Test that ParseForm fails but still parses the form when a URL
// containing a semicolon is provided.
export function test_parse_form_semicolon_separator(mutable t: &testing::T) {
    for method in ["POST", "PATCH", "PUT", "GET"] {
        let (mutable req, _) = new_request(method, "http://www.google.com/search?q=foo;q=bar&a=1", strings::new_reader("q"))
        let err = req.parse_form()
        if err == nil {
            t.common.fatalf("for method %s, ParseForm expected an error, got success", method)
        }
        let want_form = { "a": ["1"] }
        if not reflect::deep_equal(req.form, want_form) {
            t.common.fatalf("for method %s, ParseForm expected req.Form = %v, want %v", method, req.form, want_form)
        }
    }
}

export function test_parse_form_query(mutable t: &testing::T) {
    let (mutable req, _) = new_request("POST", "http://www.google.com/search?q=foo&q=bar&both=x&prio=1&orphan=nope&empty=not", strings::new_reader("z=post&both=y&prio=2&=nokey&orphan&empty=&"))
    req.header.set("Content-Type", "application/x-www-form-urlencoded; param=value")
    {
        let q = req.form_value("q")
        if q != "foo" {
            t.common.errorf("req.FormValue(\"q\") = %q, want \"foo\"", q)
        }
    }
    {
        let z = req.form_value("z")
        if z != "post" {
            t.common.errorf("req.FormValue(\"z\") = %q, want \"post\"", z)
        }
    }
    {
        let (bq, found) = req.post_form["q"]
        if found {
            t.common.errorf("req.PostForm[\"q\"] = %q, want no entry in map", bq)
        }
    }
    {
        let bz = req.post_form_value("z")
        if bz != "post" {
            t.common.errorf("req.PostFormValue(\"z\") = %q, want \"post\"", bz)
        }
    }
    {
        let qs = req.form["q"]
        if not slices::equal(qs, ["foo", "bar"]) {
            t.common.errorf("req.Form[\"q\"] = %q, want [\"foo\", \"bar\"]", qs)
        }
    }
    {
        let both = req.form["both"]
        if not slices::equal(both, ["y", "x"]) {
            t.common.errorf("req.Form[\"both\"] = %q, want [\"y\", \"x\"]", both)
        }
    }
    {
        let prio = req.form_value("prio")
        if prio != "2" {
            t.common.errorf("req.FormValue(\"prio\") = %q, want \"2\" (from body)", prio)
        }
    }
    {
        let orphan = req.form["orphan"]
        if not slices::equal(orphan, ["", "nope"]) {
            t.common.errorf("req.FormValue(\"orphan\") = %q, want \"\" (from body)", orphan)
        }
    }
    {
        let empty = req.form["empty"]
        if not slices::equal(empty, ["", "not"]) {
            t.common.errorf("req.FormValue(\"empty\") = %q, want \"\" (from body)", empty)
        }
    }
    {
        let nokey = req.form[""]
        if not slices::equal(nokey, ["nokey"]) {
            t.common.errorf("req.FormValue(\"nokey\") = %q, want \"nokey\" (from body)", nokey)
        }
    }
}

// Tests that we only parse the form automatically for certain methods.
export function test_parse_form_query_methods(mutable t: &testing::T) {
    for method in ["POST", "PATCH", "PUT", "FOO"] {
        let (mutable req, _) = new_request(method, "http://www.google.com/search", strings::new_reader("foo=bar"))
        req.header.set("Content-Type", "application/x-www-form-urlencoded; param=value")
        let mutable want = "bar"
        if method == "FOO" {
            want = ""
        }
        {
            let got = req.form_value("foo")
            if got != want {
                t.common.errorf("for method %s, FormValue(\"foo\") = %q; want %q", method, got, want)
            }
        }
    }
}

export function test_parse_form_unknown_content_type(mutable t: &testing::T) {
    for test in [struct { name: string, want_err: string, content_type: http::Header } { name: "text", want_err: "", content_type: { "Content-Type": ["text/plain"] } }, struct { name: string, want_err: string, content_type: http::Header } { name: "empty", want_err: "", content_type: Header::new() }, struct { name: string, want_err: string, content_type: http::Header } { name: "boundary", want_err: "mime: invalid media parameter", content_type: { "Content-Type": ["text/plain; boundary="] } }, struct { name: string, want_err: string, content_type: http::Header } { name: "unknown", want_err: "", content_type: { "Content-Type": ["application/unknown"] } }] {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable req = &Request { method: "POST", header: test.content_type, body: io::nop_closer(strings::new_reader("body")) }
            let err = req.parse_form()
            when {
                err == nil and test.want_err != "" => {
                    t.common.errorf("unexpected success; want error %q", test.want_err)
                }
                err != nil and test.want_err == "" => {
                    t.common.errorf("want success, got error: %v", err)
                }
                test.want_err != "" and test.want_err != fmt::sprint(err) => {
                    t.common.errorf("got error %q; want %q", err, test.want_err)
                }
            }
        })
    }
}

export function test_parse_form_initialize_on_error(mutable t: &testing::T) {
    let (nil_body, _) = new_request("POST", "http://www.google.com/search?q=foo", nil)
    let tests: [&Request] = [nil_body, &http::Request { "GET", nil }]
    for (i, req) in tests {
        let err = req.parse_form()
        if req.form == nil {
            t.common.errorf("%d. Form not initialized, error %v", i, err)
        }
        if req.post_form == nil {
            t.common.errorf("%d. PostForm not initialized, error %v", i, err)
        }
    }
}

export function test_multipart_reader(mutable t: &testing::T) {
    let tests: [struct { should_error: boolean, content_type: string }] = [struct { should_error: boolean, content_type: string } { should_error: false, content_type: "multipart/form-data; boundary=\"foo123\"" }, struct { should_error: boolean, content_type: string } { should_error: false, content_type: "multipart/mixed; boundary=\"foo123\"" }, struct { should_error: boolean, content_type: string } { should_error: true, content_type: "text/plain" }]
    for (i, test) in tests {
        let mutable req = &Request { method: "POST", header: { "Content-Type": [test.content_type] }, body: io::nop_closer(&bytes::Buffer {}) }
        let (multipart, err) = req.multipart_reader()
        if test.should_error {
            if err == nil or multipart != nil {
                t.common.errorf("test %d: unexpectedly got nil-error (%v) or non-nil-multipart (%v)", i, err, multipart)
            }
            continue
        }
        if err != nil or multipart == nil {
            t.common.errorf("test %d: unexpectedly got error (%v) or nil-multipart (%v)", i, err, multipart)
        }
    }
}

// Issue 9305: ParseMultipartForm should populate PostForm too
export function test_parse_multipart_form_populates_post_form(mutable t: &testing::T) {
    let post_data = "--xxx\nContent-Disposition: form-data; name=\"field1\"\n\nvalue1\n--xxx\nContent-Disposition: form-data; name=\"field2\"\n\nvalue2\n--xxx\nContent-Disposition: form-data; name=\"file\"; filename=\"file\"\nContent-Type: application/octet-stream\nContent-Transfer-Encoding: binary\n\nbinary data\n--xxx--\n"
    let mutable req = &Request { method: "POST", header: { "Content-Type": ["multipart/form-data; boundary=xxx"] }, body: io::nop_closer(strings::new_reader(post_data)) }
    let initial_form_items = { "language": "Go", "name": "gopher", "skill": "go-ing", "field2": "initial-value2" }
    req.form = url::Values::new()
    for (k, v) in initial_form_items {
        req.form.add(k, v)
    }
    let err = req.parse_multipart_form(10000)
    if err != nil {
        t.common.fatalf("unexpected multipart error %v", err)
    }
    let want_form = {
        "language": ["Go"],
        "name": ["gopher"],
        "skill": ["go-ing"],
        "field1": ["value1"],
        "field2": ["initial-value2", "value2"],
    }
    if not reflect::deep_equal(req.form, want_form) {
        t.common.fatalf("req.Form = %v, want %v", req.form, want_form)
    }
    let want_post_form = { "field1": ["value1"], "field2": ["value2"] }
    if not reflect::deep_equal(req.post_form, want_post_form) {
        t.common.fatalf("req.PostForm = %v, want %v", req.post_form, want_post_form)
    }
}

export function test_parse_multipart_form(mutable t: &testing::T) {
    let mutable req = &Request { method: "POST", header: { "Content-Type": ["multipart/form-data; boundary=\"foo123\""] }, body: io::nop_closer(&bytes::Buffer {}) }
    let mutable err = req.parse_multipart_form(25)
    if err == nil {
        t.common.error("expected multipart EOF, got nil")
    }
    req.header = { "Content-Type": ["text/plain"] }
    err = req.parse_multipart_form(25)
    if err != err_not_multipart {
        t.common.error("expected ErrNotMultipart for text/plain")
    }
}

// Issue 45789: multipart form should not include directory path in filename
export function test_parse_multipart_form_filename(mutable t: &testing::T) {
    let post_data = "--xxx\nContent-Disposition: form-data; name=\"file\"; filename=\"../usr/foobar.txt/\"\nContent-Type: text/plain\n\n--xxx--\n"
    let mutable req = &Request { method: "POST", header: { "Content-Type": ["multipart/form-data; boundary=xxx"] }, body: io::nop_closer(strings::new_reader(post_data)) }
    let (_, hdr, err) = req.form_file("file")
    if err != nil {
        t.common.fatal(err)
    }
    if hdr.filename != "foobar.txt" {
        t.common.errorf("expected only the last element of the path, got %q", hdr.filename)
    }
}

// Issue #40430: Test that if maxMemory for ParseMultipartForm when combined with
// the payload size and the internal leeway buffer size of 10MiB overflows, that we
// correctly return an error.
export function test_max_int64_for_multipart_form_max_memory_overflow(t: &testing::T) {
    run(t, test_max_int64_for_multipart_form_max_memory_overflow_inner)
}

function test_max_int64_for_multipart_form_max_memory_overflow_inner(mutable t: &testing::T, mode: TestMode) {
    let payload_size = 1 << 10
    let mutable cst = new_client_server_test(t, mode, function(rw: ResponseWriter, mutable req: &Request) {
        {
            let err = req.parse_multipart_form(math::MAX_INT64)
            if err != nil {
                error(rw, err.error(), STATUS_BAD_REQUEST)
                return
            }
        }
    } as HandlerFunc).ts
    let f_buf = &bytes::Buffer {}
    let mutable mw = multipart::new_writer(f_buf)
    let (mf, mutable err) = mw.create_form_file("file", "myfile.txt")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = mf.write(bytes::repeat("abc" as [byte], payload_size))
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = mw.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable req: &http::Request = nil
    (req, err) = new_request("POST", cst.url, f_buf)
    if err != nil {
        t.common.fatal(err)
    }
    req.header.set("Content-Type", mw.form_data_content_type())
    let mutable res: &http::Response = nil
    (res, err) = cst.client().do(req)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    {
        let g = res.status_code
        let w = STATUS_OK
        if g != w {
            t.common.fatalf("Status code mismatch: got %d, want %d", g, w)
        }
    }
}

export function test_request_redirect(t: &testing::T) {
    run(t, test_request_redirect_inner)
}

function test_request_redirect_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        when r.url.path is {
            "/" => {
                w.header().set("Location", "/foo/")
                w.write_header(STATUS_SEE_OTHER)
            }
            "/foo/" => {
                fmt::fprintf(w, "foo")
            }
            _ => {
                w.write_header(STATUS_BAD_REQUEST)
            }
        }
    } as HandlerFunc)
    let mutable end = regexp::must_compile("/foo/$")
    let (mutable r, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    r.body.close()
    let url = r.request.url.string()
    if r.status_code != 200 or not end.match_string(url) {
        t.common.fatalf("Get got status %d at %q, want 200 matching /foo/$", r.status_code, url)
    }
}

export function test_set_basic_auth(mutable t: &testing::T) {
    let (mutable r, _) = new_request("GET", "http://example.com/", nil)
    r.set_basic_auth("Aladdin", "open sesame")
    {
        let g = r.header.get("Authorization")
        let e = "Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ=="
        if g != e {
            t.common.errorf("got header %q, want %q", g, e)
        }
    }
}

export function test_multipart_request(mutable t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    {
        let err = req.parse_multipart_form(25)
        if err != nil {
            t.common.fatal("ParseMultipartForm first call:", err)
        }
    }
    defer req.multipart_form.remove_all()
    validate_test_multipart_contents(t, req, false)
    {
        let err = req.parse_multipart_form(25)
        if err != nil {
            t.common.fatal("ParseMultipartForm second call:", err)
        }
    }
    validate_test_multipart_contents(t, req, false)
}

// Issue #25192: Test that ParseMultipartForm fails but still parses the
// multi-part form when a URL containing a semicolon is provided.
export function test_parse_multipart_form_semicolon_separator(mutable t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    req.url = &url::URL { raw_query: "q=foo;q=bar" }
    {
        let err = req.parse_multipart_form(25)
        if err == nil {
            t.common.fatal("ParseMultipartForm expected error due to invalid semicolon, got nil")
        }
    }
    defer req.multipart_form.remove_all()
    validate_test_multipart_contents(t, req, false)
}

export function test_multipart_request_auto(t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    defer function() {
        if req.multipart_form != nil {
            req.multipart_form.remove_all()
        }
    }()
    validate_test_multipart_contents(t, req, true)
}

export function test_missing_file_multipart_request(t: &testing::T) {
    let req = new_test_multipart_request(t)
    test_missing_file(t, req)
}

// Test that FormValue invokes ParseMultipartForm.
export function test_form_value_calls_parse_multipart_form(mutable t: &testing::T) {
    let (mutable req, _) = new_request("POST", "http://www.google.com/", strings::new_reader("z=post"))
    req.header.set("Content-Type", "application/x-www-form-urlencoded; param=value")
    if req.form != nil {
        t.common.fatal("Unexpected request Form, want nil")
    }
    req.form_value("z")
    if req.form == nil {
        t.common.fatal("ParseMultipartForm not called by FormValue")
    }
}

// Test that FormFile invokes ParseMultipartForm.
export function test_form_file_calls_parse_multipart_form(mutable t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    if req.form != nil {
        t.common.fatal("Unexpected request Form, want nil")
    }
    req.form_file("")
    if req.form == nil {
        t.common.fatal("ParseMultipartForm not called by FormFile")
    }
}

// Test that ParseMultipartForm errors if called
// after MultipartReader on the same request.
export function test_parse_multipart_form_order(mutable t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    {
        let (_, err) = req.multipart_reader()
        if err != nil {
            t.common.fatalf("MultipartReader: %v", err)
        }
    }
    {
        let err = req.parse_multipart_form(1024)
        if err == nil {
            t.common.fatal("expected an error from ParseMultipartForm after call to MultipartReader")
        }
    }
}

// Test that MultipartReader errors if called
// after ParseMultipartForm on the same request.
export function test_multipart_reader_order(mutable t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    {
        let err = req.parse_multipart_form(25)
        if err != nil {
            t.common.fatalf("ParseMultipartForm: %v", err)
        }
    }
    defer req.multipart_form.remove_all()
    {
        let (_, err) = req.multipart_reader()
        if err == nil {
            t.common.fatal("expected an error from MultipartReader after call to ParseMultipartForm")
        }
    }
}

// Test that FormFile errors if called after
// MultipartReader on the same request.
export function test_form_file_order(mutable t: &testing::T) {
    let mutable req = new_test_multipart_request(t)
    {
        let (_, err) = req.multipart_reader()
        if err != nil {
            t.common.fatalf("MultipartReader: %v", err)
        }
    }
    {
        let (_, _, err) = req.form_file("")
        if err == nil {
            t.common.fatal("expected an error from FormFile after call to MultipartReader")
        }
    }
}

let read_request_error_tests: [struct { in: string, err: string, header: Header }] = [
    struct { in: string, err: string, header: http::Header } { in: "GET / HTTP/1.1\r\nheader:foo\r\n\r\n", err: "", header: { "Header": ["foo"] } },
    struct { in: string, err: string, header: http::Header } { in: "GET / HTTP/1.1\r\nheader:foo\r\n", err: io::err_unexpected_eof.error(), header: nil },
    struct { in: string, err: string, header: http::Header } { in: "", err: io::eof.error(), header: nil },
    struct { in: string, err: string, header: http::Header } { in: "HEAD / HTTP/1.1\r\n\r\n", header: Header::new() },
    struct { in: string, err: string, header: http::Header } { in: "POST / HTTP/1.1\r\nContent-Length: 10\r\nContent-Length: 0\r\n\r\nGopher hey\r\n", err: "cannot contain multiple Content-Length headers" },
    struct { in: string, err: string, header: http::Header } { in: "POST / HTTP/1.1\r\nContent-Length: 10\r\nContent-Length: 6\r\n\r\nGopher\r\n", err: "cannot contain multiple Content-Length headers" },
    struct { in: string, err: string, header: http::Header } { in: "PUT / HTTP/1.1\r\nContent-Length: 6 \r\nContent-Length: 6\r\nContent-Length:6\r\n\r\nGopher\r\n", err: "", header: { "Content-Length": ["6"] } },
    struct { in: string, err: string, header: http::Header } { in: "PUT / HTTP/1.1\r\nContent-Length: 1\r\nContent-Length: 6 \r\n\r\n", err: "cannot contain multiple Content-Length headers" },
    struct { in: string, err: string, header: http::Header } { in: "POST / HTTP/1.1\r\nContent-Length:\r\nContent-Length: 3\r\n\r\n", err: "cannot contain multiple Content-Length headers" },
    struct { in: string, err: string, header: http::Header } { in: "HEAD / HTTP/1.1\r\nContent-Length:0\r\nContent-Length: 0\r\n\r\n", header: { "Content-Length": ["0"] } },
    struct { in: string, err: string, header: http::Header } { in: "HEAD / HTTP/1.1\r\nHost: foo\r\nHost: bar\r\n\r\n\r\n\r\n", err: "too many Host headers" }
]

export function test_read_request_errors(mutable t: &testing::T) {
    for (i, tt) in read_request_error_tests {
        let (req, err) = read_request(bufio::new_reader(strings::new_reader(tt.in)))
        if err == nil {
            if tt.err != "" {
                t.common.errorf("#%d: got nil err; want %q", i, tt.err)
            }
            if not reflect::deep_equal(tt.header, req.header) {
                t.common.errorf("#%d: gotHeader: %q wantHeader: %q", i, req.header, tt.header)
            }
            continue
        }
        if tt.err == "" or not strings::contains(err.error(), tt.err) {
            t.common.errorf("%d: got error = %v; want %v", i, err, tt.err)
        }
    }
}

let new_request_host_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "http://www.example.com/", out: "www.example.com" },
    struct { in: string, out: string } { in: "http://www.example.com:8080/", out: "www.example.com:8080" },
    struct { in: string, out: string } { in: "http://192.168.0.1/", out: "192.168.0.1" },
    struct { in: string, out: string } { in: "http://192.168.0.1:8080/", out: "192.168.0.1:8080" },
    struct { in: string, out: string } { in: "http://192.168.0.1:/", out: "192.168.0.1" },
    struct { in: string, out: string } { in: "http://[fe80::1]/", out: "[fe80::1]" },
    struct { in: string, out: string } { in: "http://[fe80::1]:8080/", out: "[fe80::1]:8080" },
    struct { in: string, out: string } { in: "http://[fe80::1%25en0]/", out: "[fe80::1%en0]" },
    struct { in: string, out: string } { in: "http://[fe80::1%25en0]:8080/", out: "[fe80::1%en0]:8080" },
    struct { in: string, out: string } { in: "http://[fe80::1%25en0]:/", out: "[fe80::1%en0]" }
]

export function test_new_request_host(mutable t: &testing::T) {
    for (i, tt) in new_request_host_tests {
        let (req, err) = new_request("GET", tt.in, nil)
        if err != nil {
            t.common.errorf("#%v: %v", i, err)
            continue
        }
        if req.host != tt.out {
            t.common.errorf("got %q; want %q", req.host, tt.out)
        }
    }
}

export function test_request_invalid_method(mutable t: &testing::T) {
    let (_, mutable err) = new_request("bad method", "http://foo.com/", nil)
    if err == nil {
        t.common.error("expected error from NewRequest with invalid method")
    }
    let mutable req: &http::Request = nil
    (req, err) = new_request("GET", "http://foo.example/", nil)
    if err != nil {
        t.common.fatal(err)
    }
    req.method = "bad method"
    (_, err) = default_client.do(req)
    if err == nil or not strings::contains(err.error(), "invalid method") {
        t.common.errorf("Transport error = %v; want invalid method", err)
    }
    (req, err) = new_request("", "http://foo.com/", nil)
    if err != nil {
        t.common.errorf("NewRequest(empty method) = %v; want nil", err)
    } else if req.method != "GET" {
        t.common.errorf("NewRequest(empty method) has method %q; want GET", req.method)
    }
}

export function test_new_request_content_length(mutable t: &testing::T) {
    let read_byte = function(r: io::Reader) -> io::Reader {
        let b: [byte; 1] = ([byte; 1])::zero()
        r.read(b[..])
        return r
    }
    let tests: [struct { r: io::Reader, want: int64 }] = [
        struct { r: io::Reader, want: int64 } { r: bytes::new_reader("123" as [byte]), want: 3 },
        struct { r: io::Reader, want: int64 } { r: bytes::new_buffer("1234" as [byte]), want: 4 },
        struct { r: io::Reader, want: int64 } { r: strings::new_reader("12345"), want: 5 },
        struct { r: io::Reader, want: int64 } { r: strings::new_reader(""), want: 0 },
        struct { r: io::Reader, want: int64 } { r: no_body, want: 0 },
        struct { r: io::Reader, want: int64 } { r: struct { export reader: io::Reader } { reader: strings::new_reader("xyz") }, want: 0 },
        struct { r: io::Reader, want: int64 } { r: io::new_section_reader(strings::new_reader("x"), 0, 6), want: 0 },
        struct { r: io::Reader, want: int64 } { r: read_byte(io::new_section_reader(strings::new_reader("xy"), 0, 6)), want: 0 }
    ]
    for (i, tt) in tests {
        let (req, err) = new_request("POST", "http://localhost/", tt.r)
        if err != nil {
            t.common.fatal(err)
        }
        if req.content_length != tt.want {
            t.common.errorf("test[%d]: ContentLength(%T) = %d; want %d", i, tt.r, req.content_length, tt.want)
        }
    }
}

let parse_http_version_tests: [struct { vers: string, major: integer, minor: integer, ok: boolean }] = [struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP/0.0", major: 0, minor: 0, ok: true }, struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP/0.9", major: 0, minor: 9, ok: true }, struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP/1.0", major: 1, minor: 0, ok: true }, struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP/1.1", major: 1, minor: 1, ok: true }, struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP", major: 0, minor: 0, ok: false }, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/one.one",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/1.1/",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/-1,0",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/0,-1",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP/", major: 0, minor: 0, ok: false }, struct { vers: string, major: integer, minor: integer, ok: boolean } { vers: "HTTP/1,1", major: 0, minor: 0, ok: false }, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/+1.1",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/1.+1",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/0000000001.1",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/1.0000000001",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/3.14",
    major: 0,
    minor: 0,
    ok: false,
}, struct { vers: string, major: integer, minor: integer, ok: boolean } {
    vers: "HTTP/12.3",
    major: 0,
    minor: 0,
    ok: false,
}]

export function test_parse_http_version(mutable t: &testing::T) {
    for tt in parse_http_version_tests {
        let (major, minor, ok) = parse_http_version(tt.vers)
        if ok != tt.ok or major != tt.major or minor != tt.minor {
            struct Version {
                major: integer,
                minor: integer,
                ok: boolean,
            }
            t.common.errorf("failed to parse %q, expected: %#v, got %#v", tt.vers, Version { major: tt.major, minor: tt.minor, ok: tt.ok }, Version { major: major, minor: minor, ok: ok })
        }
    }
}

struct GetBasicAuthTest {
    username: string,
    password: string,
    ok: boolean,
}

struct BasicAuthCredentialsTest {
    username: string,
    password: string,
}

let get_basic_auth_tests: [struct { username: string, password: string, ok: boolean }] = [struct { username: string, password: string, ok: boolean } { username: "Aladdin", password: "open sesame", ok: true }, struct { username: string, password: string, ok: boolean } { username: "Aladdin", password: "open:sesame", ok: true }, struct { username: string, password: string, ok: boolean } { username: "", password: "", ok: true }]

export function test_get_basic_auth(mutable t: &testing::T) {
    for tt in get_basic_auth_tests {
        let (mutable r, _) = new_request("GET", "http://example.com/", nil)
        r.set_basic_auth(tt.username, tt.password)
        let (username, password, ok) = r.basic_auth()
        if ok != tt.ok or username != tt.username or password != tt.password {
            t.common.errorf("BasicAuth() = %#v, want %#v", GetBasicAuthTest { username: username, password: password, ok: ok }, GetBasicAuthTest { username: tt.username, password: tt.password, ok: tt.ok })
        }
    }
    let (mutable r, _) = new_request("GET", "http://example.com/", nil)
    let (username, password, ok) = r.basic_auth()
    if ok {
        t.common.errorf("expected false from BasicAuth when the request is unauthenticated")
    }
    let want = BasicAuthCredentialsTest { username: "", password: "" }
    if username != want.username or password != want.password {
        t.common.errorf("expected credentials: %#v when the request is unauthenticated, got %#v", want, BasicAuthCredentialsTest { username: username, password: password })
    }
}

let parse_basic_auth_tests: [struct { header: string, username: string, password: string, ok: boolean }] = [struct { header: string, username: string, password: string, ok: boolean } {
    header: "Basic " + base64::std_encoding.encode_to_string("Aladdin:open sesame" as [byte]),
    username: "Aladdin",
    password: "open sesame",
    ok: true,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "BASIC " + base64::std_encoding.encode_to_string("Aladdin:open sesame" as [byte]),
    username: "Aladdin",
    password: "open sesame",
    ok: true,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "basic " + base64::std_encoding.encode_to_string("Aladdin:open sesame" as [byte]),
    username: "Aladdin",
    password: "open sesame",
    ok: true,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "Basic " + base64::std_encoding.encode_to_string("Aladdin:open:sesame" as [byte]),
    username: "Aladdin",
    password: "open:sesame",
    ok: true,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "Basic " + base64::std_encoding.encode_to_string(":" as [byte]),
    username: "",
    password: "",
    ok: true,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "Basic" + base64::std_encoding.encode_to_string("Aladdin:open sesame" as [byte]),
    username: "",
    password: "",
    ok: false,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: base64::std_encoding.encode_to_string("Aladdin:open sesame" as [byte]),
    username: "",
    password: "",
    ok: false,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "Basic ",
    username: "",
    password: "",
    ok: false,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "Basic Aladdin:open sesame",
    username: "",
    password: "",
    ok: false,
}, struct { header: string, username: string, password: string, ok: boolean } {
    header: "Digest username=\"Aladdin\"",
    username: "",
    password: "",
    ok: false,
}]

export function test_parse_basic_auth(mutable t: &testing::T) {
    for tt in parse_basic_auth_tests {
        let (mutable r, _) = new_request("GET", "http://example.com/", nil)
        r.header.set("Authorization", tt.header)
        let (username, password, ok) = r.basic_auth()
        if ok != tt.ok or username != tt.username or password != tt.password {
            t.common.errorf("BasicAuth() = %#v, want %#v", GetBasicAuthTest { username: username, password: password, ok: ok }, GetBasicAuthTest { username: tt.username, password: tt.password, ok: tt.ok })
        }
    }
}

struct LogWrites {
    t: &testing::T,
    dst: &[string],
}

export function (mutable l: LogWrites).write_byte(c: byte) -> Error {
    l.t.common.fatalf("unexpected WriteByte call")
    return nil
}

export function (mutable l: LogWrites).write(p: [byte]) -> (integer, Error) {
    *l.dst = (*l.dst).appending(p as string)
    return (p.length(), nil)
}

export function test_request_write_buffered_writer(mutable t: &testing::T) {
    let mutable got = []
    let (mutable req, _) = new_request("GET", "http://foo.com/", nil)
    req.write(LogWrites { t: t, dst: &got })
    let want = ["GET / HTTP/1.1\r\n", "Host: foo.com\r\n", "User-Agent: " + default_user_agent + "\r\n", "\r\n"]
    if not slices::equal(got, want) {
        t.common.errorf("Writes = %q\n  Want = %q", got, want)
    }
}

export function test_request_bad_host_header(mutable t: &testing::T) {
    let mutable got = []
    let (mutable req, err) = new_request("GET", "http://foo/after", nil)
    if err != nil {
        t.common.fatal(err)
    }
    req.host = "foo.com\nnewline"
    req.url.host = "foo.com\nnewline"
    req.write(LogWrites { t: t, dst: &got })
    let want = ["GET /after HTTP/1.1\r\n", "Host: \r\n", "User-Agent: " + default_user_agent + "\r\n", "\r\n"]
    if not slices::equal(got, want) {
        t.common.errorf("Writes = %q\n  Want = %q", got, want)
    }
}

export function test_request_bad_user_agent(mutable t: &testing::T) {
    let mutable got = []
    let (mutable req, err) = new_request("GET", "http://foo/after", nil)
    if err != nil {
        t.common.fatal(err)
    }
    req.header.set("User-Agent", "evil\r\nX-Evil: evil")
    req.write(LogWrites { t: t, dst: &got })
    let want = ["GET /after HTTP/1.1\r\n", "Host: foo\r\n", "User-Agent: evil  X-Evil: evil\r\n", "\r\n"]
    if not slices::equal(got, want) {
        t.common.errorf("Writes = %q\n  Want = %q", got, want)
    }
}

export function test_star_request(mutable t: &testing::T) {
    let (mutable req, mutable err) = read_request(bufio::new_reader(strings::new_reader("M-SEARCH * HTTP/1.1\r\n\r\n")))
    if err != nil {
        return
    }
    if req.content_length != 0 {
        t.common.errorf("ContentLength = %d; want 0", req.content_length)
    }
    if req.body == nil {
        t.common.errorf("Body = nil; want non-nil")
    }
    let mutable client_req = *req
    client_req.body = nil
    let mutable out = strings::Builder {}
    {
        let err = client_req.write(&out)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if strings::contains(out.string(), "chunked") {
        t.common.error("wrote chunked request; want no body")
    }
    let mutable back: &http::Request = nil
    (back, err) = read_request(bufio::new_reader(strings::new_reader(out.string())))
    if err != nil {
        t.common.fatal(err)
    }
    req.header = nil
    back.header = nil
    if not reflect::deep_equal(req, back) {
        t.common.errorf("Original request doesn't match Request read back.")
        t.common.logf("Original: %#v", req)
        t.common.logf("Original.URL: %#v", req.url)
        t.common.logf("Wrote: %s", out.string())
        t.common.logf("Read back (doesn't match Original): %#v", back)
    }
}

struct ResponseWriterJustWriter {
    export writer: io::Writer,
}

export function (self_recv: ResponseWriterJustWriter).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (ResponseWriterJustWriter).header() -> Header {
    panic("should not be called")
}

export function (ResponseWriterJustWriter).write_header(_: integer) {
    panic("should not be called")
}

// DelayedEOFReader never returns (n > 0, io.EOF), instead putting
// off the io.EOF until a subsequent Read call.
struct DelayedEOFReader {
    r: io::Reader,
}

export function (dr: DelayedEOFReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = dr.r.read(p)
    if n > 0 and err == io::eof {
        err = nil
    }
    return (n, err)
}

export function test_issue10884_max_bytes_eof(mutable t: &testing::T) {
    let dst = io::discard
    let (_, err) = io::copy(dst, max_bytes_reader(ResponseWriterJustWriter { writer: dst }, io::nop_closer(DelayedEOFReader { r: strings::new_reader("12345") }), 5))
    if err != nil {
        t.common.fatal(err)
    }
}

// Issue 14981: MaxBytesReader's return error wasn't sticky. It
// doesn't technically need to be, but people expected it to be.
export function test_max_bytes_reader_sticky_error(mutable t: &testing::T) {
    let is_sticky = function(r: io::Reader) -> Error {
        let mutable log = bytes::Buffer {}
        let buf = ([byte])::with_length(1000)
        let mutable first_err: Error = nil
        loop {
            let (n, err) = r.read(buf)
            fmt::fprintf(&log, "Read(%d) = %d, %v\n", buf.length(), n, err)
            if err == nil {
                continue
            }
            if first_err == nil {
                first_err = err
                continue
            }
            if not reflect::deep_equal(err, first_err) {
                return fmt::errorf("non-sticky error. got log:\n%s", log.bytes())
            }
            t.common.logf("Got log: %s", log.bytes())
            return nil
        }
    }
    let tests: [struct { readable: integer, limit: int64 }; 3] = [struct { readable: integer, limit: int64 } { readable: 99, limit: 100 }, struct { readable: integer, limit: int64 } { readable: 100, limit: 100 }, struct { readable: integer, limit: int64 } { readable: 101, limit: 100 }]
    for (i, tt) in tests {
        let rc = max_bytes_reader(nil, io::nop_closer(bytes::new_reader(([byte])::with_length(tt.readable))), tt.limit)
        {
            let err = is_sticky(rc)
            if err != nil {
                t.common.errorf("%d. error: %v", i, err)
            }
        }
    }
}

// Issue 45101: maxBytesReader's Read panicked when n < -1. This test
// also ensures that Read treats negative limits as equivalent to 0.
export function test_max_bytes_reader_different_limits(mutable t: &testing::T) {
    const TEST_STR = "1234"
    let tests: [struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean }; 11] = [struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: -123,
        len_p: 0,
        want_n: 0,
        want_err: false,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: -100,
        len_p: 32 * 1024,
        want_n: 0,
        want_err: true,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: -2,
        len_p: 1,
        want_n: 0,
        want_err: true,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: -1,
        len_p: 2,
        want_n: 0,
        want_err: true,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: 0,
        len_p: 3,
        want_n: 0,
        want_err: true,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: 1,
        len_p: 4,
        want_n: 1,
        want_err: true,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: 2,
        len_p: 5,
        want_n: 2,
        want_err: true,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: 3,
        len_p: 2,
        want_n: 2,
        want_err: false,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: TEST_STR.length() as int64,
        len_p: TEST_STR.length(),
        want_n: TEST_STR.length(),
        want_err: false,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: 100,
        len_p: 6,
        want_n: TEST_STR.length(),
        want_err: false,
    }, struct { limit: int64, len_p: integer, want_n: integer, want_err: boolean } {
        limit: ((1 << 63) - 1) as int64,
        len_p: TEST_STR.length(),
        want_n: TEST_STR.length(),
        want_err: false,
    }]
    for (i, tt) in tests {
        let rc = max_bytes_reader(nil, io::nop_closer(strings::new_reader(TEST_STR)), tt.limit)
        let (n, err) = rc.read(([byte])::with_length(tt.len_p))
        if n != tt.want_n {
            t.common.errorf("%d. n: %d, want n: %d", i, n, tt.want_n)
        }
        if (err != nil) != tt.want_err {
            t.common.errorf("%d. error: %v", i, err)
        }
    }
}

export function test_with_context_nil_url(mutable t: &testing::T) {
    let (mutable req, err) = new_request("POST", "https://golang.org/", nil)
    if err != nil {
        t.common.fatal(err)
    }
    req.url = nil
    let req_copy = req.with_context(context::background())
    if req_copy.url != nil {
        t.common.error("expected nil URL in cloned request")
    }
}

// Ensure that Request.Clone creates a deep copy of TransferEncoding.
// See issue 41907.
export function test_request_clone_transfer_encoding(mutable t: &testing::T) {
    let body = strings::new_reader("body")
    let (mutable req, _) = new_request("POST", "https://example.org/", body)
    req.transfer_encoding = ["encoding1"]
    let cloned_req = req.clone(context::background())
    req.transfer_encoding[0] = "encoding2"
    if req.transfer_encoding[0] != "encoding2" {
        t.common.error("expected req.TransferEncoding to be changed")
    }
    if cloned_req.transfer_encoding[0] != "encoding1" {
        t.common.error("expected clonedReq.TransferEncoding to be unchanged")
    }
}

// Ensure that Request.Clone works correctly with PathValue.
// See issue 64911.
export function test_request_clone_path_value(mutable t: &testing::T) {
    let (mutable req, _) = http::new_request("GET", "https://example.org/", nil)
    req.set_path_value("p1", "orig")
    let mutable cloned_req = req.clone(context::background())
    cloned_req.set_path_value("p2", "copy")
    {
        let g = req.path_value("p2")
        let w = ""
        if g != w {
            t.common.fatalf("p2 mismatch got %q, want %q", g, w)
        }
    }
    {
        let g = req.path_value("p1")
        let w = "orig"
        if g != w {
            t.common.fatalf("p1 mismatch got %q, want %q", g, w)
        }
    }
    {
        let g = cloned_req.path_value("p1")
        let w = "orig"
        if g != w {
            t.common.fatalf("p1 mismatch got %q, want %q", g, w)
        }
    }
    {
        let g = cloned_req.path_value("p2")
        let w = "copy"
        if g != w {
            t.common.fatalf("p2 mismatch got %q, want %q", g, w)
        }
    }
}

// Issue 34878: verify we don't panic when including basic auth (Go 1.13 regression)
export function test_no_panic_on_round_trip_with_basic_auth(t: &testing::T) {
    run(t, test_no_panic_with_basic_auth)
}

function test_no_panic_with_basic_auth(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc)
    let (mutable u, err) = url::parse(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    u.user = url::user_password("foo", "bar")
    let req = &Request { url: u, method: "GET" }
    {
        let (_, err) = cst.c.do(req)
        if err != nil {
            t.common.fatalf("Unexpected error: %v", err)
        }
    }
}

// verify that NewRequest sets Request.GetBody and that it works
export function test_new_request_get_body(mutable t: &testing::T) {
    let tests: [struct { r: io::Reader }] = [struct { r: io::Reader } { r: strings::new_reader("hello") }, struct { r: io::Reader } { r: bytes::new_reader("hello" as [byte]) }, struct { r: io::Reader } { r: bytes::new_buffer("hello" as [byte]) }]
    for (i, tt) in tests {
        let (req, mutable err) = new_request("POST", "http://foo.tld/", tt.r)
        if err != nil {
            t.common.errorf("test[%d]: %v", i, err)
            continue
        }
        if req.body == nil {
            t.common.errorf("test[%d]: Body = nil", i)
            continue
        }
        if req.get_body == nil {
            t.common.errorf("test[%d]: GetBody = nil", i)
            continue
        }
        let mutable slurp1: [byte] = nil
        (slurp1, err) = io::read_all(req.body)
        if err != nil {
            t.common.errorf("test[%d]: ReadAll(Body) = %v", i, err)
        }
        let mutable new_body: io::ReadCloser = nil
        (new_body, err) = req.get_body()
        if err != nil {
            t.common.errorf("test[%d]: GetBody = %v", i, err)
        }
        let mutable slurp2: [byte] = nil
        (slurp2, err) = io::read_all(new_body)
        if err != nil {
            t.common.errorf("test[%d]: ReadAll(GetBody()) = %v", i, err)
        }
        if slurp1 as string != slurp2 as string {
            t.common.errorf("test[%d]: Body %q != GetBody %q", i, slurp1, slurp2)
        }
    }
}

function test_missing_file(mutable t: &testing::T, mutable req: &Request) {
    let (f, fh, err) = req.form_file("missing")
    if f != nil {
        t.common.errorf("FormFile file = %v, want nil", f)
    }
    if fh != nil {
        t.common.errorf("FormFile file header = %v, want nil", fh)
    }
    if err != err_missing_file {
        t.common.errorf("FormFile err = %q, want ErrMissingFile", err)
    }
}

function new_test_multipart_request(mutable t: &testing::T) -> &Request {
    let b = strings::new_reader(strings::replace_all(MESSAGE, "\n", "\r\n"))
    let (req, err) = new_request("POST", "/", b)
    if err != nil {
        t.common.fatal("NewRequest:", err)
    }
    let ctype = fmt::sprintf("multipart/form-data; boundary=\"%s\"", BOUNDARY)
    req.header.set("Content-type", ctype)
    return req
}

function validate_test_multipart_contents(mutable t: &testing::T, mutable req: &Request, all_mem: boolean) {
    {
        let g = req.form_value("texta")
        let e = TEXTA_VALUE
        if g != e {
            t.common.errorf("texta value = %q, want %q", g, e)
        }
    }
    {
        let g = req.form_value("textb")
        let e = TEXTB_VALUE
        if g != e {
            t.common.errorf("textb value = %q, want %q", g, e)
        }
    }
    {
        let g = req.form_value("missing")
        if g != "" {
            t.common.errorf("missing value = %q, want empty string", g)
        }
    }
    let assert_mem = function(n: string, fd: multipart::File) {
        {
            let (_, ok) = try_as<&os::File>(fd)
            if ok {
                t.common.error(n, " is *os.File, should not be")
            }
        }
    }
    let fda = test_multipart_file(t, req, "filea", "filea.txt", FILEA_CONTENTS)
    defer fda.close()
    assert_mem("filea", fda)
    let fdb = test_multipart_file(t, req, "fileb", "fileb.txt", FILEB_CONTENTS)
    defer fdb.close()
    if all_mem {
        assert_mem("fileb", fdb)
    } else {
        {
            let (_, ok) = try_as<&os::File>(fdb)
            if not ok {
                t.common.errorf("fileb has unexpected underlying type %T", fdb)
            }
        }
    }
    test_missing_file(t, req)
}

function test_multipart_file(mutable t: &testing::T, mutable req: &Request, key: string, expect_filename: string, expect_content: string) -> multipart::File {
    let (f, fh, mutable err) = req.form_file(key)
    if err != nil {
        t.common.fatalf("FormFile(%q): %q", key, err)
    }
    if fh.filename != expect_filename {
        t.common.errorf("filename = %q, want %q", fh.filename, expect_filename)
    }
    let mutable b = strings::Builder {}
    (_, err) = io::copy(&b, f)
    if err != nil {
        t.common.fatal("copying contents:", err)
    }
    {
        let g = b.string()
        if g != expect_content {
            t.common.errorf("contents = %q, want %q", g, expect_content)
        }
    }
    return f
}

// Issue 53181: verify Request.Cookie return the correct Cookie.
// Return ErrNoCookie instead of the first cookie when name is "".
export function test_request_cookie(mutable t: &testing::T) {
    for tt in [struct { name: string, value: string, expected_err: Error } { name: "foo", value: "bar", expected_err: nil }, struct { name: string, value: string, expected_err: Error } { name: "", expected_err: err_no_cookie }] {
        let (mutable req, mutable err) = new_request("GET", "http://example.com/", nil)
        if err != nil {
            t.common.fatal(err)
        }
        req.add_cookie(&Cookie { name: tt.name, value: tt.value })
        let mutable c: &http::Cookie = nil
        (c, err) = req.cookie(tt.name)
        if err != tt.expected_err {
            t.common.errorf("got %v, want %v", err, tt.expected_err)
        }
        if err != nil {
            continue
        }
        if c.value != tt.value {
            t.common.errorf("got %v, want %v", c.value, tt.value)
        }
        if c.name != tt.name {
            t.common.errorf("got %s, want %v", tt.name, c.name)
        }
    }
}

export function test_request_cookies_by_name(mutable t: &testing::T) {
    let tests: [struct { in: [&Cookie], filter: string, want: [&Cookie] }] = [
        struct { in: [&http::Cookie], filter: string, want: [&http::Cookie] } { in: [&http::Cookie { "foo", "foo-1" }, &http::Cookie { "bar", "bar" }], filter: "foo", want: [&http::Cookie { "foo", "foo-1" }] },
        struct { in: [&http::Cookie], filter: string, want: [&http::Cookie] } { in: [&http::Cookie { "foo", "foo-1" }, &http::Cookie { "foo", "foo-2" }, &http::Cookie { "bar", "bar" }], filter: "foo", want: [&http::Cookie { "foo", "foo-1" }, &http::Cookie { "foo", "foo-2" }] },
        struct { in: [&http::Cookie], filter: string, want: [&http::Cookie] } { in: [&http::Cookie { "bar", "bar" }], filter: "foo", want: [] },
        struct { in: [&http::Cookie], filter: string, want: [&http::Cookie] } { in: [&http::Cookie { "bar", "bar" }], filter: "", want: [] },
        struct { in: [&http::Cookie], filter: string, want: [&http::Cookie] } { in: [], filter: "foo", want: [] }
    ]
    for tt in tests {
        t.run(tt.filter, function(mutable t: &testing::T) {
            let (mutable req, err) = new_request("GET", "http://example.com/", nil)
            if err != nil {
                t.common.fatal(err)
            }
            for c in tt.in {
                req.add_cookie(c)
            }
            let got = req.cookies_named(tt.filter)
            if not reflect::deep_equal(got, tt.want) {
                let as_str = function(v: any) -> string {
                    let (blob, _) = json::marshal_indent(v, "", "  ")
                    return blob as string
                }
                t.common.fatalf("Result mismatch\n\tGot: %s\n\tWant: %s", as_str(got), as_str(tt.want))
            }
        })
    }
}

const FILEA_CONTENTS = "This is a test file."

const FILEB_CONTENTS = "Another test file."

const TEXTA_VALUE = "foo"

const TEXTB_VALUE = "bar"

const BOUNDARY = "MyBoundary"

const MESSAGE = "\n--MyBoundary\nContent-Disposition: form-data; name=\"filea\"; filename=\"filea.txt\"\nContent-Type: text/plain\n\n" + FILEA_CONTENTS + "\n--MyBoundary\nContent-Disposition: form-data; name=\"fileb\"; filename=\"fileb.txt\"\nContent-Type: text/plain\n\n" + FILEB_CONTENTS + "\n--MyBoundary\nContent-Disposition: form-data; name=\"texta\"\n\n" + TEXTA_VALUE + "\n--MyBoundary\nContent-Disposition: form-data; name=\"textb\"\n\n" + TEXTB_VALUE + "\n--MyBoundary--\n"

function benchmark_read_request(mutable b: &testing::B, mutable request: string) {
    request = request + "\n"
    request = strings::replace_all(request, "\n", "\r\n")
    b.set_bytes(request.length() as int64)
    let r = bufio::new_reader(&InfiniteReader { buf: request as [byte] })
    b.report_allocs()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = read_request(r)
            if err != nil {
                b.common.fatalf("failed to read request: %v", err)
            }
            i += 1
        }
    }
}

// InfiniteReader satisfies Read requests as if the contents of buf
// loop indefinitely.
struct InfiniteReader {
    buf: [byte],
    offset: integer,
}

export function (mutable r: &InfiniteReader).read(b: [byte]) -> (integer, Error) {
    let n = b.copy_from(r.buf[r.offset..])
    r.offset = (r.offset + n) % r.buf.length()
    return (n, nil)
}

export function benchmark_read_request_chrome(b: &testing::B) {
    benchmark_read_request(b, "GET / HTTP/1.1\nHost: localhost:8080\nConnection: keep-alive\nAccept: text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8\nUser-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_8_2) AppleWebKit/537.17 (KHTML, like Gecko) Chrome/24.0.1312.52 Safari/537.17\nAccept-Encoding: gzip,deflate,sdch\nAccept-Language: en-US,en;q=0.8\nAccept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.3\nCookie: __utma=1.1978842379.1323102373.1323102373.1323102373.1; EPi:NumberOfVisits=1,2012-02-28T13:42:18; CrmSession=5b707226b9563e1bc69084d07a107c98; plushContainerWidth=100%25; plushNoTopMenu=0; hudson_auto_refresh=false\n")
}

export function benchmark_read_request_curl(b: &testing::B) {
    benchmark_read_request(b, "GET / HTTP/1.1\nUser-Agent: curl/7.27.0\nHost: localhost:8080\nAccept: */*\n")
}

export function benchmark_read_request_apachebench(b: &testing::B) {
    benchmark_read_request(b, "GET / HTTP/1.0\nHost: localhost:8080\nUser-Agent: ApacheBench/2.3\nAccept: */*\n")
}

export function benchmark_read_request_siege(b: &testing::B) {
    benchmark_read_request(b, "GET / HTTP/1.1\nHost: localhost:8080\nAccept: */*\nAccept-Encoding: gzip\nUser-Agent: JoeDog/1.00 [en] (X11; I; Siege 2.70)\nConnection: keep-alive\n")
}

export function benchmark_read_request_wrk(b: &testing::B) {
    benchmark_read_request(b, "GET / HTTP/1.1\nHost: localhost:8080\n")
}

export function benchmark_file_and_server_1_kb(b: &testing::B) {
    benchmark_file_and_server(b, 1 << 10)
}

export function benchmark_file_and_server_16_mb(b: &testing::B) {
    benchmark_file_and_server(b, 1 << 24)
}

export function benchmark_file_and_server_64_mb(b: &testing::B) {
    benchmark_file_and_server(b, 1 << 26)
}

function benchmark_file_and_server(mutable b: &testing::B, n: int64) {
    let (mutable f, err) = os::create_temp(os::temp_dir(), "go-bench-http-file-and-server")
    if err != nil {
        b.common.fatalf("Failed to create temp file: %v", err)
    }
    defer function() {
        f.close()
        os::remove_all(f.name())
    }()
    {
        let (_, err) = io::copy_n(f, rand::reader, n)
        if err != nil {
            b.common.fatalf("Failed to copy %d bytes: %v", n, err)
        }
    }
    run(b, function(b: &testing::B, mode: TestMode) {
        run_file_and_server_benchmarks(b, mode, f, n)
    }, [HTTP1_MODE, HTTPS1_MODE, HTTP2_MODE])
}

function run_file_and_server_benchmarks(mutable b: &testing::B, mode: TestMode, mutable f: &os::File, n: int64) {
    let handler = function(rw: ResponseWriter, req: &Request) {
        defer req.body.close()
        let (nc, err) = io::copy(io::discard, req.body)
        if err != nil {
            panic(err)
        }
        if nc != n {
            panic(fmt::errorf("Copied %d Wanted %d bytes", nc, n))
        }
    } as HandlerFunc
    let mutable cst = new_client_server_test(b, mode, handler).ts
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            b.stop_timer()
            {
                let (_, err) = f.seek(0, 0)
                if err != nil {
                    b.common.fatalf("Failed to seek back to file: %v", err)
                }
            }
            b.start_timer()
            let (mutable req, mutable err) = new_request("PUT", cst.url, io::nop_closer(f))
            if err != nil {
                b.common.fatal(err)
            }
            req.content_length = n
            req.header.set("Content-Type", "application/octet-stream")
            let mutable res: &http::Response = nil
            (res, err) = cst.client().do(req)
            if err != nil {
                b.common.fatalf("Failed to make request to backend: %v", err)
            }
            res.body.close()
            b.set_bytes(n)
            i += 1
        }
    }
}

export function test_err_not_supported(mutable t: &testing::T) {
    if not errors::is(err_not_supported, errors::err_unsupported) {
        t.common.error("errors.Is(ErrNotSupported, errors.ErrUnsupported) failed")
    }
}

export function test_path_value_no_match(mutable t: &testing::T) {
    let mutable r: Request = http::Request {}
    {
        let g = r.path_value("x")
        let w = ""
        if g != w {
            t.common.errorf("got %q, want %q", g, w)
        }
    }
    r.set_path_value("x", "a")
    {
        let g = r.path_value("x")
        let w = "a"
        if g != w {
            t.common.errorf("got %q, want %q", g, w)
        }
    }
}

export function test_path_value_and_pattern(mutable t: &testing::T) {
    for test in [struct { pattern: string, url: string, want: {string: string} } { pattern: "/{a}/is/{b}/{c...}", url: "/now/is/the/time/for/all", want: { "a": "now", "b": "the", "c": "time/for/all", "d": "" } }, struct { pattern: string, url: string, want: {string: string} } { pattern: "/names/{name}/{other...}", url: "/names/%2fjohn/address", want: { "name": "/john", "other": "address" } }, struct { pattern: string, url: string, want: {string: string} } { pattern: "/names/{name}/{other...}", url: "/names/john%2Fdoe/there/is%2F/more", want: { "name": "john/doe", "other": "there/is//more" } }, struct { pattern: string, url: string, want: {string: string} } { pattern: "/names/{name}/{other...}", url: "/names/n/*", want: { "name": "n", "other": "*" } }] {
        let mutable mux = new_serve_mux()
        mux.handle_func(test.pattern, function(w: ResponseWriter, mutable r: &Request) {
            for (name, want) in test.want {
                let got = r.path_value(name)
                if got != want {
                    t.common.errorf("%q, %q: got %q, want %q", test.pattern, name, got, want)
                }
            }
            if r.pattern != test.pattern {
                t.common.errorf("pattern: got %s, want %s", r.pattern, test.pattern)
            }
        })
        let mutable server = httptest::new_server(mux)
        defer server.close()
        let (res, err) = get(server.url + test.url)
        if err != nil {
            t.common.fatal(err)
        }
        res.body.close()
    }
}

export function test_set_path_value(mutable t: &testing::T) {
    let mutable mux = new_serve_mux()
    mux.handle_func("/a/{b}/c/{d...}", function(_: ResponseWriter, mutable r: &Request) {
        let kvs = { "b": "X", "d": "Y", "a": "Z" }
        for (k, v) in kvs {
            r.set_path_value(k, v)
        }
        for (k, w) in kvs {
            {
                let g = r.path_value(k)
                if g != w {
                    t.common.errorf("got %q, want %q", g, w)
                }
            }
        }
    })
    let mutable server = httptest::new_server(mux)
    defer server.close()
    let (res, err) = get(server.url + "/a/b/c/d/e")
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}

export function test_status(mutable t: &testing::T) {
    let h = function(w: http::ResponseWriter, r: &http::Request) {
    } as http::HandlerFunc
    let mutable mux = new_serve_mux()
    mux.handle("GET /g", h)
    mux.handle("POST /p", h)
    mux.handle("PATCH /p", h)
    mux.handle("PUT /r", h)
    mux.handle("GET /r/", h)
    let mutable server = httptest::new_server(mux)
    defer server.close()
    for test in [struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "GET",
        path: "/g",
        want_status: 200,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "HEAD",
        path: "/g",
        want_status: 200,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "POST",
        path: "/g",
        want_status: 405,
        want_allow: "GET, HEAD",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "GET",
        path: "/x",
        want_status: 404,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "GET",
        path: "/p",
        want_status: 405,
        want_allow: "PATCH, POST",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "GET",
        path: "/./p",
        want_status: 405,
        want_allow: "PATCH, POST",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "GET",
        path: "/r/",
        want_status: 200,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "GET",
        path: "/r",
        want_status: 200,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "HEAD",
        path: "/r/",
        want_status: 200,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "HEAD",
        path: "/r",
        want_status: 200,
        want_allow: "",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "PUT",
        path: "/r/",
        want_status: 405,
        want_allow: "GET, HEAD",
    }, struct { method: string, path: string, want_status: integer, want_allow: string } {
        method: "PUT",
        path: "/r",
        want_status: 200,
        want_allow: "",
    }] {
        let (req, mutable err) = http::new_request(test.method, server.url + test.path, nil)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable res: &http::Response = nil
        (res, err) = http::default_client.do(req)
        if err != nil {
            t.common.fatal(err)
        }
        res.body.close()
        {
            let g = res.status_code
            let w = test.want_status
            if g != w {
                t.common.errorf("%s %s: got %d, want %d", test.method, test.path, g, w)
            }
        }
        {
            let g = res.header.get("Allow")
            let w = test.want_allow
            if g != w {
                t.common.errorf("%s %s, Allow: got %q, want %q", test.method, test.path, g, w)
            }
        }
    }
}
