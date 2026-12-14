// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66261.x
module main

function main() {
    let env = function() -> (&boolean) -> () -> integer {
        return function() -> (&boolean) -> () -> integer {
            return function(mutable ptr: &boolean) -> () -> integer {
                return function() -> integer {
                    *ptr = true
                    return 0
                }
            }
        }()
    }()
    let mutable ok: boolean = false
    function(_: integer) {
    }(env(&ok)())
    if not ok {
        panic("FAIL")
    }
}
