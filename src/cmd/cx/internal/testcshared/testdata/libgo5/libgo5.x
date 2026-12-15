// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import os
import os.signal
import syscall
import time

// The channel used to read SIGIO signals.
let mutable sigio_chan: Channel<os::Signal>

// CatchSIGIO starts catching SIGIO signals.
//
//export CatchSIGIO
export function catch_sigio() {
    sigio_chan = Channel<os::Signal>::new(1)
    signal::notify(sigio_chan, syscall::SIGIO)
}

// ResetSIGIO stops catching SIGIO signals.
//
//export ResetSIGIO
export function reset_sigio() {
    signal::reset(syscall::SIGIO)
}

// AwaitSIGIO blocks indefinitely until a SIGIO is reported.
//
//export AwaitSIGIO
export function await_sigio() {
    sigio_chan.receive()
}

// SawSIGIO reports whether we saw a SIGIO within a brief pause.
//
//export SawSIGIO
export function saw_sigio() -> boolean {
    let mutable timer = time::new_timer(100 * time::MILLISECOND)
    wait race {
        sigio_chan.receive() => {
            timer.stop()
            return true
        }
        timer.c.receive() => {
            return false
        }
    }
}

function main() {
}
