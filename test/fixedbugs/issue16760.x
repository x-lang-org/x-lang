// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we don't start marshaling (writing to the stack)
// arguments until those arguments are evaluated and known
// not to unconditionally panic. If they unconditionally panic,
// we write some args but never do the call. That messes up
// the logic which decides how big the argout section needs to be.

// X 0.0.1 — test/fixedbugs/issue16760.x
module main

export interface W {
    function write(_: [byte])
}

export type F = (W) -> unit

function foo(f: F) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                usestack(1000)
            }
        }
    }()
    f(nil)
}

function main() {
    foo(function(w: W) {
        let x: [string] = nil
        w.write(x[5] as [byte])
    })
}

function usestack(n: integer) {
    if n == 0 {
        return
    }
    usestack(n - 1)
}
