// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/signal/example_unix_test.go
module signal_test

import context
import fmt
import log
import os
import os.signal
import unsafe as _

//go:linkname never_ready os/signal.neverReady
let never_ready = Channel<struct {}>::new()

//go:linkname example_notify_context os/signal.ExampleNotifyContext
// This example passes a context with a signal to tell a blocking function that
// it should abandon its work after a signal is received.
export function example_notify_context() {
    let (ctx, stop) = signal::notify_context(context::background(), os::interrupt)
    defer stop()
    let (mutable p, err) = os::find_process(os::getpid())
    if err != nil {
        log::fatal(err)
    }
    {
        let err = p.signal(os::interrupt)
        if err != nil {
            log::fatal(err)
        }
    }
    wait race {
        never_ready.receive() => {
            fmt::println("ready")
        }
        ctx.done().receive() => {
            fmt::println(ctx.err())
            stop()
        }
    }
}
