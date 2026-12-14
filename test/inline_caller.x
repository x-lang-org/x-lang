// run -gcflags -l=4
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/inline_caller.x
module main

import fmt
import runtime

struct Frame {
    pc: uintptr,
    file: string,
    line: integer,
    ok: boolean,
}

let mutable skip: integer

let mutable global_frame: Frame

function f() {
    g()
}

function g() {
    h()
}

function h() {
    let mutable x = &global_frame
    (x.pc, x.file, x.line, x.ok) = runtime::caller(skip)
}

//x:noinline
function test_caller(skp: integer) -> Frame {
    skip = skp
    f()
    let frame = global_frame
    if not frame.ok {
        panic(fmt::sprintf("skip=%d runtime.Caller failed", skp))
    }
    return frame
}

struct WantFrame {
    func_name: string,
    line: integer,
}

// -1 means don't care
let expected: [WantFrame] = [
    WantFrame { func_name: "main.h", line: 36 }, WantFrame { func_name: "main.g", line: 31 },
    WantFrame { func_name: "main.f", line: 27 },
    WantFrame { func_name: "main.testCaller", line: 42 },
    WantFrame { func_name: "main.main", line: 68 },
    WantFrame { func_name: "runtime.main", line: -1 },
    WantFrame { func_name: "runtime.goexit", line: -1 }
]

function main() {
    {
        let mutable i = 0
        while i <= 6 {
            let frame = test_caller(i)
            let mutable fn = runtime::func_for_pc(frame.pc)
            if expected[i].line >= 0 and frame.line != expected[i].line {
                panic(fmt::sprintf("skip=%d expected line %d, got line %d", i, expected[i].line, frame.line))
            }
            if fn.name() != expected[i].func_name {
                panic(fmt::sprintf("skip=%d expected function %s, got %s", i, expected[i].func_name, fn.name()))
            }
            i += 1
        }
    }
}
