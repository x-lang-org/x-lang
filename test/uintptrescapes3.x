// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that //go:uintptrescapes works for methods.

// X 0.0.1 — test/uintptrescapes3.x
module main

import fmt
import runtime
import unsafe

let mutable callback: () -> unit

//x:noinline
//x:uintptrescapes
export function f(ptr: uintptr) {
    callback()
}

//x:noinline
//x:uintptrescapes
export function fv(ptrs: [uintptr]...) {
    callback()
}

export struct T {}

//x:noinline
//x:uintptrescapes
export function (T).m(ptr: uintptr) {
    callback()
}

//x:noinline
//x:uintptrescapes
export function (T).mv(ptrs: [uintptr]...) {
    callback()
}

// Each test should pass uintptr(ptr) as an argument to a function call,
// which in turn should call callback. The callback checks that ptr is kept alive.
let tests: [(unsafe::Pointer) -> unit] = [function(ptr: unsafe::Pointer) {
    f(ptr as uintptr)
}, function(ptr: unsafe::Pointer) {
    fv(ptr as uintptr)
}, function(ptr: unsafe::Pointer) {
    T {}.m(ptr as uintptr)
}, function(ptr: unsafe::Pointer) {
    T {}.mv(ptr as uintptr)
}]

function main() {
    for (i, test) in tests {
        let mutable finalized = false
        let ptr = &([byte; 64])::zero()
        runtime::set_finalizer(ptr, function(_: &[byte; 64]) {
            finalized = true
        })
        callback = function() {
            runtime::gc()
            if finalized {
                fmt::printf("test #%d failed\n", i)
            }
        }
        test(ptr as unsafe::Pointer)
    }
}
