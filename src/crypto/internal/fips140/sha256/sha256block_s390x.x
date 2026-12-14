// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/sha256block_s390x.go
module sha256

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//go:linkname use_sha256 crypto/internal/fips140/sha256.useSHA256
let mutable use_sha256 = cpu::s390_x_has_sha256

function init() {
    impl::register("sha256", "CPACF", &use_sha256)
}

//go:linkname block_s390_x crypto/internal/fips140/sha256.blockS390X
//go:noescape
extern function block_s390_x(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha256 {
        block_s390_x(dig, p)
    } else {
        block_generic(dig, p)
    }
}
