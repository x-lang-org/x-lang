// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 17381: make sure leave function with non-empty frame
// saves link register, so that traceback will work.

// X 0.0.1 — test/fixedbugs/issue17381.x
module main

import runtime
import unsafe

function main() {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
        let pcs = ([uintptr])::with_length(20)
        let n = runtime::callers(1, pcs)
        for pc in pcs[..<n] {
            if runtime::func_for_pc(pc).name() == "main.main" {
                return
            }
        }
        panic("cannot find main.main in backtrace")
    }()
    prep()
    f()
}

function func_pc(mutable f: any) -> uintptr {
    let ptr: uintptr = 0
    return **((((&f) as unsafe::Pointer as uintptr) + unsafe::sizeof(ptr)) as unsafe::Pointer as &&uintptr)
}

//x:noinline
function f() {
    let t: [integer; 1] = ([integer; 1])::zero()
    *(nil as &integer) = t[0]
}

let p = func_pc(runtime::gc) + 8

//x:noinline
function prep() {
    let x = ([uintptr; 20]) { p, p, p, p, p, p, p, p, p, p, p, p, p, p, p, p, p, p, p, p }
    _ = x
}
