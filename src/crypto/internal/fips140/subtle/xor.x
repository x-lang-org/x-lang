// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/xor.go
module subtle

import crypto.internal.fips140.alias
import unsafe as _

//go:linkname xor_bytes crypto/internal/fips140/subtle.XORBytes
// xor_bytes sets dst[i] = x[i] ^ y[i] for all i < n = min(x.length(), y.length()),
// returning n, the number of bytes written to dst.
// If dst does not have length at least n,
// XORBytes panics without writing anything to dst.
// dst and x or y may overlap exactly or not at all,
// otherwise XORBytes may panic.
export function xor_bytes(mutable dst: [byte], mutable x: [byte], mutable y: [byte]) -> integer {
    let n = min(x.length(), y.length())
    if n == 0 {
        return 0
    }
    if n > dst.length() {
        panic("subtle.XORBytes: dst too short")
    }
    if alias::inexact_overlap(dst[..<n], x[..<n]) or alias::inexact_overlap(dst[..<n], y[..<n]) {
        panic("subtle.XORBytes: invalid overlap")
    }
    xor_bytes_inner(&dst[0], &x[0], &y[0], n)
    return n
}
