// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import log
import net
import os
import runtime
import runtime.trace
import sync
import syscall
import time

function main() {
    {
        let mutable err = trace::start(os::stdout)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(2)
    concurrently { cpu10(&wg) }
    concurrently { cpu20(&wg) }
    wg.wait()
    alloc_hog(25 * time::MILLISECOND)
    let mutable wg2: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < runtime::gomaxprocs(0) {
            wg2.add(1)
            concurrently { function() {
                    defer wg2.done()
                    cpu_hog(50 * time::MILLISECOND)
                }() }
            i += 1
        }
    }
    wg2.wait()
    let mutable done = Channel<Error>::new()
    concurrently { blocking_syscall(50 * time::MILLISECOND, done) }
    {
        let mutable err_1 = done.receive()
        if err_1 != nil {
            log::fatal(err_1)
        }
    }
    let (mutable ln, mutable err_2) = net::listen("tcp", "127.0.0.1:0")
    if err_2 != nil {
        log::fatalf("listen failed: %v", err_2)
    }
    defer ln.close()
    concurrently { function() {
            let (mutable c, mutable err_3) = ln.accept()
            if err_3 != nil {
                return
            }
            time::sleep(time::MILLISECOND)
            let mutable buf: [byte; 1] = ([byte; 1])::zero()
            c.write(buf[..])
            c.close()
        }() }
    let (mutable c_1, _tmp) = net::dial("tcp", ln.addr().string())
    err_2 = _tmp
    if err_2 != nil {
        log::fatalf("dial failed: %v", err_2)
    }
    let mutable tmp: [byte; 1] = ([byte; 1])::zero()
    c_1.read(tmp[..])
    c_1.close()
    trace::stop()
}

// blockingSyscall blocks the current goroutine for duration d in a syscall and
// sends a message to done when it is done or if the syscall failed.
function blocking_syscall(mutable d: time::Duration, mutable done: Channel<Error>) {
    let (mutable r, mutable w, mutable err) = os::pipe()
    if err != nil {
        done.send(err)
        return
    }
    let mutable start = time::now()
    let mutable msg = ("hello" as [byte])
    time::after_func(d, function() {
        w.write(msg)
    })
    (_, err) = syscall::read((r.fd() as integer), ([byte])::with_length(msg.length()))
    if (err == nil) and (time::since(start) < d) {
        err = fmt::errorf("syscall returned too early: want=%s got=%s", d, time::since(start))
    }
    done.send(err)
}

function cpu10(mutable wg: &sync::WaitGroup) {
    defer wg.done()
    cpu_hog(10 * time::MILLISECOND)
}

function cpu20(mutable wg: &sync::WaitGroup) {
    defer wg.done()
    cpu_hog(20 * time::MILLISECOND)
}

function cpu_hog(mutable dt: time::Duration) {
    let mutable start = time::now()
    {
        let mutable i = 0
        loop {
            if ((i % 1000) == 0) and (time::since(start) > dt) {
                return
            }
            i += 1
        }
    }
}

function alloc_hog(mutable dt: time::Duration) {
    let mutable start = time::now()
    let mutable s: [[byte]] = nil
    {
        let mutable i = 0
        loop {
            if (i % 1000) == 0 {
                if time::since(start) > dt {
                    return
                }
                time::sleep(50 * time::MICROSECOND)
            }
            s = s.appending(([byte])::with_length(1024))
            i += 1
        }
    }
}
