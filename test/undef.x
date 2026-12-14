// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test line numbers in error messages.
// Does not compile.

// X 0.0.1 — test/undef.x
module main

export struct T {
    y: integer,
}

function foo() -> &T {
    return &T { y: 99 }
}

function bar() -> integer {
    return y
}

export struct T1 {
    y1: integer,
}

function foo1() -> &T1 {
    return &T1 { y1: 99 }
}

let y1 = 2

function bar1() -> integer {
    return y1
}

function f1(val: any) {
    {
        let v = val
        when v is {
            _ => {
                println(v)
            }
        }
    }
}

function f2(val: any) {
    when val is {
        _ => {
            println(v)
        }
    }
}
