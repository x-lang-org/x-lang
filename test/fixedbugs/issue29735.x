// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure FuncForPC won't panic when given a pc which
// lies between two functions.

// X 0.0.1 — test/fixedbugs/issue29735.x
module main

import runtime

function main() {
    let stack: [uintptr; 1] = ([uintptr; 1])::zero()
    runtime::callers(1, stack[..])
    f()
    {
        let mutable i = 0 as uintptr
        loop {
            let mutable f_1 = runtime::func_for_pc(stack[0] + i)
            if f_1.name() != "main.main" and f_1.name() != "main.f" {
                break
            }
            i += 1
        }
    }
}

function f() {
    sink = 0
}

let mutable sink: integer
