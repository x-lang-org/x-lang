// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httputil/dump_test.go
module httputil

import bufio
import bytes
import context
import fmt
import io
import math.rand
import net.http
import net.url
import runtime
import runtime.pprof
import strings
import testing
import time

struct EofReader {}

export function (n: EofReader).close() -> Error {
    return nil
}

export function (n: EofReader).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

struct DumpTest {
    export req: &http::Request,
    export get_req: () -> &http::Request,
    export body: any,
    export want_dump: string,
    export want_dump_out: string,
    export must_error: boolean,
    export no_body: boolean,
}

let dump_tests: [DumpTest] = [DumpTest { req: &http::Request {
    method: "GET",
    url: &url::URL { scheme: "http", host: "www.google.com", path: "/search" },
    proto_major: 1,
    proto_minor: 1,
    transfer_encoding: ["chunked"],
}, body: "abcdef" as [byte], want_dump: "GET /search HTTP/1.1\r\n" + "Host: www.google.com\r\n" + "Transfer-Encoding: chunked\r\n\r\n" + chunk("abcdef") + chunk("") }, DumpTest { req: &http::Request {
    method: "GET",
    url: must_parse_url("/foo"),
    proto_major: 1,
    proto_minor: 0,
    header: { "X-Foo": ["X-Bar"] },
}, want_dump: "GET /foo HTTP/1.0\r\n" + "X-Foo: X-Bar\r\n\r\n" }, DumpTest { req: must_new_request("GET", "http://example.com/foo", nil), want_dump_out: "GET /foo HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Accept-Encoding: gzip\r\n\r\n" }, DumpTest { req: must_new_request("GET", "https://example.com/foo", nil), want_dump_out: "GET /foo HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Accept-Encoding: gzip\r\n\r\n" }, DumpTest {
    req: &http::Request {
        method: "POST",
        url: &url::URL { scheme: "http", host: "post.tld", path: "/" },
        content_length: 6,
        proto_major: 1,
        proto_minor: 1,
    },
    body: "abcdef" as [byte],
    want_dump_out: "POST / HTTP/1.1\r\n" + "Host: post.tld\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 6\r\n" + "Accept-Encoding: gzip\r\n\r\n",
    no_body: true,
}, DumpTest {
    req: &http::Request {
        method: "POST",
        url: &url::URL { scheme: "http", host: "post.tld", path: "/" },
        header: { "Content-Length": ["8193"] },
        content_length: 8193,
        proto_major: 1,
        proto_minor: 1,
    },
    body: bytes::repeat("a" as [byte], 8193),
    want_dump_out: "POST / HTTP/1.1\r\n" + "Host: post.tld\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 8193\r\n" + "Accept-Encoding: gzip\r\n\r\n" + strings::repeat("a", 8193),
    want_dump: "POST / HTTP/1.1\r\n" + "Host: post.tld\r\n" + "Content-Length: 8193\r\n\r\n" + strings::repeat("a", 8193),
}, DumpTest { get_req: function() -> &http::Request {
    return must_read_request("GET http://foo.com/ HTTP/1.1\r\n" + "User-Agent: blah\r\n\r\n")
}, no_body: true, want_dump: "GET http://foo.com/ HTTP/1.1\r\n" + "User-Agent: blah\r\n\r\n" }, DumpTest { get_req: function() -> &http::Request {
    return must_read_request("POST /v2/api/?login HTTP/1.1\r\n" + "Host: passport.myhost.com\r\n" + "Content-Length: 3\r\n" + "\r\nkey1=name1&key2=name2")
}, want_dump: "POST /v2/api/?login HTTP/1.1\r\n" + "Host: passport.myhost.com\r\n" + "Content-Length: 3\r\n" + "\r\nkey" }, DumpTest { get_req: function() -> &http::Request {
    return must_read_request("POST /v2/api/?login HTTP/1.1\r\n" + "Host: passport.myhost.com\r\n" + "Content-Length: 0\r\n" + "\r\nkey1=name1&key2=name2")
}, want_dump: "POST /v2/api/?login HTTP/1.1\r\n" + "Host: passport.myhost.com\r\n" + "Content-Length: 0\r\n\r\n" }, DumpTest { get_req: function() -> &http::Request {
    return must_read_request("POST /v2/api/?login HTTP/1.1\r\n" + "Host: passport.myhost.com\r\n" + "\r\nkey1=name1&key2=name2")
}, want_dump: "POST /v2/api/?login HTTP/1.1\r\n" + "Host: passport.myhost.com\r\n\r\n" }, DumpTest { req: must_new_request("POST", "http://example.com/foo", http::no_body), want_dump_out: "POST /foo HTTP/1.1\r\n" + "Host: example.com\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Content-Length: 0\r\n" + "Accept-Encoding: gzip\r\n\r\n" }, DumpTest { req: &http::Request {
    method: "PUT",
    url: &url::URL { scheme: "http", host: "post.tld", path: "/test" },
    content_length: 0,
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    body: &EofReader {},
}, no_body: true, want_dump_out: "PUT /test HTTP/1.1\r\n" + "Host: post.tld\r\n" + "User-Agent: Go-http-client/1.1\r\n" + "Transfer-Encoding: chunked\r\n" + "Accept-Encoding: gzip\r\n\r\n" }, DumpTest { get_req: function() -> &http::Request {
    return must_read_request("GET / HTTP/1.1\r\n" + "Host: example.com\r\n" + "Connection: close\r\n\r\n")
}, no_body: true, want_dump: "GET / HTTP/1.1\r\n" + "Host: example.com\r\n" + "Connection: close\r\n\r\n" }]

export function test_dump_request(mutable t: &testing::T) {
    let mutable dump_tests = dump_tests[..]
    {
        let mutable i = 0
        while i < 10 {
            dump_tests = dump_tests.appending(DumpTest { req: must_new_request("GET", "", nil), must_error: true })
            i += 1
        }
    }
    let numg0 = runtime::num_goroutine()
    for (i, tt) in dump_tests {
        if (tt.req != nil and tt.get_req != nil) or (tt.req == nil and tt.get_req == nil) {
            t.common.errorf("#%d: either .Req(%p) or .GetReq(%p) can be set/nil but not both", i, tt.req, tt.get_req)
            continue
        }
        let fresh_req = function(ti: DumpTest) -> &http::Request {
            let mutable req = ti.req
            if req == nil {
                req = ti.get_req()
            }
            if req.header == nil {
                req.header = http::Header::new()
            }
            if ti.body == nil {
                return req
            }
            when ti.body is {
                [byte] as b => {
                    req.body = io::nop_closer(bytes::new_reader(b))
                }
                () -> io::ReadCloser as b => {
                    req.body = b()
                }
                _ => {
                    t.common.fatalf("Test %d: unsupported Body of %T", i, ti.body)
                }
            }
            return req
        }
        if tt.want_dump != "" {
            let req = fresh_req(tt)
            let (dump, err) = dump_request(req, not tt.no_body)
            if err != nil {
                t.common.errorf("DumpRequest #%d: %s\nWantDump:\n%s", i, err, tt.want_dump)
                continue
            }
            if dump as string != tt.want_dump {
                t.common.errorf("DumpRequest %d, expecting:\n%s\nGot:\n%s\n", i, tt.want_dump, dump as string)
                continue
            }
        }
        if tt.must_error {
            let req = fresh_req(tt)
            let (_, err) = dump_request_out(req, not tt.no_body)
            if err == nil {
                t.common.errorf("DumpRequestOut #%d: expected an error, got nil", i)
            }
            continue
        }
        if tt.want_dump_out != "" {
            let req = fresh_req(tt)
            let (dump, err) = dump_request_out(req, not tt.no_body)
            if err != nil {
                t.common.errorf("DumpRequestOut #%d: %s", i, err)
                continue
            }
            if dump as string != tt.want_dump_out {
                t.common.errorf("DumpRequestOut %d, expecting:\n%s\nGot:\n%s\n", i, tt.want_dump_out, dump as string)
                continue
            }
        }
    }
    let mutable dg: integer = 0
    let dl = deadline(t, 5 * time::SECOND, time::SECOND)
    while time::now().before(dl) {
        {
            dg = runtime::num_goroutine() - numg0
            if dg <= 4 {
                return
            }
        }
        runtime::gosched()
    }
    let mutable buf = ([byte])::with_length(4096)
    buf = buf[..<runtime::stack(buf, true)]
    t.common.errorf("Unexpectedly large number of new goroutines: %d new: %s", dg, buf)
}

// deadline returns the time which is needed before t.Deadline()
// if one is configured and it is s greater than needed in the future,
// otherwise defaultDelay from the current time.
function deadline(mutable t: &testing::T, default_delay: time::Duration, needed: time::Duration) -> time::Time {
    {
        let (mutable dl, ok) = t.deadline()
        if ok {
            {
                dl = dl.add(-needed)
                if dl.after(time::now()) {
                    return dl
                }
            }
        }
    }
    return time::now().add(default_delay)
}

function chunk(s: string) -> string {
    return fmt::sprintf("%x\r\n%s\r\n", s.length(), s)
}

function must_parse_url(s: string) -> &url::URL {
    let (u, err) = url::parse(s)
    if err != nil {
        panic(fmt::sprintf("Error parsing URL %q: %v", s, err))
    }
    return u
}

function must_new_request(method: string, url: string, body: io::Reader) -> &http::Request {
    let (req, err) = http::new_request(method, url, body)
    if err != nil {
        panic(fmt::sprintf("NewRequest(%q, %q, %p) err = %v", method, url, body, err))
    }
    return req
}

function must_read_request(s: string) -> &http::Request {
    let (req, err) = http::read_request(bufio::new_reader(strings::new_reader(s)))
    if err != nil {
        panic(err)
    }
    return req
}

let dump_res_tests: [struct { res: &http::Response, body: boolean, want: string }] = [struct { res: &http::Response, body: boolean, want: string } { res: &http::Response {
    status: "200 OK",
    status_code: 200,
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    content_length: 50,
    header: { "Foo": ["Bar"] },
    body: io::nop_closer(strings::new_reader("foo")),
}, body: false, want: "HTTP/1.1 200 OK\nContent-Length: 50\nFoo: Bar" }, struct { res: &http::Response, body: boolean, want: string } { res: &http::Response {
    status: "200 OK",
    status_code: 200,
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    content_length: 3,
    body: io::nop_closer(strings::new_reader("foo")),
}, body: true, want: "HTTP/1.1 200 OK\nContent-Length: 3\n\nfoo" }, struct { res: &http::Response, body: boolean, want: string } { res: &http::Response {
    status: "200 OK",
    status_code: 200,
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    content_length: -1,
    body: io::nop_closer(strings::new_reader("foo")),
    transfer_encoding: ["chunked"],
}, body: true, want: "HTTP/1.1 200 OK\nTransfer-Encoding: chunked\n\n3\nfoo\n0" }, struct { res: &http::Response, body: boolean, want: string } { res: &http::Response {
    status: "200 OK",
    status_code: 200,
    proto: "HTTP/1.1",
    proto_major: 1,
    proto_minor: 1,
    content_length: 0,
    header: { "Foo1": ["Bar1"], "Foo2": ["Bar2"] },
    body: nil,
}, body: false, want: "HTTP/1.1 200 OK\nFoo1: Bar1\nFoo2: Bar2\nContent-Length: 0" }]

export function test_dump_response(mutable t: &testing::T) {
    for (i, tt) in dump_res_tests {
        let (gotb, err) = dump_response(tt.res, tt.body)
        if err != nil {
            t.common.errorf("%d. DumpResponse = %v", i, err)
            continue
        }
        let mutable got = gotb as string
        got = strings::trim_space(got)
        got = strings::replace_all(got, "\r", "")
        if got != tt.want {
            t.common.errorf("%d.\nDumpResponse got:\n%s\n\nWant:\n%s\n", i, got, tt.want)
        }
    }
}

// Issue 38352: Check for deadlock on canceled requests.
export function test_dump_request_out_issue38352(mutable t: &testing::T) {
    if testing::short() {
        return
    }
    t.parallel()
    let mutable timeout = 10 * time::SECOND
    {
        let (deadline, ok) = t.deadline()
        if ok {
            timeout = time::until(deadline)
            timeout -= time::SECOND * 2
        }
    }
    {
        let mutable i = 0
        while i < 1000 {
            let delay = (rand::intn(5) as time::Duration) * time::MILLISECOND
            let (ctx, cancel) = context::with_timeout(context::background(), delay)
            defer cancel()
            let r = bytes::new_buffer(([byte])::with_length(10000))
            let (req, mutable err) = http::new_request_with_context(ctx, http::METHOD_POST, "http://example.com", r)
            if err != nil {
                t.common.fatal(err)
            }
            let out = Channel<Error>::new()
            concurrently { function() {
                (_, err) = dump_request_out(req, true)
                out.send(err)
            }() }
            wait race {
                out.receive() => {
                }
                time::after(timeout).receive() => {
                    let mutable b = &strings::Builder {}
                    fmt::fprintf(b, "deadlock detected on iteration %d after %s with delay: %v\n", i, timeout, delay)
                    pprof::lookup("goroutine").write_to(b, 1)
                    t.common.fatal(b.string())
                }
            }
            i += 1
        }
    }
}
