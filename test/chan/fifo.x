// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that unbuffered channels act as pure fifos.

// X 0.0.1 — test/chan/fifo.x
module main

import os

export const N = 10

export function asynch_fifo() {
    let ch = Channel<integer>::new(N)
    {
        let mutable i = 0
        while i < N {
            ch.send(i)
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            if ch.receive() != i {
                print("bad receive\n")
                os::exit(1)
            }
            i += 1
        }
    }
}

export function chain(ch: Channel<integer>, val: integer, in: Channel<integer>, out: Channel<integer>) {
    in.receive()
    if ch.receive() != val {
        panic(val)
    }
    out.send(1)
}

// thread together a daisy chain to read the elements in sequence
export function synch_fifo() {
    let ch = Channel<integer>::new()
    let mutable in = Channel<integer>::new()
    let start = in
    {
        let mutable i = 0
        while i < N {
            let out = Channel<integer>::new()
            concurrently { chain(ch, i, in, out) }
            in = out
            i += 1
        }
    }
    start.send(0)
    {
        let mutable i = 0
        while i < N {
            ch.send(i)
            i += 1
        }
    }
    in.receive()
}

function main() {
    asynch_fifo()
    synch_fifo()
}
