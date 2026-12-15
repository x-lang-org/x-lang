// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import bytes
import fmt
import os
import runtime
import runtime.debug
import runtime.secret
import sync
import syscall
import time
import unsafe as _
import weak

// Same secret as in ../../crash_test.go
let secret_store = ([byte; 8]) { 0x00, 0x81, 0xa0, 0xc6, 0xb3, 0x01, 0x66, 0x53 }

function main() {
    enable_core()
    use_secret_proc()
    clear(secret_store[..])
    panic("terminate")
}

// Copied from runtime/runtime-gdb_unix_test.go
function enable_core() {
    debug::set_traceback("crash")
    let mutable lim: syscall::Rlimit = syscall::Rlimit {}
    let mutable err = syscall::getrlimit(syscall::RLIMIT_CORE, &lim)
    if err != nil {
        panic(fmt::sprintf("error getting rlimit: %v", err))
    }
    lim.cur = lim.max
    fmt::fprintf(os::stderr, "Setting RLIMIT_CORE = %+#v\n", lim)
    err = syscall::setrlimit(syscall::RLIMIT_CORE, &lim)
    if err != nil {
        panic(fmt::sprintf("error setting rlimit: %v", err))
    }
}

// useSecretProc does 5 seconds of work, using the secret value
// inside secret.Do in a bunch of ways.
function use_secret_proc() {
    let mutable stop = Channel<boolean>::new()
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 4 {
            wg.add(1)
            concurrently { function() {
                    time::sleep(1 * time::SECOND)
                    loop {
                        wait race {
                            stop.receive() => {
                                wg.done()
                                return
                            }
                            _ => {
                                secret::do(function() {
                                    let mutable s = bytes::repeat(secret_store[..], 1 + (i * 2))
                                    use_secret(s)
                                })
                            }
                        }
                    }
                }() }
            i += 1
        }
    }
    let mutable c = Channel<[byte]>::new()
    wg.add(2)
    concurrently { function() {
            loop {
                wait race {
                    stop.receive() => {
                        wg.done()
                        return
                    }
                    c.send(([byte])::with_length(256)) => {
                    }
                }
            }
        }() }
    concurrently { function() {
            loop {
                wait race {
                    stop.receive() => {
                        wg.done()
                        return
                    }
                    c.receive() => {
                    }
                }
            }
        }() }
    time::sleep(5 * time::SECOND)
    close(stop)
    wg.wait()
    let mutable w = weak::make(new([byte; 2048]))
    {
        let mutable i_1 = 0
        while i_1 < 20 {
            runtime::gc()
            if w.value() == nil {
                fmt::fprintf(os::stderr, "number of GCs %v\n", i_1 + 1)
                return
            }
            i_1 += 1
        }
    }
    fmt::fprintf(os::stderr, "GC didn't clear out in time\n")
    panic("fault")
}
