// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/atomic_bits.go
module quic

import sync.atomic

// AtomicBits is an atomic uint32 that supports setting individual bits.
struct AtomicBits<T: uint32> {
    bits: atomic::Uint32,
}

// AtomicBits.set sets the bits in mask to the corresponding bits in v.
// It returns the new value.
function (mutable a: &AtomicBits<T>).set(v: T, mask: T) -> T {
    if v & ~mask != 0 {
        panic("BUG: bits in v are not in mask")
    }
    loop {
        let o = a.bits.load()
        let n = (o & ~(mask as uint32)) | (v as uint32)
        if a.bits.compare_and_swap(o, n) {
            return n as T
        }
    }
}

function (mutable a: &AtomicBits<T>).load() -> T {
    return a.bits.load() as T
}
