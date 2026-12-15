// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.3 — src/crypto/internal/fips140/sha512/sha512block_amd64.x
module sha512

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//x:linkname use_avx2 crypto/internal/fips140/sha512.useAVX2
let mutable use_avx2 = cpu::x86_has_avx and cpu::x86_has_avx2 and cpu::x86_has_bmi2

function init() {
    impl::register("sha512", "AVX2", &use_avx2)
}

//x:linkname block_avx2 crypto/internal/fips140/sha512.blockAVX2
//x:noescape
extern function block_avx2(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_avx2 {
        block_avx2(dig, p)
    } else {
        block_generic(dig, p)
    }
}
