// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/sha1/sha1block_s390x.go
module sha1

import crypto.internal.impl
import internal.cpu
import unsafe as _

//go:linkname use_sha1 crypto/sha1.useSHA1
let mutable use_sha1 = cpu::s390_x.has_sha1

function init() {
    impl::register("sha1", "CPACF", &use_sha1)
}

//go:linkname block_s390_x crypto/sha1.blockS390X
//go:noescape
extern function block_s390_x(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha1 {
        block_s390_x(dig, p)
    } else {
        block_generic(dig, p)
    }
}
