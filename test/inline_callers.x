// run -gcflags=-l=4
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/inline_callers.x
module main

import fmt
import runtime

let mutable skip: integer

let mutable npcs: integer

let pcs = ([uintptr])::with_length(32)

function f() {
    g()
}

function g() {
    h()
}

function h() {
    npcs = runtime::callers(skip, pcs)
}

function test_callers(skp: integer) -> [string] {
    let mutable frames: [string] = nil
    skip = skp
    f()
    {
        let mutable i = 0
        while i < npcs {
            let mutable fn = runtime::func_for_pc(pcs[i] - 1)
            frames = frames.appending(fn.name())
            if fn.name() == "main.main" {
                break
            }
            i += 1
        }
    }
    return frames
}

function test_callers_frames(skp: integer) -> [string] {
    let mutable frames: [string] = nil
    skip = skp
    f()
    let callers = pcs[..<npcs]
    let mutable ci = runtime::callers_frames(callers)
    loop {
        let (frame, more) = ci.next()
        frames = frames.appending(frame.function)
        if not more or frame.function == "main.main" {
            break
        }
    }
    return frames
}

let expected_frames: [[string]] = [
    ["runtime.Callers", "main.h", "main.g", "main.f", "main.testCallers", "main.main"],
    ["main.h", "main.g", "main.f", "main.testCallers", "main.main"],
    ["main.g", "main.f", "main.testCallers", "main.main"],
    ["main.f", "main.testCallers", "main.main"], ["main.testCallers", "main.main"],
    ["main.main"]
]

let all_frames = ["runtime.Callers", "main.h", "main.g", "main.f", "main.testCallersFrames", "main.main"]

function same(xs: [string], ys: [string]) -> boolean {
    if xs.length() != ys.length() {
        return false
    }
    for i in 0..<xs.length() {
        if xs[i] != ys[i] {
            return false
        }
    }
    return true
}

function main() {
    {
        let mutable i = 0
        while i <= 5 {
            let mutable frames = test_callers(i)
            let mutable expected = expected_frames[i]
            if not same(frames, expected) {
                fmt::printf("testCallers(%d):\n got %v\n want %v\n", i, frames, expected)
            }
            frames = test_callers_frames(i)
            expected = all_frames[i..]
            if not same(frames, expected) {
                fmt::printf("testCallersFrames(%d):\n got %v\n want %v\n", i, frames, expected)
            }
            i += 1
        }
    }
}
