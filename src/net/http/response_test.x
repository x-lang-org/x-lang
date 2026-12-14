// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/response_test.go
module http

import bufio
import bytes
import compress.gzip
import crypto.rand
import fmt
import go.token
import io
import net.http.internal
import net.url
import reflect
import regexp
import strings
import testing

struct RespTest {
    export raw: string,
    export raw_out: string,
    export resp: Response,
    export body: string,
}

function dummy_req(method: string) -> &Request {
    return &Request { method: method }
}

function dummy_req11(method: string) -> &Request {
    return &Request { method: method, proto: "HTTP/1.1", proto_major: 1, proto_minor: 1 }
}

let resp_tests: [RespTest] = [RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: { "Connection": ["close"] },
        close: true,
        content_length: -1,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        request: dummy_req("GET"),
        close: true,
        content_length: -1,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 204 No Content\r\n" + "\r\n" + "Body should not be read!\n",
    raw_out: "HTTP/1.1 204 No Content\r\n" + "\r\n",
    resp: Response {
        status: "204 No Content",
        status_code: 204,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        header: Header::new(),
        request: dummy_req("GET"),
        close: false,
        content_length: 0,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Content-Length: 10\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Content-Length: 10\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: { "Connection": ["close"], "Content-Length": ["10"] },
        close: true,
        content_length: 10,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n" + "0a\r\n" + "Body here\n\r\n" + "09\r\n" + "continued\r\n" + "0\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n" + "13\r\n" + "Body here\ncontinued\r\n" + "0\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: Header::new(),
        close: false,
        content_length: -1,
        transfer_encoding: ["chunked"],
    },
    body: "Body here\ncontinued",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Trailer: Content-MD5, Content-Sources\r\n" + "Content-Length: 10\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Content-Length: 10\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: { "Connection": ["close"], "Content-Length": ["10"], "Trailer": ["Content-MD5, Content-Sources"] },
        close: true,
        content_length: 10,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "Content-Length: 10\r\n" + "\r\n" + "0a\r\n" + "Body here\n\r\n" + "0\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n" + "a\r\n" + "Body here\n\r\n" + "0\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: Header::new(),
        close: false,
        content_length: -1,
        transfer_encoding: ["chunked"],
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("HEAD"),
        header: Header::new(),
        transfer_encoding: ["chunked"],
        close: false,
        content_length: -1,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Content-Length: 256\r\n" + "\r\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "Content-Length: 256\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("HEAD"),
        header: { "Content-Length": ["256"] },
        transfer_encoding: nil,
        close: true,
        content_length: 256,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Content-Length: 256\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Content-Length: 256\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("HEAD"),
        header: { "Content-Length": ["256"] },
        transfer_encoding: nil,
        close: false,
        content_length: 256,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "\r\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("HEAD"),
        header: Header::new(),
        transfer_encoding: nil,
        close: true,
        content_length: -1,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Content-Length: 0\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Content-Length: 0\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: { "Content-Length": ["0"] },
        close: false,
        content_length: 0,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.0 303 \r\n\r\n",
    raw_out: "HTTP/1.0 303 \r\n" + "Connection: close\r\n" + "\r\n",
    resp: Response {
        status: "303 ",
        status_code: 303,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        close: true,
        content_length: -1,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.0 303\r\n\r\n",
    raw_out: "HTTP/1.0 303 303\r\n" + "Connection: close\r\n" + "\r\n",
    resp: Response {
        status: "303",
        status_code: 303,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        close: true,
        content_length: -1,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.1 206 Partial Content\nConnection: close\nContent-Type: multipart/byteranges; boundary=18a75608c8f47cef\n\nsome body",
    raw_out: "HTTP/1.1 206 Partial Content\r\n" + "Connection: close\r\n" + "Content-Type: multipart/byteranges; boundary=18a75608c8f47cef\r\n" + "\r\n" + "some body",
    resp: Response {
        status: "206 Partial Content",
        status_code: 206,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: { "Content-Type": ["multipart/byteranges; boundary=18a75608c8f47cef"] },
        close: true,
        content_length: -1,
    },
    body: "some body",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        header: { "Connection": ["close"] },
        close: true,
        content_length: -1,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 206 Partial Content\r\n" + "Content-Type: text/plain; charset=utf-8\r\n" + "Accept-Ranges: bytes\r\n" + "Content-Range: bytes 0-5/1862\r\n" + "Content-Length: 6\r\n\r\n" + "foobar",
    raw_out: "HTTP/1.1 206 Partial Content\r\n" + "Content-Length: 6\r\n" + "Accept-Ranges: bytes\r\n" + "Content-Range: bytes 0-5/1862\r\n" + "Content-Type: text/plain; charset=utf-8\r\n" + "\r\n" + "foobar",
    resp: Response {
        status: "206 Partial Content",
        status_code: 206,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: {
            "Accept-Ranges": ["bytes"],
            "Content-Length": ["6"],
            "Content-Type": ["text/plain; charset=utf-8"],
            "Content-Range": ["bytes 0-5/1862"],
        },
        content_length: 6,
    },
    body: "foobar",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Content-Length: 256\r\n" + "Connection: keep-alive, close\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "Content-Length: 256\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("HEAD"),
        header: { "Content-Length": ["256"] },
        transfer_encoding: nil,
        close: true,
        content_length: 256,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Content-Length: 256\r\n" + "Connection: keep-alive\r\n" + "Connection: close\r\n" + "\r\n",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Connection: close\r\n" + "Content-Length: 256\r\n" + "\r\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("HEAD"),
        header: { "Content-Length": ["256"] },
        transfer_encoding: nil,
        close: true,
        content_length: 256,
    },
    body: "",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Transfer-Encoding: bogus\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: Header::new(),
        close: true,
        content_length: -1,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.0 200 OK\r\n" + "Transfer-Encoding: bogus\r\n" + "Content-Length: 10\r\n" + "\r\n" + "Body here\n",
    raw_out: "HTTP/1.0 200 OK\r\n" + "Connection: close\r\n" + "Content-Length: 10\r\n" + "\r\n" + "Body here\n",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: { "Content-Length": ["10"] },
        close: true,
        content_length: 10,
    },
    body: "Body here\n",
}, RespTest {
    raw: "HTTP/1.1 200 OK\r\n" + "Content-Encoding: gzip\r\n" + "Content-Length: 23\r\n" + "Connection: keep-alive\r\n" + "Keep-Alive: timeout=7200\r\n\r\n" + "\x1f\x8b\b\x00\x00\x00\x00\x00\x00\x00s\xf3\xf7\a\x00\xab'\xd4\x1a\x03\x00\x00\x00",
    raw_out: "HTTP/1.1 200 OK\r\n" + "Content-Length: 23\r\n" + "Connection: keep-alive\r\n" + "Content-Encoding: gzip\r\n" + "Keep-Alive: timeout=7200\r\n\r\n" + "\x1f\x8b\b\x00\x00\x00\x00\x00\x00\x00s\xf3\xf7\a\x00\xab'\xd4\x1a\x03\x00\x00\x00",
    resp: Response {
        status: "200 OK",
        status_code: 200,
        proto: "HTTP/1.1",
        proto_major: 1,
        proto_minor: 1,
        request: dummy_req("GET"),
        header: {
            "Content-Length": ["23"],
            "Content-Encoding": ["gzip"],
            "Connection": ["keep-alive"],
            "Keep-Alive": ["timeout=7200"],
        },
        close: false,
        content_length: 23,
    },
    body: "\x1f\x8b\b\x00\x00\x00\x00\x00\x00\x00s\xf3\xf7\a\x00\xab'\xd4\x1a\x03\x00\x00\x00",
}, RespTest {
    raw: "HTTP/1.0  401 Unauthorized\r\n" + "Content-type: text/html\r\n" + "WWW-Authenticate: Basic realm=\"\"\r\n\r\n" + "Your Authentication failed.\r\n",
    raw_out: "HTTP/1.0 401 Unauthorized\r\n" + "Connection: close\r\n" + "Content-Type: text/html\r\n" + "Www-Authenticate: Basic realm=\"\"\r\n" + "\r\n" + "Your Authentication failed.\r\n",
    resp: Response {
        status: "401 Unauthorized",
        status_code: 401,
        proto: "HTTP/1.0",
        proto_major: 1,
        proto_minor: 0,
        request: dummy_req("GET"),
        header: { "Content-Type": ["text/html"], "Www-Authenticate": ["Basic realm=\"\""] },
        close: true,
        content_length: -1,
    },
    body: "Your Authentication failed.\r\n",
}]

// tests successful calls to ReadResponse, and inspects the returned Response.
// For error cases, see TestReadResponseErrors below.
export function test_read_response(mutable t: &testing::T) {
    for (i, tt) in resp_tests {
        let (mutable resp, mutable err) = read_response(bufio::new_reader(strings::new_reader(tt.raw)), tt.resp.request)
        if err != nil {
            t.common.errorf("#%d: %v", i, err)
            continue
        }
        let rbody = resp.body
        resp.body = nil
        diff(t, fmt::sprintf("#%d Response", i), resp, &tt.resp)
        let mutable bout = strings::Builder {}
        if rbody != nil {
            (_, err) = io::copy(&bout, rbody)
            if err != nil {
                t.common.errorf("#%d: %v", i, err)
                continue
            }
            rbody.close()
        }
        let body = bout.string()
        if body != tt.body {
            t.common.errorf("#%d: Body = %q want %q", i, body, tt.body)
        }
    }
}

export function test_write_response(mutable t: &testing::T) {
    for (i, tt) in resp_tests {
        let (mutable resp, mutable err) = read_response(bufio::new_reader(strings::new_reader(tt.raw)), tt.resp.request)
        if err != nil {
            t.common.errorf("#%d: %v", i, err)
            continue
        }
        let mutable buf = bytes::Buffer {}
        err = resp.write(&buf)
        if err != nil {
            t.common.errorf("#%d: %v", i, err)
            continue
        }
        {
            let got = buf.string()
            let want = tt.raw_out
            if got != want {
                t.common.errorf("#%d: response differs; got:\n----\n%v\n----\nwant:\n----\n%v\n----\n", i, strings::replace_all(got, "\r", "\\r"), strings::replace_all(want, "\r", "\\r"))
            }
        }
    }
}

let read_response_close_in_middle_tests: [struct { chunked: boolean, compressed: boolean }] = [struct { chunked: boolean, compressed: boolean } { chunked: false, compressed: false }, struct { chunked: boolean, compressed: boolean } { chunked: true, compressed: false }, struct { chunked: boolean, compressed: boolean } { chunked: true, compressed: true }]

struct ReaderAndCloser {
    export reader: io::Reader,
    export closer: io::Closer,
}

export function (self_recv: ReaderAndCloser).close() -> Error {
    return self_recv.closer.close()
}

export function (self_recv: ReaderAndCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

// test_read_response_close_in_middle tests that closing a body after
// reading only part of its contents advances the read to the end of
// the request, right up until the next request.
export function test_read_response_close_in_middle(mutable t: &testing::T) {
    t.parallel()
    for test in read_response_close_in_middle_tests {
        let fatalf = function(format: string, mutable args: [any]...) {
            args = [test.chunked, test.compressed].extend(args)
            t.common.fatalf("on test chunked=%v, compressed=%v: " + format, args...)
        }
        let check_err = function(err: Error, msg: string) {
            if err == nil {
                return
            }
            fatalf(msg + ": %v", err)
        }
        let mutable buf = bytes::Buffer {}
        buf.write_string("HTTP/1.1 200 OK\r\n")
        if test.chunked {
            buf.write_string("Transfer-Encoding: chunked\r\n")
        } else {
            buf.write_string("Content-Length: 1000000\r\n")
        }
        let mutable wr: io::Writer = &buf
        if test.chunked {
            wr = internal::new_chunked_writer(wr)
        }
        if test.compressed {
            buf.write_string("Content-Encoding: gzip\r\n")
            wr = gzip::new_writer(wr)
        }
        buf.write_string("\r\n")
        let chunk = bytes::repeat(['x'], 1000)
        {
            let mutable i = 0
            while i < 1000 {
                if test.compressed {
                    let (_, err) = io::read_full(rand::reader, chunk)
                    check_err(err, "rand.Reader ReadFull")
                }
                wr.write(chunk)
                i += 1
            }
        }
        if test.compressed {
            let err = (assert_as<&gzip::Writer>(wr)).close()
            check_err(err, "compressor close")
        }
        if test.chunked {
            buf.write_string("0\r\n\r\n")
        }
        buf.write_string("Next Request Here")
        let bufr = bufio::new_reader(&buf)
        let (mutable resp, mutable err) = read_response(bufr, dummy_req("GET"))
        check_err(err, "ReadResponse")
        let mutable expected_length = (-1) as int64
        if not test.chunked {
            expected_length = 1000000
        }
        if resp.content_length != expected_length {
            fatalf("expected response length %d, got %d", expected_length, resp.content_length)
        }
        if resp.body == nil {
            fatalf("nil body")
        }
        if test.compressed {
            let (gz_reader, err) = gzip::new_reader(resp.body)
            check_err(err, "gzip.NewReader")
            resp.body = &ReaderAndCloser { reader: gz_reader, closer: resp.body }
        }
        let rbuf = ([byte])::with_length(2500)
        let mutable n: integer = 0
        (n, err) = io::read_full(resp.body, rbuf)
        check_err(err, "2500 byte ReadFull")
        if n != 2500 {
            fatalf("ReadFull only read %d bytes", n)
        }
        if test.compressed == false and not bytes::equal(bytes::repeat(['x'], 2500), rbuf) {
            fatalf("ReadFull didn't read 2500 'x'; got %q", rbuf as string)
        }
        resp.body.close()
        let mutable rest: [byte] = nil
        (rest, err) = io::read_all(bufr)
        check_err(err, "ReadAll on remainder")
        {
            let e = "Next Request Here"
            let mutable g = rest as string
            if e != g {
                g = regexp::must_compile("(xx+)").replace_all_string_func(g, function(match: string) -> string {
                    return fmt::sprintf("x(repeated x%d)", match.length())
                })
                fatalf("remainder = %q, expected %q", g, e)
            }
        }
    }
}

function diff(mutable t: &testing::T, prefix: string, have: any, want: any) {
    t.common.helper()
    let hv = reflect::value_of(have).elem()
    let wv = reflect::value_of(want).elem()
    if hv.type() != wv.type() {
        t.common.errorf("%s: type mismatch %v want %v", prefix, hv.type(), wv.type())
    }
    {
        let mutable i = 0
        while i < hv.num_field() {
            let name = hv.type().field(i).name
            if not token::is_exported(name) {
                i += 1
                continue
            }
            let hf = hv.field(i).interface()
            let wf = wv.field(i).interface()
            if not reflect::deep_equal(hf, wf) {
                t.common.errorf("%s: %s = %v want %v", prefix, name, hf, wf)
            }
            i += 1
        }
    }
}

struct ResponseLocationTest {
    location: string,
    requrl: string,
    want: string,
    want_err: Error,
}

let response_location_tests: [ResponseLocationTest] = [ResponseLocationTest { location: "/foo", requrl: "http://bar.com/baz", want: "http://bar.com/foo", want_err: nil }, ResponseLocationTest {
    location: "http://foo.com/",
    requrl: "http://bar.com/baz",
    want: "http://foo.com/",
    want_err: nil,
}, ResponseLocationTest { location: "", requrl: "http://bar.com/baz", want: "", want_err: err_no_location }, ResponseLocationTest { location: "/bar", requrl: "", want: "/bar", want_err: nil }]

export function test_location_response(mutable t: &testing::T) {
    for (i, tt) in response_location_tests {
        let mutable res = &Response {}
        res.header = Header::new()
        res.header.set("Location", tt.location)
        if tt.requrl != "" {
            res.request = &Request {}
            let mutable err: Error = nil
            (res.request.url, err) = url::parse(tt.requrl)
            if err != nil {
                t.common.fatalf("bad test URL %q: %v", tt.requrl, err)
            }
        }
        let (mutable got, err) = res.location()
        if tt.want_err != nil {
            if err == nil {
                t.common.errorf("%d. err=nil; want %q", i, tt.want_err)
                continue
            }
            {
                let g = err.error()
                let e = tt.want_err.error()
                if g != e {
                    t.common.errorf("%d. err=%q; want %q", i, g, e)
                    continue
                }
            }
            continue
        }
        if err != nil {
            t.common.errorf("%d. err=%q", i, err)
            continue
        }
        {
            let g = got.string()
            let e = tt.want
            if g != e {
                t.common.errorf("%d. Location=%q; want %q", i, g, e)
            }
        }
    }
}

export function test_response_status_stutter(mutable t: &testing::T) {
    let mutable r = &Response { status: "123 some status", status_code: 123, proto_major: 1, proto_minor: 3 }
    let mutable buf = strings::Builder {}
    r.write(&buf)
    if strings::contains(buf.string(), "123 123") {
        t.common.errorf("stutter in status: %s", buf.string())
    }
}

export function test_response_content_length_short_body(mutable t: &testing::T) {
    const SHORT_BODY = "Short body, not 123 bytes."
    let br = bufio::new_reader(strings::new_reader("HTTP/1.1 200 OK\r\n" + "Content-Length: 123\r\n" + "\r\n" + SHORT_BODY))
    let (res, mutable err) = read_response(br, &Request { method: "GET" })
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.content_length != 123 {
        t.common.fatalf("Content-Length = %d; want 123", res.content_length)
    }
    let mutable buf = strings::Builder {}
    let mutable n: int64 = 0
    (n, err) = io::copy(&buf, res.body)
    if n != SHORT_BODY.length() as int64 {
        t.common.errorf("Copied %d bytes; want %d, len(%q)", n, SHORT_BODY.length(), SHORT_BODY)
    }
    if buf.string() != SHORT_BODY {
        t.common.errorf("Read body %q; want %q", buf.string(), SHORT_BODY)
    }
    if err != io::err_unexpected_eof {
        t.common.errorf("io.Copy error = %#v; want io.ErrUnexpectedEOF", err)
    }
}

// Test various ReadResponse error cases. (also tests success cases, but mostly
// it's about errors).  This does not test anything involving the bodies. Only
// the return value from ReadResponse itself.
export function test_read_response_errors(mutable t: &testing::T) {
    struct TestCase {
        name: string,
        in: string,
        want_err: any,
    }
    let status = function(s: string, mutable want_err: any) -> TestCase {
        if want_err == true {
            want_err = "malformed HTTP status code"
        }
        return TestCase { name: fmt::sprintf("status %q", s), in: "HTTP/1.1 " + s + "\r\nFoo: bar\r\n\r\n", want_err: want_err }
    }
    let version = function(s: string, mutable want_err: any) -> TestCase {
        if want_err == true {
            want_err = "malformed HTTP version"
        }
        return TestCase { name: fmt::sprintf("version %q", s), in: s + " 200 OK\r\n\r\n", want_err: want_err }
    }
    let content_length = function(status: string, body: string, want_err: any) -> TestCase {
        return TestCase { name: fmt::sprintf("status %q %q", status, body), in: fmt::sprintf("HTTP/1.1 %s\r\n%s", status, body), want_err: want_err }
    }
    let err_multi_cl = "message cannot contain multiple Content-Length headers"
    let err_empty_cl = "invalid empty Content-Length"
    let tests: [TestCase] = [
        TestCase { name: "", in: "", want_err: io::err_unexpected_eof },
        TestCase { name: "", in: "HTTP/1.1 301 Moved Permanently\r\nFoo: bar", want_err: io::err_unexpected_eof },
        TestCase { name: "", in: "HTTP/1.1", want_err: "malformed HTTP response" },
        TestCase { name: "", in: "HTTP/2.0", want_err: "malformed HTTP response" },
        status("20X Unknown", true), status("abcd Unknown", true),
        status("二百/两百 OK", true), status(" Unknown", true), status("c8 OK", true),
        status("0x12d Moved Permanently", true), status("200 OK", nil), status("000 OK", nil),
        status("001 OK", nil), status("404 NOTFOUND", nil), status("20 OK", true),
        status("00 OK", true), status("-10 OK", true), status("1000 OK", true),
        status("999 Done", nil), status("-1 OK", true), status("-200 OK", true),
        version("HTTP/1.2", nil), version("HTTP/2.0", nil), version("HTTP/1.100000000002", true),
        version("HTTP/1.-1", true), version("HTTP/A.B", true), version("HTTP/1", true),
        version("http/1.1", true),
        content_length("200 OK", "Content-Length: 10\r\nContent-Length: 7\r\n\r\nGopher hey\r\n", err_multi_cl),
        content_length("200 OK", "Content-Length: 7\r\nContent-Length: 7\r\n\r\nGophers\r\n", nil),
        content_length("201 OK", "Content-Length: 0\r\nContent-Length: 7\r\n\r\nGophers\r\n", err_multi_cl),
        content_length("300 OK", "Content-Length: 0\r\nContent-Length: 0 \r\n\r\nGophers\r\n", nil),
        content_length("200 OK", "Content-Length:\r\nContent-Length:\r\n\r\nGophers\r\n", err_empty_cl),
        content_length("206 OK", "Content-Length:\r\nContent-Length: 0 \r\nConnection: close\r\n\r\nGophers\r\n", err_multi_cl),
        content_length("204 OK", "Content-Length: 7\r\nContent-Length: 8\r\n\r\n", err_multi_cl),
        content_length("204 OK", "Content-Length: 3\r\nContent-Length: 3\r\n\r\n", nil),
        content_length("304 OK", "Content-Length: 880\r\nContent-Length: 1\r\n\r\n", err_multi_cl),
        content_length("304 OK", "Content-Length: 961\r\nContent-Length: 961\r\n\r\n", nil),
        TestCase { name: "leading space in header", in: "HTTP/1.1 200 OK\r\n Content-type: text/html\r\nFoo: bar\r\n\r\n", want_err: "malformed MIME" },
        TestCase { name: "leading tab in header", in: "HTTP/1.1 200 OK\r\n\tContent-type: text/html\r\nFoo: bar\r\n\r\n", want_err: "malformed MIME" }
    ]
    for (i, tt) in tests {
        let br = bufio::new_reader(strings::new_reader(tt.in))
        let (_, rerr) = read_response(br, nil)
        {
            let err = match_err(rerr, tt.want_err)
            if err != nil {
                let mutable name = tt.name
                if name == "" {
                    name = fmt::sprintf("%d. input %q", i, tt.in)
                }
                t.common.errorf("%s: %v", name, err)
            }
        }
    }
}

// wantErr can be nil, an error value to match exactly, or type string to
// match a substring.
function match_err(err: Error, want_err: any) -> Error {
    if err == nil {
        if want_err == nil {
            return nil
        }
        {
            let (sub, ok) = try_as<string>(want_err)
            if ok {
                return fmt::errorf("unexpected success; want error with substring %q", sub)
            }
        }
        return fmt::errorf("unexpected success; want error %v", want_err)
    }
    if want_err == nil {
        return fmt::errorf("%v; want success", err)
    }
    {
        let (sub, ok) = try_as<string>(want_err)
        if ok {
            if strings::contains(err.error(), sub) {
                return nil
            }
            return fmt::errorf("error = %v; want an error with substring %q", err, sub)
        }
    }
    if err == want_err {
        return nil
    }
    return fmt::errorf("%v; want %v", err, want_err)
}

// A response should only write out single Connection: close header. Tests #19499.
export function test_response_writes_only_single_connection_close(mutable t: &testing::T) {
    const CONNECTION_CLOSE_HEADER = "Connection: close"
    let (mutable res, mutable err) = read_response(bufio::new_reader(strings::new_reader("HTTP/1.0 200 OK\r\n\r\nAAAA")), nil)
    if err != nil {
        t.common.fatalf("ReadResponse failed %v", err)
    }
    let mutable buf1 = bytes::Buffer {}
    {
        err = res.write(&buf1)
        if err != nil {
            t.common.fatalf("Write failed %v", err)
        }
    }
    {
        (res, err) = read_response(bufio::new_reader(&buf1), nil)
        if err != nil {
            t.common.fatalf("ReadResponse failed %v", err)
        }
    }
    let mutable buf2 = strings::Builder {}
    {
        err = res.write(&buf2)
        if err != nil {
            t.common.fatalf("Write failed %v", err)
        }
    }
    {
        let count = strings::count(buf2.string(), CONNECTION_CLOSE_HEADER)
        if count != 1 {
            t.common.errorf("Found %d %q header", count, CONNECTION_CLOSE_HEADER)
        }
    }
}
