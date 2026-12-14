// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha512/sha512block_arm64.go
module sha512

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//go:linkname use_sha512 crypto/internal/fips140/sha512.useSHA512
let mutable use_sha512 = cpu::arm64_has_sha512

function init() {
    impl::register("sha512", "Armv8.2", &use_sha512)
}

//go:linkname block_sha512 crypto/internal/fips140/sha512.blockSHA512
//go:noescape
extern function block_sha512(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha512 {
        block_sha512(dig, p)
    } else {
        block_generic(dig, p)
    }
}
