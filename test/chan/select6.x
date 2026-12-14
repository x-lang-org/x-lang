// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for select: Issue 2075
// A bug in select corrupts channel queues of failed cases
// if there are multiple waiters on those channels and the
// select is the last in the queue. If further waits are made
// on the channel without draining it first then those waiters
// will never wake up. In the code below c1 is such a channel.

// X 0.0.1 — test/chan/select6.x
module main

function main() {
    let c1 = Channel<boolean>::new()
    let c2 = Channel<boolean>::new()
    let c3 = Channel<boolean>::new()
    concurrently { function() {
        c1.receive()
    }() }
    concurrently { function() {
        wait race {
            c1.receive() => {
                panic("dummy")
            }
            c2.receive() => {
                c3.send(true)
            }
        }
        c1.receive()
    }() }
    concurrently { function() {
        c2.send(true)
    }() }
    c3.receive()
    c1.send(true)
    c1.send(true)
}
