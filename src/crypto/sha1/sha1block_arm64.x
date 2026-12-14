// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/sha1/sha1block_arm64.go
module sha1

import crypto.internal.impl
import internal.cpu
import unsafe as _

//go:linkname use_sha1 crypto/sha1.useSHA1
let mutable use_sha1 = cpu::arm64.has_sha1

function init() {
    impl::register("sha1", "Armv8.0", &use_sha1)
}

let k: [uint32] = [0x5A827999, 0x6ED9EBA1, 0x8F1BBCDC, 0xCA62C1D6]

//go:noescape
extern function sha1block(h: [uint32], p: [byte], k: [uint32])

function block(dig: &Digest, p: [byte]) {
    if use_sha1 {
        let h = dig.h[..]
        sha1block(h, p, k)
    } else {
        block_generic(dig, p)
    }
}
