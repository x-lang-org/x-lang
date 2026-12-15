// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/internal/boring/bbig/big.x
module bbig

import crypto.internal.boring
import math.big
import unsafe

export function enc(mutable b: &big::Int) -> boring::BigInt {
    if b == nil {
        return nil
    }
    let mutable x = b.bits()
    if x.length() == 0 {
        return boring::BigInt::with_length(0)
    }
    return unsafe::slice((&x[0]) as &uint, x.length())
}

export function dec(mutable b: boring::BigInt) -> &big::Int {
    if b == nil {
        return nil
    }
    if b.length() == 0 {
        return &big::Int {}
    }
    let x = unsafe::slice((&b[0]) as &big::Word, b.length())
    return (&big::Int {}).set_bits(x)
}
