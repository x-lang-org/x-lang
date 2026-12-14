// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the situation in which two cases of a select can
// both end up running. See http://codereview.appspot.com/180068.

// X 0.0.1 — test/chan/doubleselect.x
module main

import flag
import runtime

let iterations: &integer = flag::int_val("n", 100000, "number of iterations")

// sender sends a counter to one of four different channels. If two
// cases both end up running in the same iteration, the same value will be sent
// to two different channels.
function sender(n: integer, c1: Channel<integer>, c2: Channel<integer>, c3: Channel<integer>, c4: Channel<integer>) {
    defer c1.close()
    defer c2.close()
    defer c3.close()
    defer c4.close()
    {
        let mutable i = 0
        while i < n {
            wait race {
                c1.send(i) => {
                }
                c2.send(i) => {
                }
                c3.send(i) => {
                }
                c4.send(i) => {
                }
            }
            i += 1
        }
    }
}

// mux receives the values from sender and forwards them onto another channel.
// It would be simpler to just have sender's four cases all be the same
// channel, but this doesn't actually trigger the bug.
function mux(out: Channel<integer>, in: Channel<integer>, done: Channel<boolean>) {
    for v in in {
        out.send(v)
    }
    done.send(true)
}

// recver gets a steam of values from the four mux's and checks for duplicates.
function recver(in: Channel<integer>) {
    let mutable seen = ({integer: boolean})::new()
    for v in in {
        {
            let (_, ok) = seen[v]
            if ok {
                println("got duplicate value: ", v)
                panic("fail")
            }
        }
        seen[v] = true
    }
}

function main() {
    runtime::gomaxprocs(2)
    flag::parse()
    let c1 = Channel<integer>::new()
    let c2 = Channel<integer>::new()
    let c3 = Channel<integer>::new()
    let c4 = Channel<integer>::new()
    let done = Channel<boolean>::new()
    let cmux = Channel<integer>::new()
    concurrently { sender(*iterations, c1, c2, c3, c4) }
    concurrently { mux(cmux, c1, done) }
    concurrently { mux(cmux, c2, done) }
    concurrently { mux(cmux, c3, done) }
    concurrently { mux(cmux, c4, done) }
    concurrently { function() {
        done.receive()
        done.receive()
        done.receive()
        done.receive()
        cmux.close()
    }() }
    recver(cmux)
}
