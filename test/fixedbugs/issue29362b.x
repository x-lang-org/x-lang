// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we don't consider a Go'd function's
// arguments as pointers when they aren't.

// X 0.0.1 — test/fixedbugs/issue29362b.x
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

// There are 2 arg bitmaps for this function, each with 2 bits.
// In the first, p and q are both live, so that bitmap is 11.
// In the second, only p is live, so that bitmap is 10.
// Bitmaps are byte aligned, so if the first bitmap is interpreted as
// extending across the entire argument area, we incorrectly concatenate
// the bitmaps and end up using 110000001. That bad bitmap causes a6
// to be considered a pointer.
function no_pointer_args(p: &byte, q: &byte, a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) {
    sink = ([byte])::with_length(4096)
    sinkptr = q
    throttle.receive()
    sinkptr = p
}

let mutable sinkptr: &byte

function main() {
    const N = 1000
    {
        let mutable i = 0
        while i < N {
            throttle.send(struct {})
            concurrently { no_pointer_args(nil, nil, bad_ptr, bad_ptr, bad_ptr, bad_ptr, bad_ptr, bad_ptr, bad_ptr) }
            sink = ([byte])::with_length(4096)
            i += 1
        }
    }
}
