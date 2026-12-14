// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue28926.x
module main

export interface Stringer {
    function string() -> string
}

function main() {
    let e: any = nil
    when e is {
        G as e => {
            e.m()
        }
        E as e => {
            e.d()
        }
        Stringer as e => {
            _ = assert_as<T>(e)
        }
    }
}
