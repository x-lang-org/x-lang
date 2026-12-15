// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (amd64 || arm64 || ppc64 || ppc64le) && !purego

// X 0.0.2 — src/crypto/internal/fips140/subtle/xor_asm.x
module subtle

import unsafe as _

//x:linkname xor_bytes_inner crypto/internal/fips140/subtle.xorBytes
//x:noescape
extern function xor_bytes_inner(dst: &byte, a: &byte, b: &byte, n: integer)
