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

// SawSIGIO reports whether we saw a SIGIO.
//
//export SawSIGIO
export function saw_sigio() -> C::Int {
    wait race {
        sigio_chan.receive() => {
            return 1
        }
        time::after(5 * time::SECOND).receive() => {
            return 0
        }
    }
}

// ProvokeSIGPIPE provokes a kernel-initiated SIGPIPE.
//
//export ProvokeSIGPIPE
export function provoke_sigpipe() {
    let (mutable r, mutable w, mutable err) = os::pipe()
    if err != nil {
        panic(err)
    }
    r.close()
    defer w.close()
    w.write(("some data" as [byte]))
}

function main() {
}
