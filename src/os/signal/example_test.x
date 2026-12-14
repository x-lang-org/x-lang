// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/signal/example_test.go
module signal_test

import fmt
import os
import os.signal
import unsafe as _

//go:linkname example_notify os/signal.ExampleNotify
export function example_notify() {
    let c = Channel<os::Signal>::new(1)
    signal::notify(c, os::interrupt)
    let s = c.receive()
    fmt::println("Got signal:", s)
}

//go:linkname example_notify_all_signals os/signal.ExampleNotify_allSignals
export function example_notify_all_signals() {
    let c = Channel<os::Signal>::new(1)
    signal::notify(c)
    let s = c.receive()
    fmt::println("Got signal:", s)
}
