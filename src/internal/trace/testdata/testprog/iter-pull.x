// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests coroutine switches.

//x:build ignore

module main

import iter
import log
import os
import runtime.trace
import sync

function main() {
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    let mutable i = pull_range(100)
    loop {
        let (_, mutable ok) = i.next()
        if not ok {
            break
        }
    }
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    let mutable iter_chans: [Channel<IntIter>; 2] = ([Channel<IntIter>; 2])::zero()
    wg.add(2)
    iter_chans[0] = Channel<IntIter>::new()
    iter_chans[1] = Channel<IntIter>::new()
    concurrently { function() {
            defer wg.done()
            let mutable iter_1 = pull_range(100)
            iter_chans[1].send(iter_1)
            for i_1 in iter_chans[0] {
                let (_, mutable ok_1) = i_1.next()
                if not ok_1 {
                    close(iter_chans[1])
                    break
                }
                iter_chans[1].send(i_1)
            }
        }() }
    concurrently { function() {
            defer wg.done()
            for i_2 in iter_chans[1] {
                let (_, mutable ok_2) = i_2.next()
                if not ok_2 {
                    close(iter_chans[0])
                    break
                }
                iter_chans[0].send(i_2)
            }
        }() }
    wg.wait()
    trace::stop()
}

function pull_range(mutable n: integer) -> IntIter {
    let (mutable next, mutable stop) = iter::pull(function(mutable yield: (v: integer) -> boolean) {
        for i in 0..<n {
            yield(i)
        }
    })
    return IntIter { next: next, stop: stop }
}

struct IntIter {
    next: () -> (integer, boolean),
    stop: () -> unit,
}
