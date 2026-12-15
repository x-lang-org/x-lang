// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.2 — src/crypto/sha1/sha1block_amd64.x
module sha1

import crypto.internal.impl
import internal.cpu
import unsafe as _

//x:linkname block_avx2 crypto/sha1.blockAVX2
//x:noescape
extern function block_avx2(dig: &Digest, p: [byte])

//x:linkname block_shani crypto/sha1.blockSHANI
//x:noescape
extern function block_shani(dig: &Digest, p: [byte])

//x:linkname use_avx2 crypto/sha1.useAVX2
let mutable use_avx2 = cpu::x86.has_avx and cpu::x86.has_avx2 and cpu::x86.has_bmi1 and cpu::x86.has_bmi2

//x:linkname use_shani crypto/sha1.useSHANI
let mutable use_shani = cpu::x86.has_avx and cpu::x86.has_sha and cpu::x86.has_sse41 and cpu::x86.has_ssse3

function init() {
    impl::register("sha1", "AVX2", &use_avx2)
    impl::register("sha1", "SHA-NI", &use_shani)
}

function block(dig: &Digest, p: [byte]) {
    if use_shani {
        block_shani(dig, p)
    } else if use_avx2 and p.length() >= 256 {
        let mutable safe_len = p.length() - 128
        if safe_len % 128 != 0 {
            safe_len -= 64
        }
        block_avx2(dig, p[..<safe_len])
        block_generic(dig, p[safe_len..])
    } else {
        block_generic(dig, p)
    }
}
