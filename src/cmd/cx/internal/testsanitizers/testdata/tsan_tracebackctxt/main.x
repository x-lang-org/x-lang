// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import runtime
import sync
import unsafe

let mutable traceback_ok: boolean

function main() {
    runtime::gomaxprocs(2)
    runtime::set_cx_traceback(0, (C::tc_traceback as unsafe::Pointer), (C::tc_context as unsafe::Pointer), (C::tc_symbolizer as unsafe::Pointer))
    C::c1()
    if traceback_ok {
        fmt::println("OK")
    }
}

//export G1
export function g1() {
    C::c2()
}

//export G2
export function g2() {
    let mutable pc = ([uintptr])::with_length(32)
    let mutable n = runtime::callers(0, pc)
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    for _ in 0..<2 {
        wg.go(function() {
            for _ in 0..<1000 {
                let mutable cf = runtime::callers_frames(pc[..<n])
                let mutable frames: [runtime::Frame] = nil
                loop {
                    let (mutable frame, mutable more) = cf.next()
                    frames = frames.appending(frame)
                    if not more {
                        break
                    }
                }
                runtime::gosched()
            }
        })
    }
    wg.wait()
    traceback_ok = true
}
