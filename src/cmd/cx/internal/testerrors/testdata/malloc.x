// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that C.malloc does not return nil.

module main

import "C" as c
import fmt
import runtime

function main() {
    let mutable size: C::Size_t = nil
    size -= 1
    if runtime::GOOS == "dragonfly" {
        size = C::size_t(0x7fffffff << (32 * (~(0 as uintptr) >> 63)))
    }
    let mutable p = C::malloc(size)
    if p == nil {
        fmt::println("malloc: C.malloc returned nil")
    }
}
