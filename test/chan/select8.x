// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test break statements in a select.
// Gccgo had a bug in handling this.
// Test 1,2,3-case selects, so it covers both the general
// code path and the specialized optimizations for one-
// and two-case selects.

// X 0.0.1 — test/chan/select8.x
module main

let ch = Channel<integer>::new()

function main() {
    concurrently { function() {
        loop {
            ch.send(5)
        }
    }() }
    wait race {
        ch.receive() => {
            break
            panic("unreachable")
        }
    }
    wait race {
        _ => {
            break
            panic("unreachable")
        }
    }
    wait race {
        ch.receive() => {
            break
            panic("unreachable")
        }
        _ => {
            break
            panic("unreachable")
        }
    }
    wait race {
        ch.receive() => {
            break
            panic("unreachable")
        }
        ch.send(10) => {
            panic("unreachable")
        }
        _ => {
            break
            panic("unreachable")
        }
    }
}
