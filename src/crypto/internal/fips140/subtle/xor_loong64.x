// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.3 — src/crypto/internal/fips140/subtle/xor_loong64.x
module subtle

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//x:linkname use_lsx crypto/internal/fips140/subtle.useLSX
let mutable use_lsx = cpu::loong64_has_lsx

//x:linkname use_lasx crypto/internal/fips140/subtle.useLASX
let mutable use_lasx = cpu::loong64_has_lasx

function init() {
    impl::register("subtle", "LSX", &use_lsx)
    impl::register("subtle", "LASX", &use_lasx)
}

//x:linkname xor_bytes_basic crypto/internal/fips140/subtle.xorBytesBasic
//x:noescape
extern function xor_bytes_basic(dst: &byte, a: &byte, b: &byte, n: integer)

//x:linkname xor_bytes_lsx crypto/internal/fips140/subtle.xorBytesLSX
//x:noescape
extern function xor_bytes_lsx(dst: &byte, a: &byte, b: &byte, n: integer)

//x:linkname xor_bytes_lasx crypto/internal/fips140/subtle.xorBytesLASX
//x:noescape
extern function xor_bytes_lasx(dst: &byte, a: &byte, b: &byte, n: integer)

//x:linkname xor_bytes_inner crypto/internal/fips140/subtle.xorBytes
function xor_bytes_inner(dst: &byte, a: &byte, b: &byte, n: integer) {
    if use_lasx {
        xor_bytes_lasx(dst, a, b, n)
    } else if use_lsx {
        xor_bytes_lsx(dst, a, b, n)
    } else {
        xor_bytes_basic(dst, a, b, n)
    }
}
