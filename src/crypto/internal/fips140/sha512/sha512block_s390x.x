// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.3 — src/crypto/internal/fips140/sha512/sha512block_s390x.x
module sha512

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//x:linkname use_sha512 crypto/internal/fips140/sha512.useSHA512
let mutable use_sha512 = cpu::s390_x_has_sha512

function init() {
    impl::register("sha512", "CPACF", &use_sha512)
}

//x:linkname block_s390_x crypto/internal/fips140/sha512.blockS390X
//x:noescape
extern function block_s390_x(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha512 {
        block_s390_x(dig, p)
    } else {
        block_generic(dig, p)
    }
}
