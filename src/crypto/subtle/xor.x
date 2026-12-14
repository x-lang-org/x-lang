// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/subtle/xor.go
module subtle

import crypto.internal.fips140.subtle

// xor_bytes sets dst[i] = x[i] ^ y[i] for all i < n = min(x.length(), y.length()),
// returning n, the number of bytes written to dst.
// If dst does not have length at least n,
// XORBytes panics without writing anything to dst.
// dst and x or y may overlap exactly or not at all,
// otherwise XORBytes may panic.
export function xor_bytes(dst: [byte], x: [byte], y: [byte]) -> integer {
    return subtle::xor_bytes(dst, x, y)
}
