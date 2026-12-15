// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.2 — src/crypto/internal/fips140/sha256/sha256block_arm64.x
module sha256

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//x:linkname use_sha2 crypto/internal/fips140/sha256.useSHA2
let mutable use_sha2 = cpu::arm64_has_sha2

function init() {
    impl::register("sha256", "Armv8.0", &use_sha2)
}

//x:linkname block_sha2 crypto/internal/fips140/sha256.blockSHA2
//x:noescape
extern function block_sha2(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha2 {
        block_sha2(dig, p)
    } else {
        block_generic(dig, p)
    }
}
