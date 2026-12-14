// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/chanbarrier_test.go
module runtime_test

import runtime
import sync
import testing
import unsafe as _

struct Response {}

struct MyError {}

export function (MyError).error() -> string {
    return ""
}

//go:linkname do_request runtime.doRequest
function do_request(use_select: boolean) -> (&Response, Error) {
    struct Async {
        resp: &Response,
        err: Error,
    }
    let ch = Channel<&Async>::new(0)
    let done = Channel<struct {}>::new(0)
    if use_select {
        concurrently { function() {
            wait race {
                ch.send(&Async { resp: nil, err: MyError {} }) => {
                }
                done.receive() => {
                }
            }
        }() }
    } else {
        concurrently { function() {
            ch.send(&Async { resp: nil, err: MyError {} })
        }() }
    }
    let r = ch.receive()
    runtime::gosched()
    return (r.resp, r.err)
}

//go:linkname test_chan_send_select_barrier runtime.TestChanSendSelectBarrier
export function test_chan_send_select_barrier(mutable t: &testing::T) {
    t.parallel()
    test_chan_send_barrier_inner(true)
}

//go:linkname test_chan_send_barrier runtime.TestChanSendBarrier
export function test_chan_send_barrier(mutable t: &testing::T) {
    t.parallel()
    test_chan_send_barrier_inner(false)
}

//go:linkname test_chan_send_barrier_inner runtime.testChanSendBarrier
function test_chan_send_barrier_inner(use_select: boolean) {
    let mutable wg = sync::WaitGroup {}
    let mutable outer = 100
    let mutable inner = 100000
    if testing::short() or runtime::GOARCH == "wasm" {
        outer = 10
        inner = 1000
    }
    {
        let mutable i = 0
        while i < outer {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let mutable garbage: [byte] = nil
                {
                    let mutable j = 0
                    while j < inner {
                        let (_, err) = do_request(use_select)
                        let (_, ok) = try_as<MyError>(err)
                        if not ok {
                            panic(1)
                        }
                        garbage = make_byte()
                        j += 1
                    }
                }
                _ = garbage
            }() }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname make_byte runtime.makeByte
//go:noinline
function make_byte() -> [byte] {
    return ([byte])::with_length(1 << 10)
}
