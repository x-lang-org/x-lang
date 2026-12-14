// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !arm64 && !loong64 && !ppc64 && !ppc64le && !riscv64) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/xor_generic.go
module subtle

import runtime
import unsafe

const WORD_SIZE = unsafe::sizeof(0 as uintptr)

const SUPPORTS_UNALIGNED = runtime::GOARCH == "386" or runtime::GOARCH == "amd64" or runtime::GOARCH == "ppc64" or runtime::GOARCH == "ppc64le" or runtime::GOARCH == "s390x"

//go:linkname xor_bytes crypto/internal/fips140/subtle.xorBytes
function xor_bytes(dstb: &byte, xb: &byte, yb: &byte, n: integer) {
    let mutable dst = unsafe::slice(dstb, n)
    let mutable x = unsafe::slice(xb, n)
    let mutable y = unsafe::slice(yb, n)
    if SUPPORTS_UNALIGNED or aligned(dstb, xb, yb) {
        xor_loop(words(dst), words(x), words(y))
        if (n as uintptr) % WORD_SIZE == 0 {
            return
        }
        let done = n & ~((WORD_SIZE - 1) as integer)
        dst = dst[done..]
        x = x[done..]
        y = y[done..]
    }
    xor_loop(dst, x, y)
}

// aligned reports whether dst, x, and y are all word-aligned pointers.
function aligned(dst: &byte, x: &byte, y: &byte) -> boolean {
    return ((dst as unsafe::Pointer as uintptr) | (x as unsafe::Pointer as uintptr) | (y as unsafe::Pointer as uintptr)) & (WORD_SIZE - 1) == 0
}

// words returns a []uintptr pointing at the same data as x,
// with any trailing partial word removed.
function words(mutable x: [byte]) -> [uintptr] {
    let n = (x.length() as uintptr) / WORD_SIZE
    if n == 0 {
        return nil
    }
    return unsafe::slice((&x[0]) as unsafe::Pointer as &uintptr, n)
}

function xor_loop<T: byte | uintptr>(mutable dst: [T], mutable x: [T], mutable y: [T]) {
    x = x[..<dst.length()]
    y = y[..<dst.length()]
    for i in 0..<dst.length() {
        dst[i] = x[i] ^ y[i]
    }
}
