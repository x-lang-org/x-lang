// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha512/sha512block_s390x.go
module sha512

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//go:linkname use_sha512 crypto/internal/fips140/sha512.useSHA512
let mutable use_sha512 = cpu::s390_x_has_sha512

function init() {
    impl::register("sha512", "CPACF", &use_sha512)
}

//go:linkname block_s390_x crypto/internal/fips140/sha512.blockS390X
//go:noescape
extern function block_s390_x(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha512 {
        block_s390_x(dig, p)
    } else {
        block_generic(dig, p)
    }
}
