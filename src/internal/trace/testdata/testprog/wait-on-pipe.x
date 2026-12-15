// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests a goroutine sitting blocked in a syscall for
// an entire generation. This is a regression test for
// #65196.

//x:build ignore

module main

import log
import os
import runtime.trace
import syscall
import time

function main() {
    let mutable p: [integer; 2] = ([integer; 2])::zero()
    {
        let mutable err = syscall::pipe(p[..])
        if err != nil {
            log::fatalf("failed to create pipe: %v", err)
        }
    }
    let (mutable rfd, mutable wfd) = (p[0], p[1])
    let mutable done = Channel<struct {}>::new()
    concurrently { function() {
            let mutable data: [byte; 1] = ([byte; 1])::zero()
            let (_, mutable err_1) = syscall::read(rfd, data[..])
            if err_1 != nil {
                log::fatalf("failed to read from pipe: %v", err_1)
            }
            done.send(struct {} {})
        }() }
    time::sleep(10 * time::MILLISECOND)
    {
        let mutable err_2 = trace::start(os::stdout)
        if err_2 != nil {
            log::fatalf("failed to start tracing: %v", err_2)
        }
    }
    time::sleep(100 * time::MILLISECOND)
    {
        let (_, mutable err_3) = syscall::write(wfd, ([byte]) { 10 })
        if err_3 != nil {
            log::fatalf("failed to write to pipe: %v", err_3)
        }
    }
    done.receive()
    trace::stop()
}
