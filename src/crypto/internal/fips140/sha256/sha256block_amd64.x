// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.2 — src/crypto/internal/fips140/sha256/sha256block_amd64.x
module sha256

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//x:linkname use_avx2 crypto/internal/fips140/sha256.useAVX2
let mutable use_avx2 = cpu::x86_has_avx and cpu::x86_has_avx2 and cpu::x86_has_bmi2

//x:linkname use_shani crypto/internal/fips140/sha256.useSHANI
let mutable use_shani = cpu::x86_has_avx and cpu::x86_has_sha and cpu::x86_has_sse41 and cpu::x86_has_ssse3

function init() {
    impl::register("sha256", "AVX2", &use_avx2)
    impl::register("sha256", "SHA-NI", &use_shani)
}

//x:linkname block_avx2 crypto/internal/fips140/sha256.blockAVX2
//x:noescape
extern function block_avx2(dig: &Digest, p: [byte])

//x:linkname block_shani crypto/internal/fips140/sha256.blockSHANI
//x:noescape
extern function block_shani(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_shani {
        block_shani(dig, p)
    } else if use_avx2 {
        block_avx2(dig, p)
    } else {
        block_generic(dig, p)
    }
}
