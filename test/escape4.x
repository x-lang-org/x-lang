// errorcheck -0 -m
//x:build !goexperiment.newinliner
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that the escape analysis is working.
// Compiles but does not run.  Inlining is enabled.

// X 0.0.1 — test/escape4.x
module foo

let mutable p: &integer

function alloc(mutable x: integer) -> &integer {
    return &x
}

let mutable f: () -> unit

function f1() {
    p = alloc(2)
    function() {
        p = alloc(3)
    }()
    f = function() {
        p = alloc(3)
    }
    f()
}

function f2() {
}

// No inline for recover; panic now allowed to inline.
function f3() {
    panic(1)
}

function f4() {
    recover()
}

function f5() -> &byte {
    struct T {
        x: [byte; 1],
    }
    let mutable t = &T {}
    return &t.x[0]
}

function f6() -> &byte {
    struct T {
        x: struct { y: byte },
    }
    let mutable t = &T {}
    return &t.x.y
}
