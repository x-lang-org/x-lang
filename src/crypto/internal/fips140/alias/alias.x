// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package alias implements memory aliasing tests.
// This code also exists as golang.org/x/crypto/internal/alias.

// Translated from go1.27.5 src/crypto/internal/fips140/alias/alias.go
module alias

import unsafe

// any_overlap reports whether x and y share memory at any (not necessarily
// corresponding) index. The memory beyond the slice length is ignored.
export function any_overlap(mutable x: [byte], mutable y: [byte]) -> boolean {
    return x.length() > 0 and y.length() > 0 and (&x[0]) as unsafe::Pointer as uintptr <= (&y[y.length() - 1]) as unsafe::Pointer as uintptr and (&y[0]) as unsafe::Pointer as uintptr <= (&x[x.length() - 1]) as unsafe::Pointer as uintptr
}

// inexact_overlap reports whether x and y share memory at any non-corresponding
// index. The memory beyond the slice length is ignored. Note that x and y can
// have different lengths and still not have any inexact overlap.
// InexactOverlap can be used to implement the requirements of the crypto/cipher
// AEAD, Block, BlockMode and Stream interfaces.
export function inexact_overlap(mutable x: [byte], mutable y: [byte]) -> boolean {
    if x.length() == 0 or y.length() == 0 or &x[0] == &y[0] {
        return false
    }
    return any_overlap(x, y)
}
