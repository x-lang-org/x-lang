// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.3 — src/crypto/sha1/sha1block_s390x.x
module sha1

import crypto.internal.impl
import internal.cpu
import unsafe as _

//x:linkname use_sha1 crypto/sha1.useSHA1
let mutable use_sha1 = cpu::s390_x.has_sha1

function init() {
    impl::register("sha1", "CPACF", &use_sha1)
}

//x:linkname block_s390_x crypto/sha1.blockS390X
//x:noescape
extern function block_s390_x(dig: &Digest, p: [byte])

function block(dig: &Digest, p: [byte]) {
    if use_sha1 {
        block_s390_x(dig, p)
    } else {
        block_generic(dig, p)
    }
}
