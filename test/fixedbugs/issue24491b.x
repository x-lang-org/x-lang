// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure unsafe-uintptr arguments are not
// kept alive longer than expected.

// X 0.0.1 — test/fixedbugs/issue24491b.x
module main

import runtime
import unsafe

let done = Channel<boolean>::new()

function setup() -> unsafe::Pointer {
    let mutable s = "ok"
    runtime::set_finalizer(&s, function(p: &string) {
        done.close()
    })
    return (&s) as unsafe::Pointer
}

//x:noinline
//x:uintptrescapes
function before(p: uintptr) -> integer {
    runtime::gc()
    wait race {
        done.receive() => {
            panic("GC early")
        }
        _ => {
        }
    }
    return 0
}

function after() -> integer {
    runtime::gc()
    runtime::gc()
    done.receive()
    return 0
}

function main() {
    _ = before(setup() as uintptr) + after()
}
