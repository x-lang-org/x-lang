// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6055.x
module main

import runtime

export interface Closer {
    function close()
}

function nil_interface_defer_call() {
    defer function() {
        runtime::gc()
    }()
    let x: Closer = nil
    defer x.close()
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
    }()
    f()
}

function main() {
    should_panic(nil_interface_defer_call)
}
