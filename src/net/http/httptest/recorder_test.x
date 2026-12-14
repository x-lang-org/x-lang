// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/httptest/recorder_test.go
module httptest

import bytes
import errors
import fmt
import io
import net.http
import testing

export function test_recorder(mutable t: &testing::T) {
    type CheckFunc = (&ResponseRecorder) -> Error
    let check = function(fns: [CheckFunc]...) -> [CheckFunc] {
        return fns
    }
    let has_status = function(want_code: integer) -> CheckFunc {
        return function(rec: &ResponseRecorder) -> Error {
            if rec.code != want_code {
                return fmt::errorf("Status = %d; want %d", rec.code, want_code)
            }
            return nil
        }
    }
    let has_result_status = function(want: string) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            if rec.result().status != want {
                return fmt::errorf("Result().Status = %q; want %q", rec.result().status, want)
            }
            return nil
        }
    }
    let has_result_status_code = function(want_code: integer) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            if rec.result().status_code != want_code {
                return fmt::errorf("Result().StatusCode = %d; want %d", rec.result().status_code, want_code)
            }
            return nil
        }
    }
    let has_result_contents = function(want: string) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            let (content_bytes, err) = io::read_all(rec.result().body)
            if err != nil {
                return err
            }
            let contents = content_bytes as string
            if contents != want {
                return fmt::errorf("Result().Body = %s; want %s", contents, want)
            }
            return nil
        }
    }
    let has_contents = function(want: string) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            if rec.body.string() != want {
                return fmt::errorf("wrote = %q; want %q", rec.body.string(), want)
            }
            return nil
        }
    }
    let has_flush = function(want: boolean) -> CheckFunc {
        return function(rec: &ResponseRecorder) -> Error {
            if rec.flushed != want {
                return fmt::errorf("Flushed = %v; want %v", rec.flushed, want)
            }
            return nil
        }
    }
    let has_old_header = function(key: string, want: string) -> CheckFunc {
        return function(rec: &ResponseRecorder) -> Error {
            {
                let got = rec.header_map.get(key)
                if got != want {
                    return fmt::errorf("HeaderMap header %s = %q; want %q", key, got, want)
                }
            }
            return nil
        }
    }
    let has_header = function(key: string, want: string) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            {
                let got = rec.result().header.get(key)
                if got != want {
                    return fmt::errorf("final header %s = %q; want %q", key, got, want)
                }
            }
            return nil
        }
    }
    let has_not_headers = function(keys: [string]...) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            for k in keys {
                let (v, ok) = rec.result().header[http::canonical_header_key(k)]
                if ok {
                    return fmt::errorf("unexpected header %s with value %q", k, v)
                }
            }
            return nil
        }
    }
    let has_trailer = function(key: string, want: string) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            {
                let got = rec.result().trailer.get(key)
                if got != want {
                    return fmt::errorf("trailer %s = %q; want %q", key, got, want)
                }
            }
            return nil
        }
    }
    let has_not_trailers = function(keys: [string]...) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            let trailers = rec.result().trailer
            for k in keys {
                let (_, ok) = trailers[http::canonical_header_key(k)]
                if ok {
                    return fmt::errorf("unexpected trailer %s", k)
                }
            }
            return nil
        }
    }
    let has_content_length = function(length: int64) -> CheckFunc {
        return function(mutable rec: &ResponseRecorder) -> Error {
            {
                let got = rec.result().content_length
                if got != length {
                    return fmt::errorf("ContentLength = %d; want %d", got, length)
                }
            }
            return nil
        }
    }
    for tt in ([struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] }; 15]) { struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "200 default", h: function(w: http::ResponseWriter, r: &http::Request) {
    }, checks: check(has_status(200), has_contents("")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "first code only", h: function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(201)
        w.write_header(202)
        w.write("hi" as [byte])
    }, checks: check(has_status(201), has_contents("hi")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "write sends 200", h: function(w: http::ResponseWriter, r: &http::Request) {
        w.write("hi first" as [byte])
        w.write_header(201)
        w.write_header(202)
    }, checks: check(has_status(200), has_contents("hi first"), has_flush(false)) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "write string", h: function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, "hi first")
    }, checks: check(has_status(200), has_contents("hi first"), has_flush(false), has_header("Content-Type", "text/plain; charset=utf-8")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "flush", h: function(w: http::ResponseWriter, r: &http::Request) {
        (assert_as<http::Flusher>(w)).flush()
        w.write_header(201)
    }, checks: check(has_status(200), has_flush(true), has_content_length(-1)) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "Content-Type detection", h: function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, "<html>")
    }, checks: check(has_header("Content-Type", "text/html; charset=utf-8")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "no Content-Type detection with Transfer-Encoding", h: function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Transfer-Encoding", "some encoding")
        io::write_string(w, "<html>")
    }, checks: check(has_header("Content-Type", "")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "no Content-Type detection if set explicitly", h: function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Content-Type", "some/type")
        io::write_string(w, "<html>")
    }, checks: check(has_header("Content-Type", "some/type")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "Content-Type detection doesn't crash if HeaderMap is nil", h: function(w: http::ResponseWriter, r: &http::Request) {
        (assert_as<&ResponseRecorder>(w)).header_map = nil
        io::write_string(w, "<html>")
    }, checks: check(has_header("Content-Type", "text/html; charset=utf-8")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "Header is not changed after write", h: function(w: http::ResponseWriter, r: &http::Request) {
        let hdr = w.header()
        hdr.set("Key", "correct")
        w.write_header(200)
        hdr.set("Key", "incorrect")
    }, checks: check(has_header("Key", "correct")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "Trailer headers are correctly recorded", h: function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Non-Trailer", "correct")
        w.header().set("Trailer", "Trailer-A, Trailer-B")
        w.header().add("Trailer", "Trailer-C")
        io::write_string(w, "<html>")
        w.header().set("Non-Trailer", "incorrect")
        w.header().set("Trailer-A", "valuea")
        w.header().set("Trailer-C", "valuec")
        w.header().set("Trailer-NotDeclared", "should be omitted")
        w.header().set("Trailer:Trailer-D", "with prefix")
    }, checks: check(has_status(200), has_header("Content-Type", "text/html; charset=utf-8"), has_header("Non-Trailer", "correct"), has_not_headers("Trailer-A", "Trailer-B", "Trailer-C", "Trailer-NotDeclared"), has_trailer("Trailer-A", "valuea"), has_trailer("Trailer-C", "valuec"), has_not_trailers("Non-Trailer", "Trailer-B", "Trailer-NotDeclared"), has_trailer("Trailer-D", "with prefix")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "Header set without any write", h: function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("X-Foo", "1")
        (assert_as<&ResponseRecorder>(w)).code = 0
    }, checks: check(has_old_header("X-Foo", "1"), has_status(0), has_header("X-Foo", "1"), has_result_status("200 OK"), has_result_status_code(200)) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "HeaderMap vs FinalHeaders", h: function(w: http::ResponseWriter, r: &http::Request) {
        let h = w.header()
        h.set("X-Foo", "1")
        w.write("hi" as [byte])
        h.set("X-Foo", "2")
        h.set("X-Bar", "2")
    }, checks: check(has_old_header("X-Foo", "2"), has_old_header("X-Bar", "2"), has_header("X-Foo", "1"), has_not_headers("X-Bar")) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "setting Content-Length header", h: function(w: http::ResponseWriter, r: &http::Request) {
        let body = "Some body"
        let content_length = fmt::sprintf("%d", body.length())
        w.header().set("Content-Length", content_length)
        io::write_string(w, body)
    }, checks: check(has_status(200), has_contents("Some body"), has_content_length(9)) }, struct { name: string, h: (http::ResponseWriter, &http::Request) -> unit, checks: [CheckFunc] } { name: "nil ResponseRecorder.Body", h: function(w: http::ResponseWriter, r: &http::Request) {
        (assert_as<&ResponseRecorder>(w)).body = nil
        io::write_string(w, "hi")
    }, checks: check(has_result_contents("")) } } {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (r, _) = http::new_request("GET", "http://foo.com/", nil)
            let h = tt.h as http::HandlerFunc
            let rec = new_recorder()
            h.serve_http(rec, r)
            for check in tt.checks {
                {
                    let err = check(rec)
                    if err != nil {
                        t.error(err)
                    }
                }
            }
        })
    }
}

export function test_body_not_allowed(mutable t: &testing::T) {
    let mutable rw = new_recorder()
    rw.body = &bytes::Buffer {}
    rw.write_header(204)
    let (_, mutable err) = rw.write("hello " as [byte])
    if not errors::is(err, http::err_body_not_allowed) {
        t.errorf("expected BodyNotAllowed for Write after 204, got: %v", err)
    }
    (_, err) = rw.write_string("world")
    if not errors::is(err, http::err_body_not_allowed) {
        t.errorf("expected BodyNotAllowed for WriteString after 204, got: %v", err)
    }
    {
        let got = rw.body.string()
        let want = "hello world"
        if got != want {
            t.errorf("got Body=%q, want %q", got, want)
        }
    }
}

// issue 39017 - disallow Content-Length values such as "+3"
export function test_parse_content_length(mutable t: &testing::T) {
    let tests: [struct { cl: string, want: int64 }] = [
        struct { cl: string, want: int64 } { cl: "3", want: 3 },
        struct { cl: string, want: int64 } { cl: "+3", want: -1 },
        struct { cl: string, want: int64 } { cl: "-3", want: -1 },
        struct { cl: string, want: int64 } { cl: "9223372036854775807", want: 9223372036854775807 },
        struct { cl: string, want: int64 } { cl: "9223372036854775808", want: -1 }
    ]
    for tt in tests {
        {
            let got = parse_content_length(tt.cl)
            if got != tt.want {
                t.errorf("%q:\n\tgot=%d\n\twant=%d", tt.cl, got, tt.want)
            }
        }
    }
}

// Ensure that httptest.Recorder panics when given a non-3 digit (XXX)
// status HTTP code. See https://golang.org/issues/45353
export function test_recorder_panics_on_non_xxx_status_code(mutable t: &testing::T) {
    let bad_codes = [-100, 0, 99, 1000, 20000]
    for bad_code in bad_codes {
        t.run(fmt::sprintf("Code=%d", bad_code), function(mutable t: &testing::T) {
            defer function() {
                {
                    let r = recover()
                    if r == nil {
                        t.fatal("Expected a panic")
                    }
                }
            }()
            let handler = function(rw: http::ResponseWriter, _: &http::Request) {
                rw.write_header(bad_code)
            }
            let (r, _) = http::new_request("GET", "http://example.org/", nil)
            let rw = new_recorder()
            handler(rw, r)
        })
    }
}
