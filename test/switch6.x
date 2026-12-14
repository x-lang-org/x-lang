// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check the compiler's switch handling that happens
// at typechecking time.
// This must be separate from other checks,
// because errors during typechecking
// prevent other errors from being discovered.

// X 0.0.1 — test/switch6.x
module main

// Verify that type switch statements with impossible cases are detected by the compiler.
function f0(e: Error) {
    when e is {
        integer => {
        }
    }
}

// Verify that the compiler rejects multiple default cases.
function f1(e: any) {
    when e is {
        _ => {
        }
    }
    when e is {
        _ => {
        }
        _ => {
        }
    }
}

export interface I {
    function foo()
}

export type X = integer

export function (&X).foo() {
}

function f2() {
    let i: I = nil
    when i is {
        X => {
        }
    }
}
