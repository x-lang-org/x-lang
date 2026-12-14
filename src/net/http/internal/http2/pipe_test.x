// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/pipe_test.go
module http2

import bytes
import errors
import io
import testing

export function test_pipe_close(mutable t: &testing::T) {
    let mutable p = Pipe {}
    p.b = &bytes::Buffer {}
    let a = errors::new("a")
    let b = errors::new("b")
    p.close_with_error(a)
    p.close_with_error(b)
    let (_, err) = p.read(([byte])::with_length(1))
    if err != a {
        t.common.errorf("err = %v want %v", err, a)
    }
}

export function test_pipe_done_chan(mutable t: &testing::T) {
    let mutable p = Pipe {}
    let done = p.done()
    wait race {
        done.receive() => {
            t.common.fatal("done too soon")
        }
        _ => {
        }
    }
    p.close_with_error(io::eof)
    wait race {
        done.receive() => {
        }
        _ => {
            t.common.fatal("should be done")
        }
    }
}

export function test_pipe_done_chan_err_first(mutable t: &testing::T) {
    let mutable p = Pipe {}
    p.close_with_error(io::eof)
    let done = p.done()
    wait race {
        done.receive() => {
        }
        _ => {
            t.common.fatal("should be done")
        }
    }
}

export function test_pipe_done_chan_break(mutable t: &testing::T) {
    let mutable p = Pipe {}
    let done = p.done()
    wait race {
        done.receive() => {
            t.common.fatal("done too soon")
        }
        _ => {
        }
    }
    p.break_with_error(io::eof)
    wait race {
        done.receive() => {
        }
        _ => {
            t.common.fatal("should be done")
        }
    }
}

export function test_pipe_done_chan_break_err_first(mutable t: &testing::T) {
    let mutable p = Pipe {}
    p.break_with_error(io::eof)
    let done = p.done()
    wait race {
        done.receive() => {
        }
        _ => {
            t.common.fatal("should be done")
        }
    }
}

export function test_pipe_close_with_error(mutable t: &testing::T) {
    let mutable p = &Pipe { b: &bytes::Buffer {} }
    const BODY = "foo"
    io::write_string(p, BODY)
    let a = errors::new("test error")
    p.close_with_error(a)
    let (all, err) = io::read_all(p)
    if all as string != BODY {
        t.common.errorf("read bytes = %q; want %q", all, BODY)
    }
    if err != a {
        t.common.logf("read error = %v, %v", err, a)
    }
    if p.len() != 0 {
        t.common.errorf("pipe should have 0 unread bytes")
    }
    {
        let (n, err) = p.write("abc" as [byte])
        if err != err_closed_pipe_write or n != 0 {
            t.common.errorf("Write(abc) after close\ngot %v, %v\nwant 0, %v", n, err, err_closed_pipe_write)
        }
    }
    {
        let (n, err) = p.read(([byte])::with_length(1))
        if err == nil or n != 0 {
            t.common.errorf("Read() after close\ngot %v, nil\nwant 0, %v", n, err_closed_pipe_write)
        }
    }
    if p.len() != 0 {
        t.common.errorf("pipe should have 0 unread bytes")
    }
}

export function test_pipe_break_with_error(mutable t: &testing::T) {
    let mutable p = &Pipe { b: &bytes::Buffer {} }
    io::write_string(p, "foo")
    let a = errors::new("test err")
    p.break_with_error(a)
    let (all, err) = io::read_all(p)
    if all as string != "" {
        t.common.errorf("read bytes = %q; want empty string", all)
    }
    if err != a {
        t.common.logf("read error = %v, %v", err, a)
    }
    if p.b != nil {
        t.common.errorf("buffer should be nil after BreakWithError")
    }
    if p.len() != 3 {
        t.common.errorf("pipe should have 3 unread bytes")
    }
    {
        let (n, err) = p.write("abc" as [byte])
        if err != err_closed_pipe_write or n != 0 {
            t.common.errorf("Write(abc) after break\ngot %v, %v\nwant 0, errClosedPipeWrite", n, err)
        }
    }
    if p.b != nil {
        t.common.errorf("buffer should be nil after Write")
    }
    if p.len() != 3 {
        t.common.errorf("pipe should have 6 unread bytes")
    }
    {
        let (n, err) = p.read(([byte])::with_length(1))
        if err == nil or n != 0 {
            t.common.errorf("Read() after close\ngot %v, nil\nwant 0, not nil", n)
        }
    }
}
