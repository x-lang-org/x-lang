// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/pipe.go
module net

import io
import os
import sync
import time

// PipeDeadline is an abstraction for handling timeouts.
struct PipeDeadline {
    mu: sync::Mutex,
    timer: &time::Timer,
    cancel: Channel<struct {}>,
}

function make_pipe_deadline() -> PipeDeadline {
    return PipeDeadline { cancel: Channel<struct {}>::new() }
}

// PipeDeadline.set sets the point in time when the deadline will time out.
// A timeout event is signaled by closing the channel returned by waiter.
// Once a timeout has occurred, the deadline can be refreshed by specifying a
// t value in the future.
// A zero value for t prevents timeout.
function (mutable d: &PipeDeadline).set(t: time::Time) {
    d.mu.lock()
    defer d.mu.unlock()
    if d.timer != nil and not d.timer.stop() {
        d.cancel.receive()
    }
    d.timer = nil
    let closed = is_closed_chan(d.cancel)
    if t.is_zero() {
        if closed {
            d.cancel = Channel<struct {}>::new()
        }
        return
    }
    {
        let dur = time::until(t)
        if dur > 0 {
            if closed {
                d.cancel = Channel<struct {}>::new()
            }
            d.timer = time::after_func(dur, function() {
                d.cancel.close()
            })
            return
        }
    }
    if not closed {
        d.cancel.close()
    }
}

// PipeDeadline.wait returns a channel that is closed when the deadline is exceeded.
function (mutable d: &PipeDeadline).wait() -> Channel<struct {}> {
    d.mu.lock()
    defer d.mu.unlock()
    return d.cancel
}

function is_closed_chan(c: Channel<struct {}>) -> boolean {
    wait race {
        c.receive() => {
            return true
        }
        _ => {
            return false
        }
    }
}

struct PipeAddr {}

export function (PipeAddr).network() -> string {
    return "pipe"
}

export function (PipeAddr).string() -> string {
    return "pipe"
}

struct Pipe {
    wr_mu: sync::Mutex,
    rd_rx: Channel<[byte]>,
    rd_tx: Channel<integer>,
    wr_tx: Channel<[byte]>,
    wr_rx: Channel<integer>,
    once: sync::Once,
    local_done: Channel<struct {}>,
    remote_done: Channel<struct {}>,
    read_deadline: PipeDeadline,
    write_deadline: PipeDeadline,
}

// pipe creates a synchronous, in-memory, full duplex
// network connection; both ends implement the `Conn` interface.
// Reads on one end are matched with writes on the other,
// copying data directly between the two; there is no internal
// buffering.
export function pipe() -> (Conn, Conn) {
    let cb1 = Channel<[byte]>::new()
    let cb2 = Channel<[byte]>::new()
    let cn1 = Channel<integer>::new()
    let cn2 = Channel<integer>::new()
    let done1 = Channel<struct {}>::new()
    let done2 = Channel<struct {}>::new()
    let p1 = &Pipe {
        rd_rx: cb1,
        rd_tx: cn1,
        wr_tx: cb2,
        wr_rx: cn2,
        local_done: done1,
        remote_done: done2,
        read_deadline: make_pipe_deadline(),
        write_deadline: make_pipe_deadline(),
    }
    let p2 = &Pipe {
        rd_rx: cb2,
        rd_tx: cn2,
        wr_tx: cb1,
        wr_rx: cn1,
        local_done: done2,
        remote_done: done1,
        read_deadline: make_pipe_deadline(),
        write_deadline: make_pipe_deadline(),
    }
    return (p1, p2)
}

export function (&Pipe).local_addr() -> Addr {
    return PipeAddr {}
}

export function (&Pipe).remote_addr() -> Addr {
    return PipeAddr {}
}

export function (mutable p: &Pipe).read(b: [byte]) -> (integer, Error) {
    let (n, mutable err) = p.read_inner(b)
    if err != nil and err != io::eof and err != io::err_closed_pipe {
        err = &OpError { op: "read", net: "pipe", err: err }
    }
    return (n, err)
}

function (mutable p: &Pipe).read_inner(b: [byte]) -> (integer, Error) {
    when {
        is_closed_chan(p.local_done) => {
            return (0, io::err_closed_pipe)
        }
        is_closed_chan(p.remote_done) => {
            return (0, io::eof)
        }
        is_closed_chan(p.read_deadline.wait()) => {
            return (0, os::err_deadline_exceeded)
        }
    }
    wait race {
        let bw = p.rd_rx.receive() => {
            let nr = b.copy_from(bw)
            p.rd_tx.send(nr)
            return (nr, nil)
        }
        p.local_done.receive() => {
            return (0, io::err_closed_pipe)
        }
        p.remote_done.receive() => {
            return (0, io::eof)
        }
        p.read_deadline.wait().receive() => {
            return (0, os::err_deadline_exceeded)
        }
    }
}

export function (mutable p: &Pipe).write(b: [byte]) -> (integer, Error) {
    let (n, mutable err) = p.write_inner(b)
    if err != nil and err != io::err_closed_pipe {
        err = &OpError { op: "write", net: "pipe", err: err }
    }
    return (n, err)
}

function (mutable p: &Pipe).write_inner(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    when {
        is_closed_chan(p.local_done) => {
            return (0, io::err_closed_pipe)
        }
        is_closed_chan(p.remote_done) => {
            return (0, io::err_closed_pipe)
        }
        is_closed_chan(p.write_deadline.wait()) => {
            return (0, os::err_deadline_exceeded)
        }
    }
    p.wr_mu.lock()
    defer p.wr_mu.unlock()
    {
        let mutable once = true
        while once or b.length() > 0 {
            wait race {
                p.wr_tx.send(b) => {
                    let nw = p.wr_rx.receive()
                    b = b[nw..]
                    n += nw
                }
                p.local_done.receive() => {
                    return (n, io::err_closed_pipe)
                }
                p.remote_done.receive() => {
                    return (n, io::err_closed_pipe)
                }
                p.write_deadline.wait().receive() => {
                    return (n, os::err_deadline_exceeded)
                }
            }
            once = false
        }
    }
    return (n, nil)
}

export function (mutable p: &Pipe).set_deadline(t: time::Time) -> Error {
    if is_closed_chan(p.local_done) or is_closed_chan(p.remote_done) {
        return io::err_closed_pipe
    }
    p.read_deadline.set(t)
    p.write_deadline.set(t)
    return nil
}

export function (mutable p: &Pipe).set_read_deadline(t: time::Time) -> Error {
    if is_closed_chan(p.local_done) or is_closed_chan(p.remote_done) {
        return io::err_closed_pipe
    }
    p.read_deadline.set(t)
    return nil
}

export function (mutable p: &Pipe).set_write_deadline(t: time::Time) -> Error {
    if is_closed_chan(p.local_done) or is_closed_chan(p.remote_done) {
        return io::err_closed_pipe
    }
    p.write_deadline.set(t)
    return nil
}

export function (mutable p: &Pipe).close() -> Error {
    p.once.do(function() {
        p.local_done.close()
    })
    return nil
}
