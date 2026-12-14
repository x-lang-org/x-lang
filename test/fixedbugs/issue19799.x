// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19799.x
module main

import os
import runtime

function foo(x: integer) -> integer {
    return x + 1
}

function test() {
    defer function() {
        {
            let r = recover()
            if r != nil {
                let mutable pcs = ([uintptr])::with_length(10)
                let n = runtime::callers(0, pcs)
                pcs = pcs[..<n]
                let mutable frames = runtime::callers_frames(pcs)
                loop {
                    let (f, more) = frames.next()
                    if f.function == "main.foo" {
                        println("did not expect to see call to foo in stack trace")
                        os::exit(1)
                    }
                    if not more {
                        break
                    }
                }
            }
        }
    }()
    let v: [integer] = nil
    foo(v[0])
}

function bar(x: [integer]...) -> integer {
    return x[0] + 1
}

function test_variadic() {
    defer function() {
        {
            let r = recover()
            if r != nil {
                let mutable pcs = ([uintptr])::with_length(10)
                let n = runtime::callers(0, pcs)
                pcs = pcs[..<n]
                let mutable frames = runtime::callers_frames(pcs)
                loop {
                    let (f, more) = frames.next()
                    if f.function == "main.bar" {
                        println("did not expect to see call to bar in stack trace")
                        os::exit(1)
                    }
                    if not more {
                        break
                    }
                }
            }
        }
    }()
    let v: [integer] = nil
    bar(v[0])
}

function main() {
    test()
    test_variadic()
}
