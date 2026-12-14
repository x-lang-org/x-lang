// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test recovering from runtime errors.

// X 0.0.1 — test/recover3.x
module main

import runtime
import strings

let mutable didbug: boolean

function bug() {
    if didbug {
        return
    }
    println("BUG")
    didbug = true
}

function check(name: string, f: () -> unit, err: string) {
    defer function() {
        let v = recover()
        if v == nil {
            bug()
            println(name, "did not panic")
            return
        }
        let (runt, ok) = try_as<runtime::ErrorValue>(v)
        if not ok {
            bug()
            println(name, "panicked but not with runtime.Error")
            return
        }
        let s = runt.error()
        if strings::index(s, err) < 0 {
            bug()
            println(name, "panicked with", s, "not", err)
            return
        }
    }()
    f()
}

function main() {
    let x: integer = 0
    let x64: int64 = 0
    let p: &[integer; 10] = nil
    let q: &[integer; 10000] = nil
    let mutable i: integer = 0
    check("int-div-zero", function() {
        println(1 / x)
    }, "integer divide by zero")
    check("int64-div-zero", function() {
        println(1 / x64)
    }, "integer divide by zero")
    check("nil-deref", function() {
        println(p[0])
    }, "nil pointer dereference")
    check("nil-deref-1", function() {
        println(p[1])
    }, "nil pointer dereference")
    check("nil-deref-big", function() {
        println(q[5000])
    }, "nil pointer dereference")
    i = 99999
    let sl: [integer] = nil
    let p1 = &([integer; 10])::zero()
    check("array-bounds", function() {
        println(p1[i])
    }, "index out of range")
    check("slice-bounds", function() {
        println(sl[i])
    }, "index out of range")
    let mutable inter: any = nil
    inter = 1
    check("type-concrete", function() {
        println(assert_as<string>(inter))
    }, "int, not string")
    check("type-interface", function() {
        println(assert_as<M>(inter))
    }, "missing method m")
    if didbug {
        panic("recover3")
    }
}

interface M {
    private function m()
}
