// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/pkgbits/support.go
module pkgbits

import fmt

function assert(b: boolean) {
    if not b {
        panic("assertion failed")
    }
}

function panicf(format: string, args: [any]...) {
    panic(fmt::errorf(format, args...))
}
