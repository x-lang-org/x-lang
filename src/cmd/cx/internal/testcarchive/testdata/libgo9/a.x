// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import runtime
import "C" as c

function main() {
}

//export GoF
export function gof(mutable p: int32) {
    runtime::gc()
    if p != 0 {
        panic("panic")
    }
}

//export callGoWithVariousStackAndGoFrame
function call_go_with_various_stack_and_go_frame(mutable p: int32) {
    if p != 0 {
        defer function() {
            let mutable e = recover()
            if e == nil {
                panic("did not panic")
            }
            runtime::gc()
        }()
    }
    C::call_go_with_various_stack(C::int(p))
}
