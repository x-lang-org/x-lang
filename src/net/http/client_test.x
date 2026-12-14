// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests for client.go

// Translated from go1.27.5 src/net/http/client_test.go
module http_test

import bytes
import context
import crypto.tls
import encoding.base64
import errors
import fmt
import internal.testenv
import io
import log
import net
import net.http as .
import net.http.cookiejar
import net.http.httptest
import net.url
import reflect
import runtime
import strconv
import strings
import sync
import sync.atomic
import testing
import time

let robots_txt_handler = function(w: ResponseWriter, r: &Request) {
    w.header().set("Last-Modified", "sometime")
    fmt::fprintf(w, "User-agent: go\nDisallow: /something/")
} as HandlerFunc

// pedantic_read_all works like io.ReadAll but additionally
// verifies that r obeys the documented io.Reader contract.
function pedantic_read_all(r: io::Reader) -> ([byte], Error) {
    let mutable b: [byte] = nil
    let bufa: [byte; 64] = ([byte; 64])::zero()
    let buf = bufa[..]
    loop {
        let (n, err) = r.read(buf)
        if n == 0 and err == nil {
            return (nil, fmt::errorf("Read: n=0 with err=nil"))
        }
        b = b.extend(buf[..<n])
        if err == io::eof {
            let (n, err) = r.read(buf)
            if n != 0 or err != io::eof {
                return (nil, fmt::errorf("Read: n=%d err=%#v after EOF", n, err))
            }
            return (b, nil)
        }
        if err != nil {
            return (b, err)
        }
    }
}

export function test_client(t: &testing::T) {
    run(t, test_client_inner, [HTTP1_MODE, HTTPS1_MODE, HTTP2_UNENCRYPTED_MODE, HTTP2_MODE])
}

function test_client_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, robots_txt_handler).ts
    let mutable c = ts.client()
    let (r, mutable err) = c.get(ts.url)
    let mutable b: [byte] = nil
    if err == nil {
        (b, err) = pedantic_read_all(r.body)
        r.body.close()
    }
    if err != nil {
        t.common.error(err)
    } else {
        {
            let s = b as string
            if not strings::has_prefix(s, "User-agent:") {
                t.common.errorf("Incorrect page body (did not begin with User-agent): %q", s)
            }
        }
    }
}

export function test_client_head(t: &testing::T) {
    run(t, test_client_head_inner)
}

function test_client_head_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, robots_txt_handler)
    let (r, err) = cst.c.head(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, ok) = r.header["Last-Modified"]
        if not ok {
            t.common.error("Last-Modified header not found.")
        }
    }
}

struct RecordingTransport {
    req: &Request,
}

export function (mutable t: &RecordingTransport).round_trip(req: &Request) -> (&Response, Error) {
    t.req = req
    return (nil, errors::new("dummy impl"))
}

export function test_get_request_format(mutable t: &testing::T) {
    set_parallel(t)
    defer after_test(t)
    let mutable tr = &RecordingTransport {}
    let mutable client = &Client { transport: tr }
    let url = "http://dummy.faketld/"
    client.get(url)
    if tr.req.method != "GET" {
        t.common.errorf("expected method %q; got %q", "GET", tr.req.method)
    }
    if tr.req.url.string() != url {
        t.common.errorf("expected URL %q; got %q", url, tr.req.url.string())
    }
    if tr.req.header == nil {
        t.common.errorf("expected non-nil request Header")
    }
}

export function test_post_request_format(mutable t: &testing::T) {
    defer after_test(t)
    let mutable tr = &RecordingTransport {}
    let mutable client = &Client { transport: tr }
    let url = "http://dummy.faketld/"
    let json = "{\"key\":\"value\"}"
    let b = strings::new_reader(json)
    client.post(url, "application/json", b)
    if tr.req.method != "POST" {
        t.common.errorf("got method %q, want %q", tr.req.method, "POST")
    }
    if tr.req.url.string() != url {
        t.common.errorf("got URL %q, want %q", tr.req.url.string(), url)
    }
    if tr.req.header == nil {
        t.common.fatalf("expected non-nil request Header")
    }
    if tr.req.close {
        t.common.error("got Close true, want false")
    }
    {
        let g = tr.req.content_length
        let e = json.length() as int64
        if g != e {
            t.common.errorf("got ContentLength %d, want %d", g, e)
        }
    }
}

export function test_post_form_request_format(mutable t: &testing::T) {
    defer after_test(t)
    let mutable tr = &RecordingTransport {}
    let mutable client = &Client { transport: tr }
    let url_str = "http://dummy.faketld/"
    let form = url::Values::new()
    form.set("foo", "bar")
    form.add("foo", "bar2")
    form.set("bar", "baz")
    client.post_form(url_str, form)
    if tr.req.method != "POST" {
        t.common.errorf("got method %q, want %q", tr.req.method, "POST")
    }
    if tr.req.url.string() != url_str {
        t.common.errorf("got URL %q, want %q", tr.req.url.string(), url_str)
    }
    if tr.req.header == nil {
        t.common.fatalf("expected non-nil request Header")
    }
    {
        let g = tr.req.header.get("Content-Type")
        let e = "application/x-www-form-urlencoded"
        if g != e {
            t.common.errorf("got Content-Type %q, want %q", g, e)
        }
    }
    if tr.req.close {
        t.common.error("got Close true, want false")
    }
    let expected_body = "foo=bar&foo=bar2&bar=baz"
    let expected_body1 = "bar=baz&foo=bar&foo=bar2"
    {
        let g = tr.req.content_length
        let e = expected_body.length() as int64
        if g != e {
            t.common.errorf("got ContentLength %d, want %d", g, e)
        }
    }
    let (bodyb, err) = io::read_all(tr.req.body)
    if err != nil {
        t.common.fatalf("ReadAll on req.Body: %v", err)
    }
    {
        let g = bodyb as string
        if g != expected_body and g != expected_body1 {
            t.common.errorf("got body %q, want %q or %q", g, expected_body, expected_body1)
        }
    }
}

export function test_client_redirects(t: &testing::T) {
    run(t, test_client_redirects_inner)
}

function test_client_redirects_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts: &httptest::Server = nil
    ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        let (n, _) = strconv::atoi(r.form_value("n"))
        if n == 7 {
            {
                let g = r.referer()
                let e = ts.url + "/?n=6"
                if e != g {
                    t.common.errorf("on request ?n=7, expected referer of %q; got %q", e, g)
                }
            }
        }
        if n < 15 {
            redirect(w, r, fmt::sprintf("/?n=%d", n + 1), STATUS_TEMPORARY_REDIRECT)
            return
        }
        fmt::fprintf(w, "n=%d", n)
    } as HandlerFunc).ts
    let mutable c = ts.client()
    let (_, mutable err) = c.get(ts.url)
    {
        let e = "Get \"/?n=10\": stopped after 10 redirects"
        let g = fmt::sprintf("%v", err)
        if e != g {
            t.common.errorf("with default client Get, expected error %q, got %q", e, g)
        }
    }
    (_, err) = c.head(ts.url)
    {
        let e = "Head \"/?n=10\": stopped after 10 redirects"
        let g = fmt::sprintf("%v", err)
        if e != g {
            t.common.errorf("with default client Head, expected error %q, got %q", e, g)
        }
    }
    let (mutable greq, _) = new_request("GET", ts.url, nil)
    (_, err) = c.do(greq)
    {
        let e = "Get \"/?n=10\": stopped after 10 redirects"
        let g = fmt::sprintf("%v", err)
        if e != g {
            t.common.errorf("with default client Do, expected error %q, got %q", e, g)
        }
    }
    greq.method = ""
    (_, err) = c.do(greq)
    {
        let e = "Get \"/?n=10\": stopped after 10 redirects"
        let g = fmt::sprintf("%v", err)
        if e != g {
            t.common.errorf("with default client Do and empty Method, expected error %q, got %q", e, g)
        }
    }
    let mutable check_err: Error = nil
    let mutable last_via: [&Request] = nil
    let mutable last_req: &Request = nil
    c.check_redirect = function(req: &Request, via: [&Request]) -> Error {
        last_req = req
        last_via = via
        return check_err
    }
    let mutable res: &http::Response = nil
    (res, err) = c.get(ts.url)
    if err != nil {
        t.common.fatalf("Get error: %v", err)
    }
    res.body.close()
    let final_url = res.request.url.string()
    {
        let e = "<nil>"
        let g = fmt::sprintf("%v", err)
        if e != g {
            t.common.errorf("with custom client, expected error %q, got %q", e, g)
        }
    }
    if not strings::has_suffix(final_url, "/?n=15") {
        t.common.errorf("expected final url to end in /?n=15; got url %q", final_url)
    }
    {
        let e = 15
        let g = last_via.length()
        if e != g {
            t.common.errorf("expected lastVia to have contained %d elements; got %d", e, g)
        }
    }
    let (mutable creq, _) = new_request("HEAD", ts.url, nil)
    let cancel = Channel<struct {}>::new()
    creq.cancel = cancel
    {
        let (_, err) = c.do(creq)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if last_req == nil {
        t.common.fatal("didn't see redirect")
    }
    if last_req.cancel != cancel {
        t.common.errorf("expected lastReq to have the cancel channel set on the initial req")
    }
    check_err = errors::new("no redirects allowed")
    (res, err) = c.get(ts.url)
    {
        let (url_error, ok) = try_as<&url::ErrorValue>(err)
        if not ok or url_error.err != check_err {
            t.common.errorf("with redirects forbidden, expected a *url.Error with our 'no redirects allowed' error inside; got %#v (%q)", err, err)
        }
    }
    if res == nil {
        t.common.fatalf("Expected a non-nil Response on CheckRedirect failure (https://golang.org/issue/3795)")
    }
    res.body.close()
    if res.header.get("Location") == "" {
        t.common.errorf("no Location header in Response")
    }
}

// Tests that Client redirects' contexts are derived from the original request's context.
export function test_client_redirects_context(t: &testing::T) {
    run(t, test_client_redirects_context_inner)
}

function test_client_redirects_context_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        redirect(w, r, "/", STATUS_TEMPORARY_REDIRECT)
    } as HandlerFunc).ts
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable c = ts.client()
    c.check_redirect = function(mutable req: &Request, via: [&Request]) -> Error {
        cancel()
        wait race {
            req.context().done().receive() => {
                return nil
            }
            time::after(5 * time::SECOND).receive() => {
                return errors::new("redirected request's context never expired after root request canceled")
            }
        }
    }
    let (req, _) = new_request_with_context(ctx, "GET", ts.url, nil)
    let (_, err) = c.do(req)
    let (ue, ok) = try_as<&url::ErrorValue>(err)
    if not ok {
        t.common.fatalf("got error %T; want *url.Error", err)
    }
    if ue.err != context::canceled {
        t.common.errorf("url.Error.Err = %v; want %v", ue.err, context::canceled)
    }
}

struct RedirectTest {
    suffix: string,
    want: integer,
    redirect_body: string,
}

export function test_post_redirects(t: &testing::T) {
    let post_redirect_tests: [RedirectTest] = [
        RedirectTest { suffix: "/", want: 200, redirect_body: "first" },
        RedirectTest { suffix: "/?code=301&next=302", want: 200, redirect_body: "c301" },
        RedirectTest { suffix: "/?code=302&next=302", want: 200, redirect_body: "c302" },
        RedirectTest { suffix: "/?code=303&next=301", want: 200, redirect_body: "c303wc301" },
        RedirectTest { suffix: "/?code=304", want: 304, redirect_body: "c304" },
        RedirectTest { suffix: "/?code=305", want: 305, redirect_body: "c305" },
        RedirectTest { suffix: "/?code=307&next=303,308,302", want: 200, redirect_body: "c307" },
        RedirectTest { suffix: "/?code=308&next=302,301", want: 200, redirect_body: "c308" },
        RedirectTest { suffix: "/?code=404", want: 404, redirect_body: "c404" }
    ]
    let want_segments = [
        "POST / \"first\"", "POST /?code=301&next=302 \"c301\"", "GET /?code=302 \"\"",
        "GET / \"\"", "POST /?code=302&next=302 \"c302\"", "GET /?code=302 \"\"", "GET / \"\"",
        "POST /?code=303&next=301 \"c303wc301\"", "GET /?code=301 \"\"", "GET / \"\"",
        "POST /?code=304 \"c304\"", "POST /?code=305 \"c305\"",
        "POST /?code=307&next=303,308,302 \"c307\"", "POST /?code=303&next=308,302 \"c307\"",
        "GET /?code=308&next=302 \"\"", "GET /?code=302 \"\"", "GET / \"\"",
        "POST /?code=308&next=302,301 \"c308\"", "POST /?code=302&next=301 \"c308\"",
        "GET /?code=301 \"\"", "GET / \"\"", "POST /?code=404 \"c404\""
    ]
    let want = strings::join(want_segments, "\n")
    run(t, function(t: &testing::T, mode: TestMode) {
        test_redirects_by_method(t, mode, "POST", post_redirect_tests, want)
    }, http3_skipped_mode)
}

export function test_delete_redirects(t: &testing::T) {
    let delete_redirect_tests: [RedirectTest] = [
        RedirectTest { suffix: "/", want: 200, redirect_body: "first" },
        RedirectTest { suffix: "/?code=301&next=302,308", want: 200, redirect_body: "c301" },
        RedirectTest { suffix: "/?code=302&next=302", want: 200, redirect_body: "c302" },
        RedirectTest { suffix: "/?code=303", want: 200, redirect_body: "c303" },
        RedirectTest { suffix: "/?code=307&next=301,308,303,302,304", want: 304, redirect_body: "c307" },
        RedirectTest { suffix: "/?code=308&next=307", want: 200, redirect_body: "c308" },
        RedirectTest { suffix: "/?code=404", want: 404, redirect_body: "c404" }
    ]
    let want_segments = [
        "DELETE / \"first\"", "DELETE /?code=301&next=302,308 \"c301\"",
        "GET /?code=302&next=308 \"\"", "GET /?code=308 \"\"", "GET / \"\"",
        "DELETE /?code=302&next=302 \"c302\"", "GET /?code=302 \"\"", "GET / \"\"",
        "DELETE /?code=303 \"c303\"", "GET / \"\"",
        "DELETE /?code=307&next=301,308,303,302,304 \"c307\"",
        "DELETE /?code=301&next=308,303,302,304 \"c307\"", "GET /?code=308&next=303,302,304 \"\"",
        "GET /?code=303&next=302,304 \"\"", "GET /?code=302&next=304 \"\"", "GET /?code=304 \"\"",
        "DELETE /?code=308&next=307 \"c308\"", "DELETE /?code=307 \"c308\"", "DELETE / \"c308\"",
        "DELETE /?code=404 \"c404\""
    ]
    let want = strings::join(want_segments, "\n")
    run(t, function(t: &testing::T, mode: TestMode) {
        test_redirects_by_method(t, mode, "DELETE", delete_redirect_tests, want)
    }, http3_skipped_mode)
}

function test_redirects_by_method(mutable t: &testing::T, mode: TestMode, method: string, table: [RedirectTest], mutable want: string) {
    let mutable log = struct { export mutex: sync::Mutex, export buffer: bytes::Buffer } {}
    let mutable ts: &httptest::Server = nil
    ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        log.mutex.lock()
        let (slurp, _) = io::read_all(r.body)
        fmt::fprintf(&log.buffer, "%s %s %q", r.method, r.request_uri, slurp)
        {
            let cl = r.header.get("Content-Length")
            if r.method == "GET" and slurp.length() == 0 and (r.content_length != 0 or cl != "") {
                fmt::fprintf(&log.buffer, " (but with body=%T, content-length = %v, %q)", r.body, r.content_length, cl)
            }
        }
        log.buffer.write_byte('\n')
        log.mutex.unlock()
        let url_query = r.url.query()
        {
            let v = url_query.get("code")
            if v != "" {
                let mutable location = ts.url
                {
                    let final = url_query.get("next")
                    if final != "" {
                        let (first, rest, _) = strings::cut(final, ",")
                        location = fmt::sprintf("%s?code=%s", location, first)
                        if rest != "" {
                            location = fmt::sprintf("%s&next=%s", location, rest)
                        }
                    }
                }
                let (code, _) = strconv::atoi(v)
                if code / 100 == 3 {
                    w.header().set("Location", location)
                }
                w.write_header(code)
            }
        }
    } as HandlerFunc).ts
    let mutable c = ts.client()
    for tt in table {
        let content = tt.redirect_body
        let (mutable req, _) = new_request(method, ts.url + tt.suffix, strings::new_reader(content))
        req.get_body = function() -> (io::ReadCloser, Error) {
            return (io::nop_closer(strings::new_reader(content)), nil)
        }
        let (res, err) = c.do(req)
        if err != nil {
            t.common.fatal(err)
        }
        if res.status_code != tt.want {
            t.common.errorf("POST %s: status code = %d; want %d", tt.suffix, res.status_code, tt.want)
        }
    }
    log.mutex.lock()
    let mutable got = log.buffer.string()
    log.mutex.unlock()
    got = strings::trim_space(got)
    want = strings::trim_space(want)
    if got != want {
        let (got, want, lines) = remove_common_lines(got, want)
        t.common.errorf("Log differs after %d common lines.\n\nGot:\n%s\n\nWant:\n%s\n", lines, got, want)
    }
}

function remove_common_lines(mutable a: string, mutable b: string) -> (string, string, integer) {
    let mutable common_lines: integer = 0
    loop {
        let nl = strings::index_byte(a, '\n')
        if nl < 0 {
            return (a, b, common_lines)
        }
        let line = a[..<nl + 1]
        if not strings::has_prefix(b, line) {
            return (a, b, common_lines)
        }
        common_lines += 1
        a = a[line.length()..]
        b = b[line.length()..]
    }
}

export function test_client_redirect_use_response(t: &testing::T) {
    run(t, test_client_redirect_use_response_inner)
}

function test_client_redirect_use_response_inner(mutable t: &testing::T, mode: TestMode) {
    const BODY = "Hello, world."
    let mutable ts: &httptest::Server = nil
    ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if strings::contains(r.url.path, "/other") {
            io::write_string(w, "wrong body")
        } else {
            let mutable scheme = "http"
            if r.tls != nil {
                scheme = "https"
            }
            w.header().set("Location", fmt::sprintf("%s://%s/other", scheme, r.host))
            w.write_header(STATUS_FOUND)
            io::write_string(w, BODY)
        }
    } as HandlerFunc).ts
    let mutable c = ts.client()
    c.check_redirect = function(req: &Request, via: [&Request]) -> Error {
        if req.response == nil {
            t.common.error("expected non-nil Request.Response")
        }
        return err_use_last_response
    }
    let (res, mutable err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    if res.status_code != STATUS_FOUND {
        t.common.errorf("status = %d; want %d", res.status_code, STATUS_FOUND)
    }
    defer res.body.close()
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    if slurp as string != BODY {
        t.common.errorf("body = %q; want %q", slurp, BODY)
    }
}

// Issues 17773 and 49281: don't follow a 3xx if the response doesn't
// have a Location header.
export function test_client_redirect_no_location(t: &testing::T) {
    run(t, test_client_redirect_no_location_inner)
}

function test_client_redirect_no_location_inner(mutable t: &testing::T, mode: TestMode) {
    for code in [301, 308] {
        t.run(fmt::sprint(code), function(mutable t: &testing::T) {
            set_parallel(t)
            let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
                w.header().set("Foo", "Bar")
                w.write_header(code)
            } as HandlerFunc)
            let (res, err) = cst.c.get(cst.ts.url)
            if err != nil {
                t.common.fatal(err)
            }
            res.body.close()
            if res.status_code != code {
                t.common.errorf("status = %d; want %d", res.status_code, code)
            }
            {
                let got = res.header.get("Foo")
                if got != "Bar" {
                    t.common.errorf("Foo header = %q; want Bar", got)
                }
            }
        })
    }
}

// Don't follow a 307/308 if we can't resent the request body.
export function test_client_redirect308_no_get_body(t: &testing::T) {
    run(t, test_client_redirect308_no_get_body_inner)
}

function test_client_redirect308_no_get_body_inner(mutable t: &testing::T, mode: TestMode) {
    const FAKE_URL = "https://localhost:1234/"
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Location", FAKE_URL)
        w.write_header(308)
    } as HandlerFunc).ts
    let (mutable req, mutable err) = new_request("POST", ts.url, strings::new_reader("some body"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c = ts.client()
    req.get_body = nil
    let mutable res: &http::Response = nil
    (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    if res.status_code != 308 {
        t.common.errorf("status = %d; want %d", res.status_code, 308)
    }
    {
        let got = res.header.get("Location")
        if got != FAKE_URL {
            t.common.errorf("Location header = %q; want %q", got, FAKE_URL)
        }
    }
}

let expected_cookies: [&Cookie] = [&http::Cookie { "ChocolateChip", "tasty" }, &http::Cookie { "First", "Hit" }, &http::Cookie { "Second", "Hit" }]

let echo_cookies_redirect_handler = function(w: ResponseWriter, mutable r: &Request) {
    for cookie in r.cookies() {
        set_cookie(w, cookie)
    }
    if r.url.path == "/" {
        set_cookie(w, expected_cookies[1])
        redirect(w, r, "/second", STATUS_MOVED_PERMANENTLY)
    } else {
        set_cookie(w, expected_cookies[2])
        w.write("hello" as [byte])
    }
} as HandlerFunc

export function test_host_mismatch_cookies(t: &testing::T) {
    run(t, test_host_mismatch_cookies_inner)
}

function test_host_mismatch_cookies_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        for c in r.cookies() {
            c.value = "SetOnServer"
            set_cookie(w, c)
        }
    } as HandlerFunc).ts
    let (req_url, _) = url::parse(ts.url)
    let mutable host_url = *req_url
    host_url.host = "cookies.example.com"
    let mutable c = ts.client()
    c.jar = &TestJar {}
    c.jar.set_cookies(req_url, [&http::Cookie { "First", "SetOnClient" }])
    c.jar.set_cookies(&host_url, [&http::Cookie { "Second", "SetOnClient" }])
    let (mutable req, _) = new_request("GET", ts.url, no_body)
    req.host = host_url.host
    let (resp, err) = c.do(req)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    resp.body.close()
    match_returned_cookies(t, [&http::Cookie { "First", "SetOnClient" }], c.jar.cookies(req_url))
    match_returned_cookies(t, [&http::Cookie { "Second", "SetOnServer" }], c.jar.cookies(&host_url))
}

export function test_client_sends_cookie_from_jar(t: &testing::T) {
    defer after_test(t)
    let mutable tr = &RecordingTransport {}
    let mutable client = &Client { transport: tr }
    client.jar = &TestJar { per_url: ({string: [&Cookie]})::new() }
    let us = "http://dummy.faketld/"
    let (u, _) = url::parse(us)
    client.jar.set_cookies(u, expected_cookies)
    client.get(us)
    match_returned_cookies(t, expected_cookies, tr.req.cookies())
    client.head(us)
    match_returned_cookies(t, expected_cookies, tr.req.cookies())
    client.post(us, "text/plain", strings::new_reader("body"))
    match_returned_cookies(t, expected_cookies, tr.req.cookies())
    client.post_form(us, url::Values::new())
    match_returned_cookies(t, expected_cookies, tr.req.cookies())
    let (mutable req, _) = new_request("GET", us, nil)
    client.do(req)
    match_returned_cookies(t, expected_cookies, tr.req.cookies())
    (req, _) = new_request("POST", us, nil)
    client.do(req)
    match_returned_cookies(t, expected_cookies, tr.req.cookies())
}

// Just enough correctness for our redirect tests. Uses the URL.Host as the
// scope of all cookies.
export struct TestJar {
    m: sync::Mutex,
    per_url: {string: [&Cookie]},
}

export function (mutable j: &TestJar).set_cookies(u: &url::URL, cookies: [&Cookie]) {
    j.m.lock()
    defer j.m.unlock()
    if j.per_url == nil {
        j.per_url = ({string: [&Cookie]})::new()
    }
    j.per_url[u.host] = cookies
}

export function (mutable j: &TestJar).cookies(u: &url::URL) -> [&Cookie] {
    j.m.lock()
    defer j.m.unlock()
    return j.per_url[u.host]
}

export function test_redirect_cookies_jar(t: &testing::T) {
    run(t, test_redirect_cookies_jar_inner)
}

function test_redirect_cookies_jar_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts: &httptest::Server = nil
    ts = new_client_server_test(t, mode, echo_cookies_redirect_handler).ts
    let mutable c = ts.client()
    c.jar = &TestJar {}
    let (u, _) = url::parse(ts.url)
    c.jar.set_cookies(u, [expected_cookies[0]])
    let (mutable resp, err) = c.get(ts.url)
    if err != nil {
        t.common.fatalf("Get: %v", err)
    }
    resp.body.close()
    match_returned_cookies(t, expected_cookies, resp.cookies())
}

function match_returned_cookies(mutable t: &testing::T, expected: [&Cookie], given: [&Cookie]) {
    if given.length() != expected.length() {
        t.common.logf("Received cookies: %v", given)
        t.common.errorf("Expected %d cookies, got %d", expected.length(), given.length())
    }
    for ec in expected {
        let mutable found_c = false
        for c in given {
            if ec.name == c.name and ec.value == c.value {
                found_c = true
                break
            }
        }
        if not found_c {
            t.common.errorf("Missing cookie %v", ec)
        }
    }
}

export function test_jar_calls(t: &testing::T) {
    run(t, test_jar_calls_inner, [HTTP1_MODE])
}

function test_jar_calls_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let path_suffix = r.request_uri[1..]
        if r.request_uri == "/nosetcookie" {
            return
        }
        set_cookie(w, &Cookie { name: "name" + path_suffix, value: "val" + path_suffix })
        if r.request_uri == "/" {
            redirect(w, r, "http://secondhost.fake/secondpath", 302)
        }
    } as HandlerFunc).ts
    let mutable jar = &RecordingJar {}
    let mutable c = ts.client()
    c.jar = jar
    (assert_as<&Transport>(c.transport)).dial = function(_: string, _: string) -> (net::Conn, Error) {
        return net::dial("tcp", ts.listener.addr().string())
    }
    let (_, mutable err) = c.get("http://firsthost.fake/")
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = c.get("http://firsthost.fake/nosetcookie")
    if err != nil {
        t.common.fatal(err)
    }
    let got = jar.log.string()
    let want = "Cookies(\"http://firsthost.fake/\")\nSetCookie(\"http://firsthost.fake/\", [name=val])\nCookies(\"http://secondhost.fake/secondpath\")\nSetCookie(\"http://secondhost.fake/secondpath\", [namesecondpath=valsecondpath])\nCookies(\"http://firsthost.fake/nosetcookie\")\n"
    if got != want {
        t.common.errorf("Got Jar calls:\n%s\nWant:\n%s", got, want)
    }
}

// RecordingJar keeps a log of calls made to it, without
// tracking any cookies.
export struct RecordingJar {
    mu: sync::Mutex,
    log: bytes::Buffer,
}

export function (mutable j: &RecordingJar).set_cookies(u: &url::URL, cookies: [&Cookie]) {
    j.logf("SetCookie(%q, %v)\n", u, cookies)
}

export function (mutable j: &RecordingJar).cookies(u: &url::URL) -> [&Cookie] {
    j.logf("Cookies(%q)\n", u)
    return nil
}

function (mutable j: &RecordingJar).logf(format: string, args: [any]...) {
    j.mu.lock()
    defer j.mu.unlock()
    fmt::fprintf(&j.log, format, args...)
}

export function test_streaming_get(t: &testing::T) {
    run(t, test_streaming_get_inner)
}

function test_streaming_get_inner(mutable t: &testing::T, mode: TestMode) {
    let say = Channel<string>::new()
    let cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        (assert_as<Flusher>(w)).flush()
        for str in say {
            w.write(str as [byte])
            (assert_as<Flusher>(w)).flush()
        }
    } as HandlerFunc)
    let mutable c = cst.c
    let (res, mutable err) = c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let buf: [byte; 10] = ([byte; 10])::zero()
    for str in ["i", "am", "also", "known", "as", "comet"] {
        say.send(str)
        let (n, err) = io::read_full(res.body, buf[..<str.length()])
        if err != nil {
            t.common.fatalf("ReadFull on %q: %v", str, err)
        }
        if n != str.length() {
            t.common.fatalf("Receiving %q, only read %d bytes", str, n)
        }
        let got = buf[0..<n] as string
        if got != str {
            t.common.fatalf("Expected %q, got %q", str, got)
        }
    }
    say.close()
    (_, err) = io::read_full(res.body, buf[0..<1])
    if err != io::eof {
        t.common.fatalf("at end expected EOF, got %v", err)
    }
}

struct WriteCountingConn {
    export conn: net::Conn,
    count: &integer,
}

export function (self_recv: WriteCountingConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: WriteCountingConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: WriteCountingConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: WriteCountingConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: WriteCountingConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: WriteCountingConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: WriteCountingConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (mutable c: &WriteCountingConn).write(p: [byte]) -> (integer, Error) {
    *c.count += 1
    return c.conn.write(p)
}

// test_client_writes verifies that client requests are buffered and we
// don't send a TCP packet per line of the http request + body.
export function test_client_writes(t: &testing::T) {
    run(t, test_client_writes_inner, [HTTP1_MODE])
}

function test_client_writes_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc).ts
    let mutable writes = 0
    let dialer = function(netz: string, addr: string) -> (net::Conn, Error) {
        let (mutable c, err) = net::dial(netz, addr)
        if err == nil {
            c = &WriteCountingConn { conn: c, count: &writes }
        }
        return (c, err)
    }
    let mutable c = ts.client()
    (assert_as<&Transport>(c.transport)).dial = dialer
    let (_, mutable err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    if writes != 1 {
        t.common.errorf("Get request did %d Write calls, want 1", writes)
    }
    writes = 0
    (_, err) = c.post_form(ts.url, { "foo": ["bar"] })
    if err != nil {
        t.common.fatal(err)
    }
    if writes != 1 {
        t.common.errorf("Post request did %d Write calls, want 1", writes)
    }
}

export function test_client_insecure_transport(t: &testing::T) {
    run(t, test_client_insecure_transport_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_client_insecure_transport_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write("Hello" as [byte])
    } as HandlerFunc)
    let mutable ts = cst.ts
    let mutable err_log = &strings::Builder {}
    ts.config.error_log = log::new(err_log, "", 0)
    let mutable c = ts.client()
    for insecure in [true, false] {
        (assert_as<&Transport>(c.transport)).tls_client_config = &tls::Config { insecure_skip_verify: insecure, next_protos: cst.tr.tls_client_config.next_protos }
        let (req, _) = new_request("GET", ts.url, nil)
        req.header.set("Connection", "close")
        let (res, err) = c.do(req)
        if (err == nil) != insecure {
            t.common.errorf("insecure=%v: got unexpected err=%v", insecure, err)
        }
        if res != nil {
            res.body.close()
        }
    }
    cst.close()
    if not strings::contains(err_log.string(), "TLS handshake error") {
        t.common.errorf("expected an error log message containing 'TLS handshake error'; got %q", err_log)
    }
}

export function test_client_error_with_request_uri(mutable t: &testing::T) {
    defer after_test(t)
    let (mutable req, _) = new_request("GET", "http://localhost:1234/", nil)
    req.request_uri = "/this/field/is/illegal/and/should/error/"
    let (_, err) = default_client.do(req)
    if err == nil {
        t.common.fatalf("expected an error")
    }
    if not strings::contains(err.error(), "RequestURI") {
        t.common.errorf("wanted error mentioning RequestURI; got error: %v", err)
    }
}

export function test_client_with_correct_tls_server_name(t: &testing::T) {
    run(t, test_client_with_correct_tls_server_name_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_client_with_correct_tls_server_name_inner(mutable t: &testing::T, mode: TestMode) {
    const SERVER_NAME = "example.com"
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if r.tls.server_name != SERVER_NAME {
            t.common.errorf("expected client to set ServerName %q, got: %q", SERVER_NAME, r.tls.server_name)
        }
    } as HandlerFunc).ts
    let mutable c = ts.client()
    (assert_as<&Transport>(c.transport)).tls_client_config.server_name = SERVER_NAME
    {
        let (_, err) = c.get(ts.url)
        if err != nil {
            t.common.fatalf("expected successful TLS connection, got error: %v", err)
        }
    }
}

export function test_client_with_incorrect_tls_server_name(t: &testing::T) {
    run(t, test_client_with_incorrect_tls_server_name_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_client_with_incorrect_tls_server_name_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc)
    let mutable ts = cst.ts
    let mutable err_log = &strings::Builder {}
    ts.config.error_log = log::new(err_log, "", 0)
    let mutable c = ts.client()
    (assert_as<&Transport>(c.transport)).tls_client_config.server_name = "badserver"
    let (_, err) = c.get(ts.url)
    if err == nil {
        t.common.fatalf("expected an error")
    }
    if not strings::contains(err.error(), "127.0.0.1") or not strings::contains(err.error(), "badserver") {
        t.common.errorf("wanted error mentioning 127.0.0.1 and badserver; got error: %v", err)
    }
    cst.close()
    if not strings::contains(err_log.string(), "TLS handshake error") {
        t.common.errorf("expected an error log message containing 'TLS handshake error'; got %q", err_log)
    }
}

// Test for golang.org/issue/5829; the Transport should respect TLSClientConfig.ServerName
// when not empty.
// tls.Config.ServerName (non-empty, set to "example.com") takes
// precedence over "some-other-host.tld" which previously incorrectly
// took precedence. We don't actually connect to (or even resolve)
// "some-other-host.tld", though, because of the Transport.Dial hook.
// The httptest.Server has a cert with "example.com" as its name.
export function test_transport_uses_tls_config_server_name(t: &testing::T) {
    run(t, test_transport_uses_tls_config_server_name_inner, [HTTPS1_MODE, HTTP2_MODE])
}

function test_transport_uses_tls_config_server_name_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write("Hello" as [byte])
    } as HandlerFunc).ts
    let mutable c = ts.client()
    let mutable tr = assert_as<&Transport>(c.transport)
    tr.tls_client_config.server_name = "example.com"
    tr.dial = function(netw: string, addr: string) -> (net::Conn, Error) {
        return net::dial(netw, ts.listener.addr().string())
    }
    let (res, err) = c.get("https://some-other-host.tld/")
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}

export function test_response_sets_tls_connection_state(t: &testing::T) {
    run(t, test_response_sets_tls_connection_state_inner, [HTTPS1_MODE])
}

function test_response_sets_tls_connection_state_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write("Hello" as [byte])
    } as HandlerFunc).ts
    let mutable c = ts.client()
    let mutable tr = assert_as<&Transport>(c.transport)
    tr.tls_client_config.cipher_suites = [tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256]
    tr.tls_client_config.max_version = tls::VERSION_TLS12
    tr.dial = function(netw: string, addr: string) -> (net::Conn, Error) {
        return net::dial(netw, ts.listener.addr().string())
    }
    let (res, err) = c.get("https://example.com/")
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.tls == nil {
        t.common.fatal("Response didn't set TLS Connection State.")
    }
    {
        let got = res.tls.cipher_suite
        let want = tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256
        if got != want {
            t.common.errorf("TLS Cipher Suite = %d; want %d", got, want)
        }
    }
}

// Check that an HTTPS client can interpret a particular TLS error
// to determine that the server is speaking HTTP.
// See golang.org/issue/11111.
export function test_https_client_detects_http_server(t: &testing::T) {
    run(t, test_https_client_detects_http_server_inner, [HTTP1_MODE])
}

function test_https_client_detects_http_server_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
    } as HandlerFunc).ts
    ts.config.error_log = quiet_log
    let (_, err) = get(strings::replace(ts.url, "http", "https", 1))
    {
        let got = err.error()
        if not strings::contains(got, "HTTP response to HTTPS client") {
            t.common.fatalf("error = %q; want error indicating HTTP response to HTTPS request", got)
        }
    }
}

// Verify Response.ContentLength is populated. https://golang.org/issue/4126
export function test_client_head_content_length(t: &testing::T) {
    run(t, test_client_head_content_length_inner)
}

function test_client_head_content_length_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        {
            let v = r.form_value("cl")
            if v != "" {
                w.header().set("Content-Length", v)
            }
        }
    } as HandlerFunc)
    let tests: [struct { suffix: string, want: int64 }] = [struct { suffix: string, want: int64 } { suffix: "/?cl=1234", want: 1234 }, struct { suffix: string, want: int64 } { suffix: "/?cl=0", want: 0 }, struct { suffix: string, want: int64 } { suffix: "", want: -1 }]
    for tt in tests {
        let (req, _) = new_request("HEAD", cst.ts.url + tt.suffix, nil)
        let (res, mutable err) = cst.c.do(req)
        if err != nil {
            t.common.fatal(err)
        }
        if res.content_length != tt.want {
            t.common.errorf("Content-Length = %d; want %d", res.content_length, tt.want)
        }
        let mutable bs: [byte] = nil
        (bs, err) = io::read_all(res.body)
        if err != nil {
            t.common.fatal(err)
        }
        if bs.length() != 0 {
            t.common.errorf("Unexpected content: %q", bs)
        }
    }
}

export function test_empty_password_auth(t: &testing::T) {
    run(t, test_empty_password_auth_inner)
}

function test_empty_password_auth_inner(mutable t: &testing::T, mode: TestMode) {
    let gopher = "gopher"
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let auth = r.header.get("Authorization")
        if strings::has_prefix(auth, "Basic ") {
            let encoded = auth[6..]
            let (decoded, err) = base64::std_encoding.decode_string(encoded)
            if err != nil {
                t.common.fatal(err)
            }
            let expected = gopher + ":"
            let s = decoded as string
            if expected != s {
                t.common.errorf("Invalid Authorization header. Got %q, wanted %q", s, expected)
            }
        } else {
            t.common.errorf("Invalid auth %q", auth)
        }
    } as HandlerFunc).ts
    defer ts.close()
    let (mutable req, mutable err) = new_request("GET", ts.url, nil)
    if err != nil {
        t.common.fatal(err)
    }
    req.url.user = url::user(gopher)
    let mutable c = ts.client()
    let mutable resp: &http::Response = nil
    (resp, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer resp.body.close()
}

export function test_basic_auth(mutable t: &testing::T) {
    defer after_test(t)
    let mutable tr = &RecordingTransport {}
    let mutable client = &Client { transport: tr }
    let url = "http://My%20User:My%20Pass@dummy.faketld/"
    let expected = "My User:My Pass"
    client.get(url)
    if tr.req.method != "GET" {
        t.common.errorf("got method %q, want %q", tr.req.method, "GET")
    }
    if tr.req.url.string() != url {
        t.common.errorf("got URL %q, want %q", tr.req.url.string(), url)
    }
    if tr.req.header == nil {
        t.common.fatalf("expected non-nil request Header")
    }
    let auth = tr.req.header.get("Authorization")
    if strings::has_prefix(auth, "Basic ") {
        let encoded = auth[6..]
        let (decoded, err) = base64::std_encoding.decode_string(encoded)
        if err != nil {
            t.common.fatal(err)
        }
        let s = decoded as string
        if expected != s {
            t.common.errorf("Invalid Authorization header. Got %q, wanted %q", s, expected)
        }
    } else {
        t.common.errorf("Invalid auth %q", auth)
    }
}

export function test_basic_auth_headers_preserved(mutable t: &testing::T) {
    defer after_test(t)
    let mutable tr = &RecordingTransport {}
    let mutable client = &Client { transport: tr }
    let url = "http://My%20User@dummy.faketld/"
    let (mutable req, err) = new_request("GET", url, nil)
    if err != nil {
        t.common.fatal(err)
    }
    req.set_basic_auth("My User", "My Pass")
    let expected = "My User:My Pass"
    client.do(req)
    if tr.req.method != "GET" {
        t.common.errorf("got method %q, want %q", tr.req.method, "GET")
    }
    if tr.req.url.string() != url {
        t.common.errorf("got URL %q, want %q", tr.req.url.string(), url)
    }
    if tr.req.header == nil {
        t.common.fatalf("expected non-nil request Header")
    }
    let auth = tr.req.header.get("Authorization")
    if strings::has_prefix(auth, "Basic ") {
        let encoded = auth[6..]
        let (decoded, err) = base64::std_encoding.decode_string(encoded)
        if err != nil {
            t.common.fatal(err)
        }
        let s = decoded as string
        if expected != s {
            t.common.errorf("Invalid Authorization header. Got %q, wanted %q", s, expected)
        }
    } else {
        t.common.errorf("Invalid auth %q", auth)
    }
}

export function test_strip_password_from_error(mutable t: &testing::T) {
    let mutable client = &Client { transport: &RecordingTransport {} }
    let test_cases: [struct { desc: string, in: string, out: string }] = [struct { desc: string, in: string, out: string } { desc: "Strip password from error message", in: "http://user:password@dummy.faketld/", out: "Get \"http://user:***@dummy.faketld/\": dummy impl" }, struct { desc: string, in: string, out: string } { desc: "Don't Strip password from domain name", in: "http://user:password@password.faketld/", out: "Get \"http://user:***@password.faketld/\": dummy impl" }, struct { desc: string, in: string, out: string } { desc: "Don't Strip password from path", in: "http://user:password@dummy.faketld/password", out: "Get \"http://user:***@dummy.faketld/password\": dummy impl" }, struct { desc: string, in: string, out: string } { desc: "Strip escaped password", in: "http://user:pa%2Fssword@dummy.faketld/", out: "Get \"http://user:***@dummy.faketld/\": dummy impl" }]
    for t_c in test_cases {
        t.run(t_c.desc, function(mutable t: &testing::T) {
            let (_, err) = client.get(t_c.in)
            if err.error() != t_c.out {
                t.common.errorf("Unexpected output for %q: expected %q, actual %q", t_c.in, t_c.out, err.error())
            }
        })
    }
}

export function test_client_timeout(t: &testing::T) {
    run(t, test_client_timeout_inner, http3_skipped_mode)
}

function test_client_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable mu = sync::Mutex {}
    let mutable nonce: string = ""
    let mutable saw_slow_nonce: boolean = false
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        _ = r.parse_form()
        if r.url.path == "/" {
            redirect(w, r, "/slow?nonce=" + r.form.get("nonce"), STATUS_FOUND)
            return
        }
        if r.url.path == "/slow" {
            mu.lock()
            if r.form.get("nonce") == nonce {
                saw_slow_nonce = true
            } else {
                t.common.logf("mismatched nonce: received %s, want %s", r.form.get("nonce"), nonce)
            }
            mu.unlock()
            w.write("Hello" as [byte])
            (assert_as<Flusher>(w)).flush()
            r.context().done().receive()
            return
        }
    } as HandlerFunc)
    let mutable timeout = 10 * time::MILLISECOND
    let mutable next_nonce = 0
    loop {
        if timeout <= 0 {
            t.common.fatalf("timeout overflow")
        }
        {
            let (deadline, ok) = t.deadline()
            if ok and not time::now().add(timeout).before(deadline) {
                t.common.fatalf("failed to produce expected timeout before test deadline")
            }
        }
        t.common.logf("attempting test with timeout %v", timeout)
        cst.c.timeout = timeout
        mu.lock()
        nonce = fmt::sprint(next_nonce)
        next_nonce += 1
        saw_slow_nonce = false
        mu.unlock()
        let (res, mutable err) = cst.c.get(cst.ts.url + "/?nonce=" + nonce)
        if err != nil {
            if strings::contains(err.error(), "Client.Timeout") {
                t.common.logf("timeout before response received")
                timeout *= 2
                continue
            }
            if runtime::GOOS == "windows" and runtime::GOARCH == "arm64" {
                testenv::skip_flaky(t, 43120)
            }
            t.common.fatal(err)
        }
        mu.lock()
        let mutable ok = saw_slow_nonce
        mu.unlock()
        if not ok {
            t.common.fatal("handler never got /slow request, but client returned response")
        }
        (_, err) = io::read_all(res.body)
        res.body.close()
        if err == nil {
            t.common.fatal("expected error from ReadAll")
        }
        let mutable ne: net::ErrorValue = nil
        (ne, ok) = try_as<net::ErrorValue>(err)
        if not ok {
            t.common.errorf("error value from ReadAll was %T; expected some net.Error", err)
        } else if not ne.timeout() {
            t.common.errorf("net.Error.Timeout = false; want true")
        }
        if not errors::is(err, context::deadline_exceeded) {
            t.common.errorf("ReadAll error = %q; expected some context.DeadlineExceeded", err)
        }
        {
            let got = ne.error()
            if not strings::contains(got, "(Client.Timeout") {
                if runtime::GOOS == "windows" and runtime::GOARCH == "arm64" {
                    testenv::skip_flaky(t, 43120)
                }
                t.common.errorf("error string = %q; missing timeout substring", got)
            }
        }
        break
        timeout *= 2
    }
}

// Client.Timeout firing before getting to the body
export function test_client_timeout_headers(t: &testing::T) {
    run(t, test_client_timeout_headers_inner)
}

function test_client_timeout_headers_inner(mutable t: &testing::T, mode: TestMode) {
    let donec = Channel<boolean>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        donec.receive()
    } as HandlerFunc, opt_quiet_log)
    defer function() {
        donec.send(true)
    }()
    cst.c.timeout = 5 * time::MILLISECOND
    let (res, err) = cst.c.get(cst.ts.url)
    if err == nil {
        res.body.close()
        t.common.fatal("got response from Get; expected error")
    }
    {
        let (_, ok) = try_as<&url::ErrorValue>(err)
        if not ok {
            t.common.fatalf("Got error of type %T; want *url.Error", err)
        }
    }
    let (ne, ok) = try_as<net::ErrorValue>(err)
    if not ok {
        t.common.fatalf("Got error of type %T; want some net.Error", err)
    }
    if not ne.timeout() {
        t.common.error("net.Error.Timeout = false; want true")
    }
    if not errors::is(err, context::deadline_exceeded) {
        t.common.errorf("ReadAll error = %q; expected some context.DeadlineExceeded", err)
    }
    {
        let got = ne.error()
        if not strings::contains(got, "Client.Timeout exceeded") {
            if runtime::GOOS == "windows" and runtime::GOARCH == "arm64" {
                testenv::skip_flaky(t, 43120)
            }
            t.common.errorf("error string = %q; missing timeout substring", got)
        }
    }
}

// Issue 16094: if Client.Timeout is set but not hit, a Timeout error shouldn't be
// returned.
export function test_client_timeout_cancel(t: &testing::T) {
    run(t, test_client_timeout_cancel_inner, http3_skipped_mode)
}

function test_client_timeout_cancel_inner(mutable t: &testing::T, mode: TestMode) {
    let test_done = Channel<struct {}>::new()
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        (assert_as<Flusher>(w)).flush()
        test_done.receive()
    } as HandlerFunc)
    defer test_done.close()
    cst.c.timeout = 1 * time::HOUR
    let (mutable req, _) = new_request("GET", cst.ts.url, nil)
    req.cancel = ctx.done()
    let (res, mutable err) = cst.c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    cancel()
    (_, err) = io::copy(io::discard, res.body)
    if err != export_err_request_canceled {
        t.common.fatalf("error = %v; want errRequestCanceled", err)
    }
}

// Issue 49366: if Client.Timeout is set but not hit, no error should be returned.
export function test_client_timeout_does_not_expire(t: &testing::T) {
    run(t, test_client_timeout_does_not_expire_inner)
}

function test_client_timeout_does_not_expire_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write("body" as [byte])
    } as HandlerFunc)
    cst.c.timeout = 1 * time::HOUR
    let (req, _) = new_request("GET", cst.ts.url, nil)
    let (res, mutable err) = cst.c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    {
        (_, err) = io::copy(io::discard, res.body)
        if err != nil {
            t.common.fatalf("io.Copy(io.Discard, res.Body) = %v, want nil", err)
        }
    }
    {
        err = res.body.close()
        if err != nil {
            t.common.fatalf("res.Body.Close() = %v, want nil", err)
        }
    }
}

export function test_client_redirect_eats_body_h1(t: &testing::T) {
    run(t, test_client_redirect_eats_body)
}

function test_client_redirect_eats_body(mutable t: &testing::T, mode: TestMode) {
    let saw = Channel<string>::new(2)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        saw.send(r.remote_addr)
        if r.url.path == "/" {
            redirect(w, r, "/foo", STATUS_FOUND)
        }
    } as HandlerFunc)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = io::read_all(res.body)
    res.body.close()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable first: string = ""
    wait race {
        first = saw.receive() => {
        }
        _ => {
            t.common.fatal("server didn't see a request")
        }
    }
    let mutable second: string = ""
    wait race {
        second = saw.receive() => {
        }
        _ => {
            t.common.fatal("server didn't see a second request")
        }
    }
    if first != second {
        t.common.fatal("server saw different client ports before & after the redirect")
    }
}

// EofReaderFunc is an io.Reader that runs itself, and then returns io.EOF.
type EofReaderFunc = () -> unit

export function (f: EofReaderFunc).read(p: [byte]) -> (integer, Error) {
    f()
    return (0, io::eof)
}

export function test_referer(mutable t: &testing::T) {
    let tests: [struct { last_req: string, new_req: string, explicit_ref: string, want: string }] = [struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "http://gopher@test.com", new_req: "http://link.com", want: "http://test.com" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "https://gopher@test.com", new_req: "https://link.com", want: "https://test.com" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "http://gopher:go@test.com", new_req: "http://link.com", want: "http://test.com" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "https://gopher:go@test.com", new_req: "https://link.com", want: "https://test.com" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "http://test.com", new_req: "http://link.com", want: "http://test.com" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "https://test.com", new_req: "https://link.com", want: "https://test.com" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "https://test.com", new_req: "http://link.com", want: "" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } { last_req: "https://gopher:go@test.com", new_req: "http://link.com", want: "" }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } {
        last_req: "https://test.com",
        new_req: "http://link.com",
        explicit_ref: "https://foo.com",
        want: "",
    }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } {
        last_req: "https://gopher:go@test.com",
        new_req: "http://link.com",
        explicit_ref: "https://foo.com",
        want: "",
    }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } {
        last_req: "https://test.com",
        new_req: "https://link.com",
        explicit_ref: "https://foo.com",
        want: "https://foo.com",
    }, struct { last_req: string, new_req: string, explicit_ref: string, want: string } {
        last_req: "https://gopher:go@test.com",
        new_req: "https://link.com",
        explicit_ref: "https://foo.com",
        want: "https://foo.com",
    }]
    for tt in tests {
        let (l, mutable err) = url::parse(tt.last_req)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable n: &url::URL = nil
        (n, err) = url::parse(tt.new_req)
        if err != nil {
            t.common.fatal(err)
        }
        let r = export_referer_for_url(l, n, tt.explicit_ref)
        if r != tt.want {
            t.common.errorf("refererForURL(%q, %q) = %q; want %q", tt.last_req, tt.new_req, r, tt.want)
        }
    }
}

// Issue15577Tripper returns a Response with a redirect response
// header and doesn't populate its Response.Request field.
struct Issue15577Tripper {}

export function (Issue15577Tripper).round_trip(_: &Request) -> (&Response, Error) {
    let resp = &Response { status_code: 303, header: { "Location": ["http://www.example.com/"] }, body: io::nop_closer(strings::new_reader("")) }
    return (resp, nil)
}

// Issue 15577: don't assume the roundtripper's response populates its Request field.
export function test_client_redirect_response_without_request(t: &testing::T) {
    let mutable c = &Client { check_redirect: function(_: &Request, _: [&Request]) -> Error {
        return fmt::errorf("no redirects!")
    }, transport: Issue15577Tripper {} }
    c.get("http://dummy.tld")
}

// Issue 4800: copy (some) headers when Client follows a redirect.
// Issue 35104: Since both URLs have the same host (localhost)
// but different ports, sensitive headers like Cookie and Authorization
// are preserved.
export function test_client_copy_headers_on_redirect(t: &testing::T) {
    run(t, test_client_copy_headers_on_redirect_inner, http3_skipped_mode)
}

function test_client_copy_headers_on_redirect_inner(mutable t: &testing::T, mode: TestMode) {
    const UA = "some-agent/1.2"
    const XFOO = "foo-val"
    let mutable ts2_url: string = ""
    let mutable ts1 = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let want = {
            "User-Agent": [UA],
            "X-Foo": [XFOO],
            "Referer": [ts2_url],
            "Accept-Encoding": ["gzip"],
            "Cookie": ["foo=bar"],
            "Authorization": ["secretpassword"],
        }
        if not reflect::deep_equal(r.header, want) {
            t.common.errorf("Request.Header = %#v; want %#v", r.header, want)
        }
        if t.common.failed() {
            w.header().set("Result", "got errors")
        } else {
            w.header().set("Result", "ok")
        }
    } as HandlerFunc).ts
    let ts2 = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        redirect(w, r, ts1.url, STATUS_FOUND)
    } as HandlerFunc).ts
    ts2_url = ts2.url
    let mutable c = ts1.client()
    c.check_redirect = function(r: &Request, via: [&Request]) -> Error {
        let want = {
            "User-Agent": [UA],
            "X-Foo": [XFOO],
            "Referer": [ts2_url],
            "Cookie": ["foo=bar"],
            "Authorization": ["secretpassword"],
        }
        if not reflect::deep_equal(r.header, want) {
            t.common.errorf("CheckRedirect Request.Header = %#v; want %#v", r.header, want)
        }
        return nil
    }
    let (req, _) = new_request("GET", ts2.url, nil)
    req.header.add("User-Agent", UA)
    req.header.add("X-Foo", XFOO)
    req.header.add("Cookie", "foo=bar")
    req.header.add("Authorization", "secretpassword")
    let (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.status_code != 200 {
        t.common.fatal(res.status)
    }
    {
        let got = res.header.get("Result")
        if got != "ok" {
            t.common.errorf("result = %q; want ok", got)
        }
    }
}

// Issue #70530: Once we strip a header on a redirect to a different host,
// the header should stay stripped across any further redirects.
export function test_client_strip_headers_on_repeated_redirect(t: &testing::T) {
    run(t, test_client_strip_headers_on_repeated_redirect_inner, http3_skipped_mode)
}

function test_client_strip_headers_on_repeated_redirect_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable proto: string = ""
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if r.host + r.url.path != "a.example.com/" {
            {
                let h = r.header.get("Authorization")
                if h != "" {
                    t.common.errorf("on request to %v%v, Authorization=%q, want no header", r.host, r.url.path, h)
                } else {
                    {
                        let h = r.header.get("Proxy-Authorization")
                        if h != "" {
                            t.common.errorf("on request to %v%v, Proxy-Authorization=%q, want no header", r.host, r.url.path, h)
                        }
                    }
                }
            }
        }
        when r.host + r.url.path is {
            "a.example.com/" => {
                redirect(w, r, proto + "://b.example.com/", STATUS_FOUND)
            }
            "b.example.com/" => {
                redirect(w, r, proto + "://b.example.com/redirect", STATUS_FOUND)
            }
            "b.example.com/redirect" => {
                redirect(w, r, proto + "://a.example.com/redirect", STATUS_FOUND)
            }
            "a.example.com/redirect" => {
                w.header().set("X-Done", "true")
            }
            _ => {
                t.common.errorf("unexpected request to %v", r.url)
            }
        }
    } as HandlerFunc).ts
    (proto, _, _) = strings::cut(ts.url, ":")
    let mutable c = ts.client()
    (assert_as<&Transport>(c.transport)).dial = function(_: string, _: string) -> (net::Conn, Error) {
        return net::dial("tcp", ts.listener.addr().string())
    }
    let (req, _) = new_request("GET", proto + "://a.example.com/", nil)
    req.header.add("Cookie", "foo=bar")
    req.header.add("Authorization", "secretpassword")
    req.header.add("Proxy-Authorization", "secretpassword")
    let (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.header.get("X-Done") != "true" {
        t.common.fatalf("response missing expected header: X-Done=true")
    }
}

export function test_client_strip_headers_on_post_to_get_redirect(t: &testing::T) {
    run(t, test_client_strip_headers_on_post_to_get_redirect_inner)
}

function test_client_strip_headers_on_post_to_get_redirect_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if r.method == "POST" {
            redirect(w, r, "/redirected", STATUS_FOUND)
            return
        } else if r.method != "GET" {
            t.common.errorf("unexpected request method: %v", r.method)
            return
        }
        for (key, val) in r.header {
            if strings::has_prefix(key, "Content-") {
                t.common.errorf("unexpected request body header after redirect: %v: %v", key, val)
            }
        }
    } as HandlerFunc).ts
    let mutable c = ts.client()
    let (req, _) = new_request("POST", ts.url, strings::new_reader("hello world"))
    req.header.set("Content-Encoding", "a")
    req.header.set("Content-Language", "b")
    req.header.set("Content-Length", "c")
    req.header.set("Content-Type", "d")
    let (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
}

// Issue 22233: copy host when Client follows a relative redirect.
export function test_client_copy_host_on_redirect(t: &testing::T) {
    run(t, test_client_copy_host_on_redirect_inner)
}

function test_client_copy_host_on_redirect_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable virtual = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        t.common.errorf("Virtual host received request %v", r.url)
        w.write_header(403)
        io::write_string(w, "should not see this response")
    } as HandlerFunc).ts
    defer virtual.close()
    let mutable virtual_host = strings::trim_prefix(virtual.url, "http://")
    virtual_host = strings::trim_prefix(virtual_host, "https://")
    t.common.logf("Virtual host is %v", virtual_host)
    // Actual hostname: should not receive any request.
    const WANT_BODY = "response body"
    let mutable ts_url: string = ""
    let mutable ts_host: string = ""
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        when r.url.path is {
            "/" => {
                if r.host != virtual_host {
                    t.common.errorf("Serving /: Request.Host = %#v; want %#v", r.host, virtual_host)
                    w.write_header(404)
                    return
                }
                w.header().set("Location", "/hop")
                w.write_header(302)
            }
            "/hop" => {
                if r.host != virtual_host {
                    t.common.errorf("Serving /hop: Request.Host = %#v; want %#v", r.host, virtual_host)
                    w.write_header(404)
                    return
                }
                w.header().set("Location", ts_url + "/final")
                w.write_header(302)
            }
            "/final" => {
                if r.host != ts_host {
                    t.common.errorf("Serving /final: Request.Host = %#v; want %#v", r.host, ts_host)
                    w.write_header(404)
                    return
                }
                w.write_header(200)
                io::write_string(w, WANT_BODY)
            }
            _ => {
                t.common.errorf("Serving unexpected path %q", r.url.path)
                w.write_header(404)
            }
        }
    } as HandlerFunc).ts
    ts_url = ts.url
    ts_host = strings::trim_prefix(ts.url, "http://")
    ts_host = strings::trim_prefix(ts_host, "https://")
    t.common.logf("Server host is %v", ts_host)
    let mutable c = ts.client()
    let (mutable req, _) = new_request("GET", ts.url, nil)
    req.host = virtual_host
    let (resp, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer resp.body.close()
    if resp.status_code != 200 {
        t.common.fatal(resp.status)
    }
    {
        let (got, err) = io::read_all(resp.body)
        if err != nil or got as string != WANT_BODY {
            t.common.errorf("body = %q; want %q", got, WANT_BODY)
        }
    }
}

// Issue 17494: cookies should be altered when Client follows redirects.
export function test_client_alters_cookies_on_redirect(t: &testing::T) {
    run(t, test_client_alters_cookies_on_redirect_inner)
}

function test_client_alters_cookies_on_redirect_inner(mutable t: &testing::T, mode: TestMode) {
    let cookie_map = function(cs: [&Cookie]) -> {string: [string]} {
        let mutable m = ({string: [string]})::new()
        for c in cs {
            m[c.name] = m[c.name].appending(c.value)
        }
        return m
    }
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        let mutable want: {string: [string]} = nil
        let got = cookie_map(r.cookies())
        let (c, _) = r.cookie("Cycle")
        when c.value is {
            "0" => {
                want = {
                    "Cookie1": ["OldValue1a", "OldValue1b"],
                    "Cookie2": ["OldValue2"],
                    "Cookie3": ["OldValue3a", "OldValue3b"],
                    "Cookie4": ["OldValue4"],
                    "Cycle": ["0"],
                }
                set_cookie(w, &Cookie { name: "Cycle", value: "1", path: "/" })
                set_cookie(w, &Cookie { name: "Cookie2", path: "/", max_age: -1 })
                redirect(w, r, "/", STATUS_FOUND)
            }
            "1" => {
                want = {
                    "Cookie1": ["OldValue1a", "OldValue1b"],
                    "Cookie3": ["OldValue3a", "OldValue3b"],
                    "Cookie4": ["OldValue4"],
                    "Cycle": ["1"],
                }
                set_cookie(w, &Cookie { name: "Cycle", value: "2", path: "/" })
                set_cookie(w, &Cookie { name: "Cookie3", value: "NewValue3", path: "/" })
                set_cookie(w, &Cookie { name: "Cookie4", value: "NewValue4", path: "/" })
                redirect(w, r, "/", STATUS_FOUND)
            }
            "2" => {
                want = {
                    "Cookie1": ["OldValue1a", "OldValue1b"],
                    "Cookie3": ["NewValue3"],
                    "Cookie4": ["NewValue4"],
                    "Cycle": ["2"],
                }
                set_cookie(w, &Cookie { name: "Cycle", value: "3", path: "/" })
                set_cookie(w, &Cookie { name: "Cookie5", value: "NewValue5", path: "/" })
                redirect(w, r, "/", STATUS_FOUND)
            }
            "3" => {
                want = {
                    "Cookie1": ["OldValue1a", "OldValue1b"],
                    "Cookie3": ["NewValue3"],
                    "Cookie4": ["NewValue4"],
                    "Cookie5": ["NewValue5"],
                    "Cycle": ["3"],
                }
            }
            _ => {
                t.common.errorf("unexpected redirect cycle")
                return
            }
        }
        if not reflect::deep_equal(got, want) {
            t.common.errorf("redirect %s, Cookie = %v, want %v", c.value, got, want)
        }
    } as HandlerFunc).ts
    let (mutable jar, _) = cookiejar::new(nil)
    let mutable c = ts.client()
    c.jar = jar
    let (u, _) = url::parse(ts.url)
    let (mutable req, _) = new_request("GET", ts.url, nil)
    req.add_cookie(&Cookie { name: "Cookie1", value: "OldValue1a" })
    req.add_cookie(&Cookie { name: "Cookie1", value: "OldValue1b" })
    req.add_cookie(&Cookie { name: "Cookie2", value: "OldValue2" })
    req.add_cookie(&Cookie { name: "Cookie3", value: "OldValue3a" })
    req.add_cookie(&Cookie { name: "Cookie3", value: "OldValue3b" })
    jar.set_cookies(u, [&http::Cookie { "Cookie4", "OldValue4", "/" }])
    jar.set_cookies(u, [&http::Cookie { "Cycle", "0", "/" }])
    let (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.status_code != 200 {
        t.common.fatal(res.status)
    }
}

// Part of Issue 4800
export function test_should_copy_header_on_redirect(mutable t: &testing::T) {
    let tests: [struct { initial_url: string, dest_url: string, want: boolean }] = [
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://bar.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://bar.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://bar.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "https://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:1234/", dest_url: "http://foo.com:4321/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://bar.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://[::1%25.foo.com]/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://sub.foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://notfoo.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "https://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:80/", dest_url: "http://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:80/", dest_url: "http://sub.foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:443/", dest_url: "https://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:443/", dest_url: "https://sub.foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:1234/", dest_url: "http://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://sub.foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "http://notfoo.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com/", dest_url: "https://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:80/", dest_url: "http://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:80/", dest_url: "http://sub.foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:443/", dest_url: "https://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:443/", dest_url: "https://sub.foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foo.com:1234/", dest_url: "http://foo.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://foobar.com/", dest_url: "http://fooBAR.com/", want: true },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://example.com/", dest_url: "http://evil。example.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://example.com/", dest_url: "http://ｅxample.com/", want: false },
        struct { initial_url: string, dest_url: string, want: boolean } { initial_url: "http://süb.example.com/", dest_url: "http://sÜb.example.com/", want: false }
    ]
    for (i, tt) in tests {
        let (u0, mutable err) = url::parse(tt.initial_url)
        if err != nil {
            t.common.errorf("%d. initial URL %q parse error: %v", i, tt.initial_url, err)
            continue
        }
        let mutable u1: &url::URL = nil
        (u1, err) = url::parse(tt.dest_url)
        if err != nil {
            t.common.errorf("%d. dest URL %q parse error: %v", i, tt.dest_url, err)
            continue
        }
        let got = export_should_copy_header_on_redirect(u0, u1)
        if got != tt.want {
            t.common.errorf("%d. shouldCopyHeaderOnRedirect(%q => %q) = %v; want %v", i, tt.initial_url, tt.dest_url, got, tt.want)
        }
    }
}

export function test_client_redirect_types(t: &testing::T) {
    run(t, test_client_redirect_types_inner)
}

function test_client_redirect_types_inner(mutable t: &testing::T, mode: TestMode) {
    let tests: [struct { method: string, server_status: integer, want_method: string }; 30] = [
        struct { method: string, server_status: integer, want_method: string } { method: "POST", server_status: 301, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "POST", server_status: 302, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "POST", server_status: 303, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "POST", server_status: 307, want_method: "POST" },
        struct { method: string, server_status: integer, want_method: string } { method: "POST", server_status: 308, want_method: "POST" },
        struct { method: string, server_status: integer, want_method: string } { method: "HEAD", server_status: 301, want_method: "HEAD" },
        struct { method: string, server_status: integer, want_method: string } { method: "HEAD", server_status: 302, want_method: "HEAD" },
        struct { method: string, server_status: integer, want_method: string } { method: "HEAD", server_status: 303, want_method: "HEAD" },
        struct { method: string, server_status: integer, want_method: string } { method: "HEAD", server_status: 307, want_method: "HEAD" },
        struct { method: string, server_status: integer, want_method: string } { method: "HEAD", server_status: 308, want_method: "HEAD" },
        struct { method: string, server_status: integer, want_method: string } { method: "GET", server_status: 301, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "GET", server_status: 302, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "GET", server_status: 303, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "GET", server_status: 307, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "GET", server_status: 308, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "DELETE", server_status: 301, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "DELETE", server_status: 302, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "DELETE", server_status: 303, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "DELETE", server_status: 307, want_method: "DELETE" },
        struct { method: string, server_status: integer, want_method: string } { method: "DELETE", server_status: 308, want_method: "DELETE" },
        struct { method: string, server_status: integer, want_method: string } { method: "PUT", server_status: 301, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "PUT", server_status: 302, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "PUT", server_status: 303, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "PUT", server_status: 307, want_method: "PUT" },
        struct { method: string, server_status: integer, want_method: string } { method: "PUT", server_status: 308, want_method: "PUT" },
        struct { method: string, server_status: integer, want_method: string } { method: "MADEUPMETHOD", server_status: 301, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "MADEUPMETHOD", server_status: 302, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "MADEUPMETHOD", server_status: 303, want_method: "GET" },
        struct { method: string, server_status: integer, want_method: string } { method: "MADEUPMETHOD", server_status: 307, want_method: "MADEUPMETHOD" },
        struct { method: string, server_status: integer, want_method: string } { method: "MADEUPMETHOD", server_status: 308, want_method: "MADEUPMETHOD" }
    ]
    let handlerc = Channel<HandlerFunc>::new(1)
    let mutable ts = new_client_server_test(t, mode, function(rw: ResponseWriter, req: &Request) {
        let h = handlerc.receive()
        h(rw, req)
    } as HandlerFunc).ts
    let mutable c = ts.client()
    for (i, tt) in tests {
        handlerc.send(function(w: ResponseWriter, r: &Request) {
            w.header().set("Location", ts.url)
            w.write_header(tt.server_status)
        })
        let (req, mutable err) = new_request(tt.method, ts.url, nil)
        if err != nil {
            t.common.errorf("#%d: NewRequest: %v", i, err)
            continue
        }
        c.check_redirect = function(req: &Request, via: [&Request]) -> Error {
            {
                let got = req.method
                let want = tt.want_method
                if got != want {
                    return fmt::errorf("#%d: got next method %q; want %q", i, got, want)
                }
            }
            handlerc.send(function(rw: ResponseWriter, req: &Request) {
            })
            return nil
        }
        let mutable res: &http::Response = nil
        (res, err) = c.do(req)
        if err != nil {
            t.common.errorf("#%d: Response: %v", i, err)
            continue
        }
        res.body.close()
    }
}

// Issue18239Body is an io.ReadCloser for TestTransportBodyReadError.
// Its Read returns readErr and increments *readCalls atomically.
// Its Close returns nil and increments *closeCalls atomically.
struct Issue18239Body {
    read_calls: &int32,
    close_calls: &int32,
    read_err: Error,
}

export function (b: Issue18239Body).read(_: [byte]) -> (integer, Error) {
    atomic::add_int32(b.read_calls, 1)
    return (0, b.read_err)
}

export function (b: Issue18239Body).close() -> Error {
    atomic::add_int32(b.close_calls, 1)
    return nil
}

// Issue 18239: make sure the Transport doesn't retry requests with bodies
// if Request.GetBody is not defined.
export function test_transport_body_read_error(t: &testing::T) {
    run(t, test_transport_body_read_error_inner)
}

function test_transport_body_read_error_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if r.url.path == "/ping" {
            return
        }
        let buf = ([byte])::with_length(1)
        let (n, err) = r.body.read(buf)
        w.header().set("X-Body-Read", fmt::sprintf("%v, %v", n, err))
    } as HandlerFunc).ts
    let mutable c = ts.client()
    let mutable tr = assert_as<&Transport>(c.transport)
    let (res, mutable err) = c.get(ts.url + "/ping")
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    let mutable read_calls_atomic: int32 = 0
    let mutable close_calls_atomic: int32 = 0
    let some_err = errors::new("some body read error")
    let body = Issue18239Body { read_calls: &read_calls_atomic, close_calls: &close_calls_atomic, read_err: some_err }
    let mutable req: &http::Request = nil
    (req, err) = new_request("POST", ts.url, body)
    if err != nil {
        t.common.fatal(err)
    }
    req = req.with_t(t)
    (_, err) = tr.round_trip(req)
    if err != some_err {
        t.common.errorf("Got error: %v; want Request.Body read error: %v", err, some_err)
    }
    let read_calls = atomic::load_int32(&read_calls_atomic)
    let close_calls = atomic::load_int32(&close_calls_atomic)
    if read_calls != 1 {
        t.common.errorf("read calls = %d; want 1", read_calls)
    }
    if close_calls != 1 {
        t.common.errorf("close calls = %d; want 1", close_calls)
    }
}

// Make sure the retries copies the GetBody in the request.
export function test_redirect_get_body(t: &testing::T) {
    run(t, test_redirect_get_body_inner)
}

function test_redirect_get_body_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable ts = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (b, mutable err) = io::read_all(r.body)
        if err != nil {
            t.common.error(err)
        }
        {
            err = r.body.close()
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let s = b as string
            if s != "hello" {
                t.common.errorf("expected hello, got %s", s)
            }
        }
        if r.url.path == "/first" {
            redirect(w, r, "/second", STATUS_TEMPORARY_REDIRECT)
            return
        }
        w.write("world" as [byte])
    } as HandlerFunc).ts
    let mutable c = ts.client()
    c.transport = &RoundTripperGetBody { transport: c.transport, t: t }
    let (req, mutable err) = new_request("POST", ts.url + "/first", strings::new_reader("hello"))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable res: &http::Response = nil
    (res, err) = c.do(req.with_t(t))
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = res.body.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let s = b as string
        if s != "world" {
            t.common.fatalf("expected world, got %s", s)
        }
    }
}

struct RoundTripperGetBody {
    export transport: RoundTripper,
    t: &testing::T,
}

export function (mutable r: &RoundTripperGetBody).round_trip(req: &Request) -> (&Response, Error) {
    if req.get_body == nil {
        r.t.common.error("missing Request.GetBody")
    }
    return r.transport.round_trip(req)
}

struct RoundTripperWithoutCloseIdle {}

export function (RoundTripperWithoutCloseIdle).round_trip(_: &Request) -> (&Response, Error) {
    panic("unused")
}

type RoundTripperWithCloseIdle = () -> unit

export function (RoundTripperWithCloseIdle).round_trip(_: &Request) -> (&Response, Error) {
    panic("unused")
}

export function (f: RoundTripperWithCloseIdle).close_idle_connections() {
    f()
}

export function test_client_close_idle_connections(mutable t: &testing::T) {
    let mutable c = &Client { transport: RoundTripperWithoutCloseIdle {} }
    c.close_idle_connections()
    let mutable closed = false
    let tr: RoundTripper = function() {
        closed = true
    } as RoundTripperWithCloseIdle
    c = &Client { transport: tr }
    c.close_idle_connections()
    if not closed {
        t.common.error("not closed")
    }
}

type TestRoundTripper = (&Request) -> (&Response, Error)

export function (t: TestRoundTripper).round_trip(req: &Request) -> (&Response, Error) {
    return t(req)
}

export function test_client_propagates_timeout_to_context(mutable t: &testing::T) {
    let mutable c = &Client { timeout: 5 * time::SECOND, transport: function(mutable req: &Request) -> (&Response, Error) {
        let ctx = req.context()
        let (deadline, ok) = ctx.deadline()
        if not ok {
            t.common.error("no deadline")
        } else {
            t.common.logf("deadline in %v", deadline.sub(time::now()).round(time::SECOND / 10))
        }
        return (nil, errors::new("not actually making a request"))
    } as TestRoundTripper }
    c.get("https://example.tld/")
}

// Issue 33545: lock-in the behavior promised by Client.Do's
// docs about request cancellation vs timing out.
export function test_client_do_canceled_vs_timeout(t: &testing::T) {
    run(t, test_client_do_canceled_vs_timeout_inner)
}

function test_client_do_canceled_vs_timeout_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write("Hello, World!" as [byte])
    } as HandlerFunc)
    let cases = ["timeout", "canceled"]
    for name in cases {
        t.run(name, function(mutable t: &testing::T) {
            let mutable ctx: context::Context = nil
            let mutable cancel: () -> unit = nil
            if name == "timeout" {
                (ctx, cancel) = context::with_timeout(context::background(), -time::NANOSECOND)
            } else {
                (ctx, cancel) = context::with_cancel(context::background())
                cancel()
            }
            defer cancel()
            let (req, _) = new_request_with_context(ctx, "GET", cst.ts.url, nil)
            let (_, err) = cst.c.do(req)
            if err == nil {
                t.common.fatal("Unexpectedly got a nil error")
            }
            let mutable ue = assert_as<&url::ErrorValue>(err)
            let mutable want_is_timeout: boolean = false
            let mutable want_err: Error = context::canceled
            if name == "timeout" {
                want_err = context::deadline_exceeded
                want_is_timeout = true
            }
            {
                let g = ue.timeout()
                let w = want_is_timeout
                if g != w {
                    t.common.fatalf("url.Timeout() = %t, want %t", g, w)
                }
            }
            {
                let g = ue.err
                let w = want_err
                if g != w {
                    t.common.errorf("url.Error.Err = %v; want %v", g, w)
                }
            }
            {
                let got = errors::is(err, context::deadline_exceeded)
                if got != want_is_timeout {
                    t.common.errorf("errors.Is(err, context.DeadlineExceeded) = %v, want %v", got, want_is_timeout)
                }
            }
        })
    }
}

struct NilBodyRoundTripper {}

export function (NilBodyRoundTripper).round_trip(req: &Request) -> (&Response, Error) {
    return (&Response { status_code: STATUS_OK, status: status_text(STATUS_OK), body: nil, request: req }, nil)
}

export function test_client_populates_nil_response_body(mutable t: &testing::T) {
    let mutable c = &Client { transport: NilBodyRoundTripper {} }
    let (resp, err) = c.get("http://localhost/anything")
    if err != nil {
        t.common.fatalf("Client.Get rejected Response with nil Body: %v", err)
    }
    if resp.body == nil {
        t.common.fatalf("Client failed to provide a non-nil Body as documented")
    }
    defer function() {
        {
            let err = resp.body.close()
            if err != nil {
                t.common.fatalf("error from Close on substitute Response.Body: %v", err)
            }
        }
    }()
    {
        let (b, err) = io::read_all(resp.body)
        if err != nil {
            t.common.errorf("read error from substitute Response.Body: %v", err)
        } else if b.length() != 0 {
            t.common.errorf("substitute Response.Body was unexpectedly non-empty: %q", b)
        }
    }
}

// Issue 40382: Client calls Close multiple times on Request.Body.
export function test_client_calls_close_only_once(t: &testing::T) {
    run(t, test_client_calls_close_only_once_inner, http3_skipped_mode)
}

function test_client_calls_close_only_once_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write_header(STATUS_NO_CONTENT)
    } as HandlerFunc)
    {
        let mutable i = 0
        while i < 50 and not t.common.failed() {
            let body = &Issue40382Body { t: t, n: 256 << 10 }
            let (req, mutable err) = new_request(METHOD_POST, cst.ts.url, body)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable resp: &http::Response = nil
            (resp, err) = cst.tr.round_trip(req)
            if err != nil {
                t.common.fatal(err)
            }
            resp.body.close()
            i += 1
        }
    }
}

// Issue40382Body is an io.ReadCloser for TestClientCallsCloseOnlyOnce.
// Its Read reads n bytes before returning io.EOF.
// Its Close returns nil but fails the test if called more than once.
struct Issue40382Body {
    t: &testing::T,
    n: integer,
    close_calls_atomic: int32,
}

export function (mutable b: &Issue40382Body).read(mutable p: [byte]) -> (integer, Error) {
    when {
        b.n == 0 => {
            return (0, io::eof)
        }
        b.n < p.length() => {
            p = p[..<b.n]
            {
                for i in 0..<p.length() {
                    p[i] = 'x'
                }
                b.n -= p.length()
                return (p.length(), nil)
            }
        }
        _ => {
            for i in 0..<p.length() {
                p[i] = 'x'
            }
            b.n -= p.length()
            return (p.length(), nil)
        }
    }
}

export function (mutable b: &Issue40382Body).close() -> Error {
    if atomic::add_int32(&b.close_calls_atomic, 1) == 2 {
        b.t.common.error("Body closed more than once")
    }
    return nil
}

export function test_probe_zero_length_body(t: &testing::T) {
    run(t, test_probe_zero_length_body_inner)
}

function test_probe_zero_length_body_inner(mutable t: &testing::T, mode: TestMode) {
    let reqc = Channel<struct {}>::new()
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        reqc.close()
        {
            let (_, err) = io::copy(w, r.body)
            if err != nil {
                t.common.errorf("error copying request body: %v", err)
            }
        }
    } as HandlerFunc)
    let (bodyr, mutable bodyw) = io::pipe()
    let mutable got_body: string = ""
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (req, _) = new_request("GET", cst.ts.url, bodyr)
        let (res, mutable err) = cst.c.do(req)
        if err != nil {
            t.common.error(err)
            return
        }
        defer res.body.close()
        let mutable b: [byte] = nil
        (b, err) = io::read_all(res.body)
        if err != nil {
            t.common.error(err)
        }
        got_body = b as string
    }() }
    wait race {
        reqc.receive() => {
        }
        time::after(60 * time::SECOND).receive() => {
            t.common.errorf("request not sent after 60s")
        }
    }
    // Write the request body and wait for the request to complete.
    const CONTENT = "body"
    bodyw.write(CONTENT as [byte])
    bodyw.close()
    wg.wait()
    if got_body != CONTENT {
        t.common.fatalf("server got body %q, want %q", got_body, CONTENT)
    }
}
