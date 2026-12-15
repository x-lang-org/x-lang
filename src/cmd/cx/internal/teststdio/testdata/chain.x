// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build test_run

// Pass numbers along a chain of threads.

module main

import runtime
import strconv
import cxstdio.stdio

export const N = 10

export const R = 5

function link(mutable left: Channel<integer>, mutable right: Channel<integer>) {
    runtime::lock_os_thread()
    loop {
        let mutable v = right.receive()
        stdio::stdout.write_string(strconv::itoa(v) + "\n")
        left.send(1 + v)
    }
}

function main() {
    let mutable leftmost = Channel<integer>::new()
    let mutable left: Channel<integer> = nil
    let mutable right = leftmost
    {
        let mutable i = 0
        while i < N {
            (left, right) = (right, Channel<integer>::new())
            concurrently { link(left, right) }
            i += 1
        }
    }
    {
        let mutable i_1 = 0
        while i_1 < R {
            right.send(0)
            let mutable x = leftmost.receive()
            stdio::stdout.write_string(strconv::itoa(x) + "\n")
            i_1 += 1
        }
    }
}
