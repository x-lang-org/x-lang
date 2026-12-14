// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/devirtualization_nil_panics.x
module main

import fmt
import runtime
import strings

export interface A {
    function a()
}

export struct Impl {}

export function (&Impl).a() {
}

export struct Impl2 {}

export function (&Impl2).a() {
}

function main() {
    should_nil_panic(28, function() {
        let mutable v: A = nil
        v.a()
        v = &Impl {}
    })
    should_nil_panic(36, function() {
        let mutable v: A = nil
        defer function() {
            v = &Impl {}
        }()
        v.a()
    })
    should_nil_panic(43, function() {
        let mutable v: A = nil
        let f = function() {
            v = &Impl {}
        }
        v.a()
        f()
    })
    should_nil_panic(55, function() {
        let mutable v: A = nil
        defer function() {
            v = &Impl {}
        }()
        v.a()
    })
    should_nil_panic(64, function() {
        let mutable v: A = nil
        defer function() {
            v = &Impl {}
            v = &Impl2 {}
        }()
        v.a()
    })
}

let cnt = 0

function should_nil_panic(want_line: integer, f: () -> unit) {
    cnt += 1
    defer function() {
        let p = recover()
        if p == nil {
            panic("no nil deref panic")
        }
        if strings::contains(fmt::sprintf("%s", p), "invalid memory address or nil pointer dereference") {
            let mutable callers = ([uintptr])::with_length(128)
            let n = runtime::callers(0, callers)
            callers = callers[..<n]
            let mutable frames = runtime::callers_frames(callers)
            let mutable line = -1
            {
                let (mutable f, mutable next) = frames.next()
                while next {
                    if f.func.name() == fmt::sprintf("main.main.func%v", cnt) {
                        line = f.line
                        break
                    }
                    (f, next) = frames.next()
                }
            }
            if line != want_line {
                panic(fmt::sprintf("invalid line number in panic = %v; want = %v", line, want_line))
            }
            return
        }
        panic(p)
    }()
    f()
}
