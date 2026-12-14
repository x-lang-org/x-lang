// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/base/signal.go
module base

import os
import os.signal
import sync

// interrupted is closed when the go command receives an interrupt signal.
export let interrupted = Channel<struct {}>::new()

// process_signals setups signal handler.
function process_signals() {
    let sig = Channel<os::Signal>::new(1)
    signal::notify(sig, signals_to_ignore...)
    concurrently { function() {
        sig.receive()
        interrupted.close()
    }() }
}

let process_signals_once = sync::once_func(process_signals)

// start_sig_handlers starts the signal handlers.
export function start_sig_handlers() {
    process_signals_once()
}
