// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/filter.go
module scan

import unsafe

//go:linkname filter_nil internal/runtime/gc/scan.FilterNil
// filter_nil packs non-nil (non-zero) values in bufp together
// at the beginning of bufp, returning the length of the
// packed buffer. It treats bufp as an array of size n.
export function filter_nil(bufp: &uintptr, n: int32) -> int32 {
    let mutable buf = unsafe::slice(bufp, n as integer)
    let mutable lo = 0
    let mutable hi = buf.length() - 1
    while lo < hi {
        while lo < hi and buf[hi] == 0 {
            hi -= 1
        }
        while lo < hi and buf[lo] != 0 {
            lo += 1
        }
        if lo >= hi {
            break
        }
        buf[lo] = buf[hi]
        hi -= 1
    }
    if hi >= 0 and buf[hi] == 0 {
        hi -= 1
    }
    return (hi as int32) + 1
}
