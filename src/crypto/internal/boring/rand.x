// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/rand.go
module boring

import "C" as c
import unsafe

type RandReader = integer

export function (RandReader).read(mutable b: [byte]) -> (integer, Error) {
    if b.length() > 0 and c::goboringcrypto_rand_bytes((*c::uint8_t)((&b[0]) as unsafe::Pointer), c::size_t(b.length())) == 0 {
        return (0, fail("RAND_bytes"))
    }
    return (b.length(), nil)
}

export const RAND_READER = 0 as RandReader
