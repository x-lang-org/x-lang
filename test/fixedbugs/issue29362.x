// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we don't consider a Go'd function's
// arguments as pointers when they aren't.

// X 0.0.1 — test/fixedbugs/issue29362.x
module main

import unsafe

let mutable bad_ptr: uintptr

let mutable sink: [byte]

function init() {
    let mutable b = ([byte])::with_length((1 << 16) - 1)
    sink = b
    bad_ptr = ((&b[b.length() - 1]) as unsafe::Pointer as uintptr) + 1
}

let throttle = Channel<struct {}>::new(10)

function no_pointer_args(a: uintptr, b: uintptr, c: uintptr, d: uintptr) {
    sink = ([byte])::with_length(4096)
    throttle.receive()
}

function main() {
    const N = 1000
    {
        let mutable i = 0
        while i < N {
            throttle.send(struct {})
            concurrently { no_pointer_args(bad_ptr, bad_ptr, bad_ptr, bad_ptr) }
            sink = ([byte])::with_length(4096)
            i += 1
        }
    }
}
