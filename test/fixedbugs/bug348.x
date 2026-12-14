// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug348.x
module main

import runtime
import strings

function f() {
    let x: &string = nil
    for i in *x {
        println(i)
    }
}

function g() {
}

function main() {
    defer function() {
        {
            let mutable i = 0
            loop {
                let (pc, file, line, ok) = runtime::caller(i)
                if not ok {
                    print("BUG: bug348: cannot find caller\n")
                    return
                }
                if not strings::contains(file, "bug348.go") or runtime::func_for_pc(pc).name() != "main.f" {
                    i += 1
                    continue
                }
                if line != 17 {
                    print("BUG: bug348: panic at ", file, ":", line, " in ", runtime::func_for_pc(pc).name(), "\n")
                    return
                }
                recover()
                return
                i += 1
            }
        }
    }()
    f()
}
