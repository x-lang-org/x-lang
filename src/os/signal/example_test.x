// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/signal/example_test.x
module signal_test

import fmt
import os
import os.signal

export function example_notify() {
    let c = Channel<os::Signal>::new(1)
    signal::notify(c, os::interrupt)
    let s = c.receive()
    fmt::println("Got signal:", s)
}

export function example_notify_all_signals() {
    let c = Channel<os::Signal>::new(1)
    signal::notify(c)
    let s = c.receive()
    fmt::println("Got signal:", s)
}
