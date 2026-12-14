// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/xor_loong64.go
module subtle

import crypto.internal.fips140deps.cpu
import crypto.internal.impl

let mutable use_lsx = cpu::loong64_has_lsx

let mutable use_lasx = cpu::loong64_has_lasx

function init() {
    impl::register("subtle", "LSX", &use_lsx)
    impl::register("subtle", "LASX", &use_lasx)
}

//go:noescape
extern function xor_bytes_basic(dst: &byte, a: &byte, b: &byte, n: integer)

//go:noescape
extern function xor_bytes_lsx(dst: &byte, a: &byte, b: &byte, n: integer)

//go:noescape
extern function xor_bytes_lasx(dst: &byte, a: &byte, b: &byte, n: integer)

function xor_bytes_inner(dst: &byte, a: &byte, b: &byte, n: integer) {
    if use_lasx {
        xor_bytes_lasx(dst, a, b, n)
    } else if use_lsx {
        xor_bytes_lsx(dst, a, b, n)
    } else {
        xor_bytes_basic(dst, a, b, n)
    }
}
