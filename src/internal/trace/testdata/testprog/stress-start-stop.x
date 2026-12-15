// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests a many interesting cases (network, syscalls, a little GC, busy goroutines,
// blocked goroutines, LockOSThread, pipes, and GOMAXPROCS).

//x:build ignore

module main

import bytes
import io
import log
import net
import os
import runtime
import runtime.trace
import sync
import time

function main() {
    defer runtime::gomaxprocs(runtime::gomaxprocs(8))
    let mutable outer_done = Channel<boolean>::new()
    concurrently { function() {
            defer function() {
                outer_done.send(true)
            }()
            let mutable wg: sync::WaitGroup = sync::WaitGroup {}
            let mutable done = Channel<boolean>::new()
            wg.add(1)
            concurrently { function() {
                    done.receive()
                    wg.done()
                }() }
            let (mutable rp, mutable wp, mutable err) = os::pipe()
            if err != nil {
                log::fatalf("failed to create pipe: %v", err)
                return
            }
            defer function() {
                rp.close()
                wp.close()
            }()
            wg.add(1)
            concurrently { function() {
                    let mutable tmp: [byte; 1] = ([byte; 1])::zero()
                    rp.read(tmp[..])
                    done.receive()
                    wg.done()
                }() }
            time::sleep(time::MILLISECOND)
            concurrently { function() {
                    runtime::lock_os_thread()
                    loop {
                        wait race {
                            done.receive() => {
                                return
                            }
                            _ => {
                                runtime::gosched()
                            }
                        }
                    }
                }() }
            runtime::gc()
            let mutable n = 512
            {
                let mutable i = 0
                while i < n {
                    _ = ([byte])::with_length(1 << 20)
                    i += 1
                }
            }
            {
                let mutable p = 0
                while p < 10 {
                    wg.add(1)
                    concurrently { function() {
                            let mutable tmp_1 = ([byte])::with_length(1 << 16)
                            for i_1 in 0..<tmp_1.length() {
                                tmp_1[i_1] += 1
                            }
                            _ = tmp_1
                            done.receive()
                            wg.done()
                        }() }
                    p += 1
                }
            }
            wg.add(1)
            concurrently { function() {
                    let mutable tmp_2: [byte; 1] = ([byte; 1])::zero()
                    rp.read(tmp_2[..])
                    done.receive()
                    wg.done()
                }() }
            runtime::gomaxprocs(runtime::gomaxprocs(1))
            let mutable timer_done = Channel<boolean>::new()
            concurrently { function() {
                    time::sleep(time::MILLISECOND)
                    timer_done.send(true)
                }() }
            timer_done.receive()
            let (mutable ln, _tmp) = net::listen("tcp", "127.0.0.1:0")
            err = _tmp
            if err != nil {
                log::fatalf("listen failed: %v", err)
                return
            }
            defer ln.close()
            concurrently { function() {
                    let (mutable c, mutable err_1) = ln.accept()
                    if err_1 != nil {
                        return
                    }
                    time::sleep(time::MILLISECOND)
                    let mutable buf: [byte; 1] = ([byte; 1])::zero()
                    c.write(buf[..])
                    c.close()
                }() }
            let (mutable c_1, _tmp_1) = net::dial("tcp", ln.addr().string())
            err = _tmp_1
            if err != nil {
                log::fatalf("dial failed: %v", err)
                return
            }
            let mutable tmp_3: [byte; 1] = ([byte; 1])::zero()
            c_1.read(tmp_3[..])
            c_1.close()
            concurrently { function() {
                    runtime::gosched()
                    wait race {
                    }
                }() }
            wp.write(tmp_3[..])
            wp.write(tmp_3[..])
            close(done)
            wg.wait()
        }() }
    const ITERS = 5
    {
        let mutable i_2 = 0
        while i_2 < ITERS {
            let mutable w: io::Writer = nil
            if i_2 == (ITERS - 1) {
                w = os::stdout
            } else {
                w = &bytes::Buffer {}
            }
            {
                let mutable err_2 = trace::start(w)
                if err_2 != nil {
                    log::fatalf("failed to start tracing: %v", err_2)
                }
            }
            time::sleep(time::MILLISECOND)
            trace::stop()
            i_2 += 1
        }
    }
    outer_done.receive()
}
