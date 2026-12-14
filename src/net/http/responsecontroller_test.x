// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/responsecontroller_test.go
module http_test

import errors
import fmt
import io
import net.http as .
import os
import sync
import testing
import time

export function test_response_controller_flush(t: &testing::T) {
    run(t, test_response_controller_flush_inner)
}

function test_response_controller_flush_inner(mutable t: &testing::T, mode: TestMode) {
    let continuec = Channel<struct {}>::new()
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable ctl = new_response_controller(w)
        w.write("one" as [byte])
        {
            let err = ctl.flush()
            if err != nil {
                t.common.errorf("ctl.Flush() = %v, want nil", err)
                return
            }
        }
        continuec.receive()
        w.write("two" as [byte])
    } as HandlerFunc)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatalf("unexpected connection error: %v", err)
    }
    defer res.body.close()
    let buf = ([byte])::with_length(16)
    let mutable n: integer = 0
    (n, err) = res.body.read(buf)
    continuec.close()
    if err != nil or buf[..<n] as string != "one" {
        t.common.fatalf("Body.Read = %q, %v, want %q, nil", buf[..<n] as string, err, "one")
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    if err != nil or got as string != "two" {
        t.common.fatalf("Body.Read = %q, %v, want %q, nil", got as string, err, "two")
    }
}

export function test_response_controller_hijack(t: &testing::T) {
    run(t, test_response_controller_hijack_inner, http3_skipped_mode)
}

function test_response_controller_hijack_inner(mutable t: &testing::T, mode: TestMode) {
    const HEADER = "X-Header"
    const VALUE = "set"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable ctl = new_response_controller(w)
        let (c, _, err) = ctl.hijack()
        if mode == HTTP2_MODE {
            if err == nil {
                t.common.errorf("ctl.Hijack = nil, want error")
            }
            w.header().set(HEADER, VALUE)
            return
        }
        if err != nil {
            t.common.errorf("ctl.Hijack = _, _, %v, want _, _, nil", err)
            return
        }
        fmt::fprintf(c, "HTTP/1.0 200 OK\r\n%v: %v\r\nContent-Length: 0\r\n\r\n", HEADER, VALUE)
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = res.header.get(HEADER)
        let want = VALUE
        if got != want {
            t.common.errorf("response header %q = %q, want %q", HEADER, got, want)
        }
    }
}

export function test_response_controller_set_past_write_deadline(t: &testing::T) {
    run(t, test_response_controller_set_past_write_deadline_inner, http3_skipped_mode)
}

function test_response_controller_set_past_write_deadline_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable ctl = new_response_controller(w)
        w.write("one" as [byte])
        {
            let err = ctl.flush()
            if err != nil {
                t.common.errorf("before setting deadline: ctl.Flush() = %v, want nil", err)
            }
        }
        {
            let err = ctl.set_write_deadline(time::now().add(-10 * time::SECOND))
            if err != nil {
                t.common.errorf("ctl.SetWriteDeadline() = %v, want nil", err)
            }
        }
        w.write("two" as [byte])
        {
            let err = ctl.flush()
            if err == nil {
                t.common.errorf("after setting deadline: ctl.Flush() = nil, want non-nil")
            }
        }
        {
            let err = ctl.set_write_deadline(time::now().add(1 * time::HOUR))
            if err != nil {
                t.common.errorf("ctl.SetWriteDeadline() = %v, want nil", err)
            }
        }
        w.write("three" as [byte])
        {
            let err = ctl.flush()
            if err == nil {
                t.common.errorf("after resetting deadline: ctl.Flush() = nil, want non-nil")
            }
        }
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatalf("unexpected connection error: %v", err)
    }
    defer res.body.close()
    let (b, _) = io::read_all(res.body)
    if b as string != "one" {
        t.common.errorf("unexpected body: %q", b as string)
    }
}

export function test_response_controller_set_future_write_deadline(t: &testing::T) {
    run(t, test_response_controller_set_future_write_deadline_inner, http3_skipped_mode)
}

function test_response_controller_set_future_write_deadline_inner(mutable t: &testing::T, mode: TestMode) {
    let errc = Channel<Error>::new(1)
    let startwritec = Channel<struct {}>::new()
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable ctl = new_response_controller(w)
        w.write_header(200)
        {
            let err = ctl.flush()
            if err != nil {
                t.common.errorf("ctl.Flush() = %v, want nil", err)
            }
        }
        startwritec.receive()
        {
            let err = ctl.set_write_deadline(time::now().add(1 * time::MILLISECOND))
            if err != nil {
                t.common.errorf("ctl.SetWriteDeadline() = %v, want nil", err)
            }
        }
        let (_, err) = io::copy(w, 'a' as NeverEnding)
        errc.send(err)
    } as HandlerFunc)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    startwritec.close()
    if err != nil {
        t.common.fatalf("unexpected connection error: %v", err)
    }
    defer res.body.close()
    (_, err) = io::copy(io::discard, res.body)
    if err == nil {
        t.common.errorf("client reading from truncated request body: got nil error, want non-nil")
    }
    err = errc.receive()
    if not errors::is(err, os::err_deadline_exceeded) {
        t.common.errorf("server timed out writing request body: got err %v; want os.ErrDeadlineExceeded", err)
    }
}

export function test_response_controller_set_past_read_deadline(t: &testing::T) {
    run(t, test_response_controller_set_past_read_deadline_inner, http3_skipped_mode)
}

function test_response_controller_set_past_read_deadline_inner(mutable t: &testing::T, mode: TestMode) {
    let readc = Channel<struct {}>::new()
    let donec = Channel<struct {}>::new()
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        defer donec.close()
        let mutable ctl = new_response_controller(w)
        let mutable b = ([byte])::with_length(3)
        let (n, mutable err) = io::read_full(r.body, b)
        b = b[..<n]
        if err != nil or b as string != "one" {
            t.common.errorf("before setting read deadline: Read = %v, %q, want nil, %q", err, b as string, "one")
            return
        }
        {
            let err = ctl.set_read_deadline(time::now())
            if err != nil {
                t.common.errorf("ctl.SetReadDeadline() = %v, want nil", err)
                return
            }
        }
        (b, err) = io::read_all(r.body)
        if err == nil or b as string != "" {
            t.common.errorf("after setting read deadline: Read = %q, nil, want error", b as string)
        }
        readc.close()
        {
            let err = ctl.set_read_deadline(time::Time {})
            if err != nil {
                t.common.errorf("ctl.SetReadDeadline() = %v, want nil", err)
                return
            }
        }
        (b, err) = io::read_all(r.body)
        if err == nil {
            t.common.errorf("after resetting read deadline: Read = %q, nil, want error", b as string)
        }
    } as HandlerFunc)
    let (pr, mutable pw) = io::pipe()
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        defer pw.close()
        pw.write("one" as [byte])
        wait race {
            readc.receive() => {
            }
            donec.receive() => {
                wait race {
                    readc.receive() => {
                    }
                    _ => {
                        t.common.errorf("server handler unexpectedly exited without closing readc")
                        return
                    }
                }
            }
        }
        pw.write("two" as [byte])
    }() }
    defer wg.wait()
    let (res, err) = cst.c.post(cst.ts.url, "text/foo", pr)
    if err == nil {
        defer res.body.close()
    }
}

export function test_response_controller_set_future_read_deadline(t: &testing::T) {
    run(t, test_response_controller_set_future_read_deadline_inner, http3_skipped_mode)
}

function test_response_controller_set_future_read_deadline_inner(mutable t: &testing::T, mode: TestMode) {
    let resp_body = "response body"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, req: &Request) {
        let mutable ctl = new_response_controller(w)
        {
            let err = ctl.set_read_deadline(time::now().add(1 * time::MILLISECOND))
            if err != nil {
                t.common.errorf("ctl.SetReadDeadline() = %v, want nil", err)
            }
        }
        let (_, err) = io::copy(io::discard, req.body)
        if not errors::is(err, os::err_deadline_exceeded) {
            t.common.errorf("server timed out reading request body: got err %v; want os.ErrDeadlineExceeded", err)
        }
        w.write(resp_body as [byte])
    } as HandlerFunc)
    let (pr, mutable pw) = io::pipe()
    let (res, mutable err) = cst.c.post(cst.ts.url, "text/apocryphal", pr)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    if got as string != resp_body or err != nil {
        t.common.errorf("client read response body: %q, %v; want %q, nil", got as string, err, resp_body)
    }
    pw.close()
}

struct WrapWriter {
    export response_writer: ResponseWriter,
}

export function (self_recv: WrapWriter).header() -> http::Header {
    return self_recv.response_writer.header()
}

export function (self_recv: WrapWriter).write(p_0: [byte]) -> (integer, Error) {
    return self_recv.response_writer.write(p_0)
}

export function (self_recv: WrapWriter).write_header(status_code: integer) {
    self_recv.response_writer.write_header(status_code)
}

export function (w: WrapWriter).unwrap() -> ResponseWriter {
    return w.response_writer
}

export function test_wrapped_response_controller(t: &testing::T) {
    run(t, test_wrapped_response_controller_inner, http3_skipped_mode)
}

function test_wrapped_response_controller_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(mutable w: ResponseWriter, r: &Request) {
        w = WrapWriter { response_writer: w }
        let mutable ctl = new_response_controller(w)
        {
            let err = ctl.flush()
            if err != nil {
                t.common.errorf("ctl.Flush() = %v, want nil", err)
            }
        }
        {
            let err = ctl.set_read_deadline(time::Time {})
            if err != nil {
                t.common.errorf("ctl.SetReadDeadline() = %v, want nil", err)
            }
        }
        {
            let err = ctl.set_write_deadline(time::Time {})
            if err != nil {
                t.common.errorf("ctl.SetWriteDeadline() = %v, want nil", err)
            }
        }
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatalf("unexpected connection error: %v", err)
    }
    io::copy(io::discard, res.body)
    defer res.body.close()
}

export function test_response_controller_enable_full_duplex(t: &testing::T) {
    run(t, test_response_controller_enable_full_duplex_inner, http3_skipped_mode)
}

function test_response_controller_enable_full_duplex_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, req: &Request) {
        let mutable ctl = new_response_controller(w)
        {
            let err = ctl.enable_full_duplex()
            if err != nil {
                if mode != HTTP2_MODE {
                    t.common.errorf("ctl.EnableFullDuplex() = %v, want nil", err)
                }
            }
        }
        w.write_header(200)
        ctl.flush()
        loop {
            let buf: [byte; 1] = ([byte; 1])::zero()
            let (n, err) = req.body.read(buf[..])
            if n != 1 or err != nil {
                break
            }
            w.write(buf[..])
            ctl.flush()
        }
    } as HandlerFunc)
    let (pr, mutable pw) = io::pipe()
    let (res, err) = cst.c.post(cst.ts.url, "text/apocryphal", pr)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    {
        let mutable i = 0 as byte
        while i < 10 {
            {
                let (_, err) = pw.write([i])
                if err != nil {
                    t.common.fatalf("Write: %v", err)
                }
            }
            let buf: [byte; 1] = ([byte; 1])::zero()
            {
                let (n, err) = res.body.read(buf[..])
                if n != 1 or err != nil {
                    t.common.fatalf("Read: %v, %v", n, err)
                }
            }
            if buf[0] != i {
                t.common.fatalf("read byte %v, want %v", buf[0], i)
            }
            i += 1
        }
    }
    pw.close()
}

export function test_issue58237(mutable t: &testing::T) {
    let mutable cst = new_client_server_test(t, HTTP2_MODE, function(w: ResponseWriter, req: &Request) {
        let mutable ctl = new_response_controller(w)
        {
            let err = ctl.set_read_deadline(time::now().add(1 * time::MILLISECOND))
            if err != nil {
                t.common.errorf("ctl.SetReadDeadline() = %v, want nil", err)
            }
        }
        time::sleep(10 * time::MILLISECOND)
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}
