// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 16985: intrinsified AMD64 atomic ops should clobber flags

// X 0.0.1 — test/fixedbugs/issue16985.x
module main

import sync.atomic

let mutable count: uint32

function main() {
    let buffer = "T" as [byte]
    {
        let mutable i = 0
        while i < buffer.length() {
            atomic::add_uint32(&count, 1)
            _ = buffer[i]
            i += 1
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < buffer.length() {
            atomic::compare_and_swap_uint32(&count, 0, 1)
            _ = buffer[i]
            i += 1
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < buffer.length() {
            atomic::swap_uint32(&count, 1)
            _ = buffer[i]
            i += 1
            i += 1
        }
    }
}
