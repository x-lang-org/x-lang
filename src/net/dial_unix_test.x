// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/net/dial_unix_test.go
module net

import context
import errors
import syscall
import testing
import time

function init() {
    is_eaddrinuse = function(err: Error) -> boolean {
        return errors::is(err, syscall::EADDRINUSE)
    }
}

// Issue 16523
export function test_dial_context_cancel_race(mutable t: &testing::T) {
    let old_connect_func = connect_func
    let old_getsockopt_int_func = getsockopt_int_func
    let old_test_hook_canceled_dial = test_hook_canceled_dial
    defer function() {
        connect_func = old_connect_func
        getsockopt_int_func = old_getsockopt_int_func
        test_hook_canceled_dial = old_test_hook_canceled_dial
    }()
    let ln = new_local_listener(t, "tcp")
    let listener_done = Channel<struct {}>::new()
    concurrently { function() {
        defer listener_done.close()
        let (c, err) = ln.accept()
        if err == nil {
            c.close()
        }
    }() }
    defer function() {
        listener_done.receive()
    }()
    defer ln.close()
    let saw_cancel = Channel<boolean>::new(1)
    test_hook_canceled_dial = function() {
        saw_cancel.send(true)
    }
    let (ctx, cancel_ctx) = context::with_cancel(context::background())
    connect_func = function(fd: integer, addr: syscall::Sockaddr) -> Error {
        let err = old_connect_func(fd, addr)
        t.common.logf("connect(%d, addr) = %v", fd, err)
        if err == nil {
            return syscall::EINPROGRESS
        }
        return err
    }
    getsockopt_int_func = function(fd: integer, level: integer, opt: integer) -> (integer, Error) {
        let mutable val: integer = 0
        let mutable err: Error = nil
        (val, err) = old_getsockopt_int_func(fd, level, opt)
        t.common.logf("getsockoptIntFunc(%d, %d, %d) = (%v, %v)", fd, level, opt, val, err)
        if level == syscall::SOL_SOCKET and opt == syscall::SO_ERROR and err == nil and val == 0 {
            t.common.logf("canceling context")
            cancel_ctx()
            wait race {
                saw_cancel.receive() => {
                    t.common.logf("saw cancel")
                }
                time::after(5 * time::SECOND).receive() => {
                    t.common.errorf("didn't see cancel after 5 seconds")
                }
            }
        }
        return (val, err)
    }
    let mutable d = Dialer {}
    let (c, err) = d.dial_context(ctx, "tcp", ln.addr().string())
    if err == nil {
        c.close()
        t.common.fatal("unexpected successful dial; want context canceled error")
    }
    wait race {
        ctx.done().receive() => {
        }
        time::after(5 * time::SECOND).receive() => {
            t.common.fatal("expected context to be canceled")
        }
    }
    let (oe, ok) = try_as<&OpError>(err)
    if not ok or oe.op != "dial" {
        t.common.fatalf("Dial error = %#v; want dial *OpError", err)
    }
    if oe.err != err_canceled {
        t.common.errorf("DialContext = (%v, %v); want OpError with error %v", c, err, err_canceled)
    }
}
