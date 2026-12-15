// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests stack symbolization.

//x:build ignore

module main

import log
import net
import os
import runtime
import runtime.trace
import sync
import time

function main() {
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatalf("failed to start tracing: %v", err)
        }
    }
    defer trace::stop()
    concurrently { function() {
            wait race {
            }
        }() }
    concurrently { function() {
            let mutable c: Channel<integer> = nil
            c.send(0)
        }() }
    concurrently { function() {
            let mutable c_1: Channel<integer> = nil
            c_1.receive()
        }() }
    let mutable done1 = Channel<boolean>::new()
    concurrently { function() {
            done1.receive()
        }() }
    let mutable done2 = Channel<boolean>::new()
    concurrently { function() {
            done2.send(true)
        }() }
    let mutable c1 = Channel<integer>::new()
    let mutable c2 = Channel<integer>::new()
    concurrently { function() {
            wait race {
                c1.receive() => {
                }
                c2.receive() => {
                }
            }
        }() }
    let mutable mu: sync::Mutex = sync::Mutex {}
    mu.lock()
    concurrently { function() {
            mu.lock()
            mu.unlock()
        }() }
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
            wg.wait()
        }() }
    let mutable cv = sync::new_cond(&sync::Mutex {})
    concurrently { function() {
            cv.l.lock()
            cv.wait()
            cv.l.unlock()
        }() }
    let (mutable ln, mutable err_1) = net::listen("tcp", "127.0.0.1:0")
    if err_1 != nil {
        log::fatalf("failed to listen: %v", err_1)
    }
    concurrently { function() {
            let (mutable c_2, mutable err_2) = ln.accept()
            if err_2 != nil {
                log::printf("failed to accept: %v", err_2)
                return
            }
            c_2.close()
        }() }
    let (mutable rp, mutable wp, _tmp) = os::pipe()
    err_1 = _tmp
    if err_1 != nil {
        log::fatalf("failed to create a pipe: %v", err_1)
    }
    defer rp.close()
    defer wp.close()
    let mutable pipe_read_done = Channel<boolean>::new()
    concurrently { function() {
            let mutable data: [byte; 1] = ([byte; 1])::zero()
            rp.read(data[..])
            pipe_read_done.send(true)
        }() }
    concurrently { function() {
            loop {
                sync_preempt_point()
            }
        }() }
    time::sleep(100 * time::MILLISECOND)
    runtime::gc()
    runtime::gosched()
    time::sleep(100 * time::MILLISECOND)
    done1.send(true)
    done2.receive()
    wait race {
        c1.send(0) => {
        }
        c2.send(0) => {
        }
    }
    mu.unlock()
    wg.done()
    cv.signal()
    let (mutable c_3, _tmp_1) = net::dial("tcp", ln.addr().string())
    err_1 = _tmp_1
    if err_1 != nil {
        log::fatalf("failed to dial: %v", err_1)
    }
    c_3.close()
    let mutable data_1: [byte; 1] = ([byte; 1])::zero()
    wp.write(data_1[..])
    pipe_read_done.receive()
    let mutable old_go_max_procs = runtime::gomaxprocs(0)
    runtime::gomaxprocs(old_go_max_procs + 1)
    trace::stop()
    runtime::gomaxprocs(old_go_max_procs)
}

//x:noinline
function sync_preempt_point() {
    if never {
        sync_preempt_point()
    }
}

let mutable never: boolean
