// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/transport_internal_test.go
module http2

import bytes
import compress.gzip
import fmt
import io
import io.fs
import strings
import testing
import time

struct PanicReader {}

export function (PanicReader).read(_: [byte]) -> (integer, Error) {
    panic("unexpected Read")
}

export function (PanicReader).close() -> Error {
    panic("unexpected Close")
}

export function test_actual_content_length(mutable t: &testing::T) {
    let tests: [struct { req: &ClientRequest, want: int64 }] = [struct { req: &ClientRequest, want: int64 } { req: &ClientRequest { body: PanicReader {} }, want: -1 }, struct { req: &ClientRequest, want: int64 } { req: &ClientRequest { body: nil, content_length: 5 }, want: 0 }, struct { req: &ClientRequest, want: int64 } { req: &ClientRequest { body: PanicReader {}, content_length: 5 }, want: 5 }, struct { req: &ClientRequest, want: int64 } { req: &ClientRequest { body: no_body }, want: 0 }]
    for (i, tt) in tests {
        let got = actual_content_length(tt.req)
        if got != tt.want {
            t.errorf("test[%d]: got %d; want %d", i, got, tt.want)
        }
    }
}

// Tests that gzipReader doesn't crash on a second Read call following
// the first Read call's gzip.NewReader returning an error.
export function test_gzip_reader_double_read_crash(mutable t: &testing::T) {
    let mutable gz = &GzipReader { body: io::nop_closer(strings::new_reader("0123456789")) }
    let buf: [byte; 1] = ([byte; 1])::zero()
    let (mutable n, err1) = gz.read(buf[..])
    if n != 0 or not strings::contains(fmt::sprint(err1), "invalid header") {
        t.fatalf("Read = %v, %v; want 0, invalid header", n, err1)
    }
    let mutable err2: Error = nil
    (n, err2) = gz.read(buf[..])
    if n != 0 or err2 != err1 {
        t.fatalf("second Read = %v, %v; want 0, %v", n, err2, err1)
    }
}

export function test_gzip_reader_read_after_close(mutable t: &testing::T) {
    let mutable body = bytes::Buffer {}
    let mutable w = gzip::new_writer(&body)
    w.write("012345679" as [byte])
    w.close()
    let mutable gz = &GzipReader { body: io::nop_closer(&body) }
    let buf: [byte; 1] = ([byte; 1])::zero()
    let (mutable n, mutable err) = gz.read(buf[..])
    if n != 1 or err != nil {
        t.fatalf("first Read = %v, %v; want 1, nil", n, err)
    }
    {
        let err = gz.close()
        if err != nil {
            t.fatalf("gz Close error: %v", err)
        }
    }
    (n, err) = gz.read(buf[..])
    if n != 0 or err != fs::err_closed {
        t.fatalf("Read after close = %v, %v; want 0, fs.ErrClosed", n, err)
    }
}

export function test_authority_addr(mutable t: &testing::T) {
    let tests: [struct { scheme: string, authority: string, want: string }] = [
        struct { scheme: string, authority: string, want: string } { scheme: "http", authority: "foo.com", want: "foo.com:80" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "foo.com", want: "foo.com:443" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "foo.com:", want: "foo.com:443" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "foo.com:1234", want: "foo.com:1234" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "1.2.3.4:1234", want: "1.2.3.4:1234" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "1.2.3.4", want: "1.2.3.4:443" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "1.2.3.4:", want: "1.2.3.4:443" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "[::1]:1234", want: "[::1]:1234" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "[::1]", want: "[::1]:443" },
        struct { scheme: string, authority: string, want: string } { scheme: "https", authority: "[::1]:", want: "[::1]:443" }
    ]
    for tt in tests {
        let got = authority_addr(tt.scheme, tt.authority)
        if got != tt.want {
            t.errorf("authorityAddr(%q, %q) = %q; want %q", tt.scheme, tt.authority, got, tt.want)
        }
    }
}

// Issue 25009: use Request.GetBody if present, even if it seems like
// we might not need it. Apparently something else can still read from
// the original request body. Data race? In any case, rewinding
// unconditionally on retry is a nicer model anyway and should
// simplify code in the future (after the Go 1.11 freeze)
export function test_transport_uses_get_body_when_present(mutable t: &testing::T) {
    let mutable calls = 0
    let some_body = function() -> io::ReadCloser {
        return Anon_transport_internal_test_0 { read_closer: io::nop_closer(bytes::new_reader(nil)) }
    }
    let req = &ClientRequest { body: some_body(), get_body: function() -> (io::ReadCloser, Error) {
        calls += 1
        return (some_body(), nil)
    } }
    let (req2, err) = should_retry_request(req, err_client_conn_unusable_inner)
    if err != nil {
        t.fatal(err)
    }
    if calls != 1 {
        t.errorf("Calls = %d; want 1", calls)
    }
    if req2 == req {
        t.error("req2 changed")
    }
    if req2 == nil {
        t.fatal("req2 is nil")
    }
    if req2.body == nil {
        t.fatal("req2.Body is nil")
    }
    if req2.get_body == nil {
        t.fatal("req2.GetBody is nil")
    }
    if req2.body == req.body {
        t.error("req2.Body unchanged")
    }
}

export function test_client_conn_too_idle(mutable t: &testing::T) {
    let tests: [struct { cc: () -> &ClientConn, want: boolean }] = [struct { cc: () -> &ClientConn, want: boolean } { cc: function() -> &ClientConn {
        return &ClientConn { idle_timeout: 5 * time::SECOND, last_idle: time::now().add(-10 * time::SECOND) }
    }, want: true }, struct { cc: () -> &ClientConn, want: boolean } { cc: function() -> &ClientConn {
        return &ClientConn { idle_timeout: 5 * time::SECOND, last_idle: time::Time {} }
    }, want: false }, struct { cc: () -> &ClientConn, want: boolean } { cc: function() -> &ClientConn {
        return &ClientConn { idle_timeout: 60 * time::SECOND, last_idle: time::now().add(-10 * time::SECOND) }
    }, want: false }, struct { cc: () -> &ClientConn, want: boolean } { cc: function() -> &ClientConn {
        return &ClientConn { idle_timeout: 0, last_idle: time::now().add(-10 * time::SECOND) }
    }, want: false }]
    for (i, tt) in tests {
        let got = tt.cc().too_idle_locked()
        if got != tt.want {
            t.errorf("%d. got %v; want %v", i, got, tt.want)
        }
    }
}

struct Anon_transport_internal_test_0 {
    export read_closer: io::ReadCloser,
}

export function (self_recv: Anon_transport_internal_test_0).close() -> Error {
    return self_recv.read_closer.close()
}

export function (self_recv: Anon_transport_internal_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_closer.read(p)
}
