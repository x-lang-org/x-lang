// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests to make sure the runtime doesn't generate futile wakeups. For example,
// it makes sure that a block on a channel send that unblocks briefly only to
// immediately go back to sleep (in such a way that doesn't reveal any useful
// information, and is purely an artifact of the runtime implementation) doesn't
// make it into the trace.

//x:build ignore

module main

import context
import log
import os
import runtime
import runtime.trace
import sync

function main() {
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(8))
    let mutable c0 = Channel<integer>::new(1)
    let mutable c1 = Channel<integer>::new(1)
    let mutable c2 = Channel<integer>::new(1)
    const PROCS = 2
    let mutable done: sync::WaitGroup = sync::WaitGroup {}
    done.add(4 * PROCS)
    {
        let mutable p = 0
        while p < PROCS {
            const ITERS = 1e3
            concurrently { function() {
                    trace::with_region(context::background(), "special", function() {
                        {
                            let mutable i = 0
                            while i < ITERS {
                                runtime::gosched()
                                c0.send(0)
                                i += 1
                            }
                        }
                        done.done()
                    })
                }() }
            concurrently { function() {
                    trace::with_region(context::background(), "special", function() {
                        {
                            let mutable i_1 = 0
                            while i_1 < ITERS {
                                runtime::gosched()
                                c0.receive()
                                i_1 += 1
                            }
                        }
                        done.done()
                    })
                }() }
            concurrently { function() {
                    trace::with_region(context::background(), "special", function() {
                        {
                            let mutable i_2 = 0
                            while i_2 < ITERS {
                                runtime::gosched()
                                wait race {
                                    c1.send(0) => {
                                    }
                                    c2.send(0) => {
                                    }
                                }
                                i_2 += 1
                            }
                        }
                        done.done()
                    })
                }() }
            concurrently { function() {
                    trace::with_region(context::background(), "special", function() {
                        {
                            let mutable i_3 = 0
                            while i_3 < ITERS {
                                runtime::gosched()
                                wait race {
                                    c1.receive() => {
                                    }
                                    c2.receive() => {
                                    }
                                }
                                i_3 += 1
                            }
                        }
                        done.done()
                    })
                }() }
            p += 1
        }
    }
    done.wait()
    trace::stop()
}
