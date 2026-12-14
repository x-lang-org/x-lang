// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure unsafe-uintptr arguments are handled correctly.

// X 0.0.1 — test/fixedbugs/issue24491a.x
module main

import runtime
import unsafe

let done = Channel<boolean>::new(1)

function setup() -> unsafe::Pointer {
    let mutable s = "ok"
    runtime::set_finalizer(&s, function(mutable p: &string) {
        *p = "FAIL"
    })
    return (&s) as unsafe::Pointer
}

//x:noinline
//x:uintptrescapes
function test(s: string, p: uintptr, q: uintptr, rest: [uintptr]...) -> integer {
    runtime::gc()
    runtime::gc()
    if *(p as unsafe::Pointer as &string) != "ok" {
        panic(s + ": p failed")
    }
    if *(q as unsafe::Pointer as &string) != "ok" {
        panic(s + ": q failed")
    }
    for r in rest {
        if *(r as unsafe::Pointer as &string) != "ok" {
            panic(s + ": r[i] failed")
        }
    }
    done.send(true)
    return 0
}

//x:noinline
function f() -> integer {
    return test("return", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr)
}

export struct S {}

//x:noinline
//x:uintptrescapes
function (S).test(s: string, p: uintptr, q: uintptr, rest: [uintptr]...) -> integer {
    return test(s, p, q, rest...)
}

function main() {
    test("normal", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr)
    done.receive()
    concurrently { test("go", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr) }
    done.receive()
    function() {
        defer test("defer", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr)
    }()
    done.receive()
    function() {
        loop {
            defer test("defer in for loop", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr)
            break
        }
    }()
    done.receive()
    function() {
        let s = &S {}
        defer s.test("method call", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr)
    }()
    done.receive()
    function() {
        let s = &S {}
        loop {
            defer s.test("defer method loop", setup() as uintptr, setup() as uintptr, setup() as uintptr, setup() as uintptr)
            break
        }
    }()
    done.receive()
    f()
    done.receive()
}
