// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/signal/signal_plan9.go
module signal

import os
import syscall

let mutable sigtab = ({os::Signal: integer})::new()

// Defined by the runtime package.
extern function signal_disable(_: uint32)

extern function signal_enable(_: uint32)

extern function signal_ignore(_: uint32)

extern function signal_ignored_inner(_: uint32) -> boolean

extern function signal_recv() -> string

function init() {
    watch_signal_loop = loop_count
}

function loop_count() {
    loop {
        process(signal_recv() as syscall::Note)
    }
}

const NUM_SIG = 256

function signum(sig: os::Signal) -> integer {
    when sig is {
        syscall::Note as sig => {
            let (mutable n, ok) = sigtab[sig]
            if not ok {
                n = sigtab.length() + 1
                if n > NUM_SIG {
                    return -1
                }
                sigtab[sig] = n
            }
            return n
        }
        _ => {
            return -1
        }
    }
}

function enable_signal(sig: integer) {
    signal_enable(sig as uint32)
}

function disable_signal(sig: integer) {
    signal_disable(sig as uint32)
}

function ignore_signal(sig: integer) {
    signal_ignore(sig as uint32)
}

function signal_ignored(sig: integer) -> boolean {
    return signal_ignored_inner(sig as uint32)
}
