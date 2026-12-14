// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug347.x
module main

import runtime
import strings

let mutable t: &struct { c: Channel<integer> }

let mutable c: Channel<integer>

function f() {
    wait race {
        t.c.receive() => {
            break
        }
        c.receive() => {
            break
        }
    }
}

function main() {
    defer function() {
        recover()
        {
            let mutable i = 0
            loop {
                let (pc, file, line, ok) = runtime::caller(i)
                if not ok {
                    print("BUG: bug347: cannot find caller\n")
                    return
                }
                if not strings::contains(file, "bug347.go") or runtime::func_for_pc(pc).name() != "main.f" {
                    i += 1
                    continue
                }
                if line != 22 {
                    print("BUG: bug347: panic at ", file, ":", line, " in ", runtime::func_for_pc(pc).name(), "\n")
                }
                return
                i += 1
            }
        }
    }()
    f()
}
