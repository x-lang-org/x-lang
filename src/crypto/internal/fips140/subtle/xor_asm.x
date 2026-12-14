// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64 || ppc64 || ppc64le) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/xor_asm.go
module subtle

import unsafe as _

//go:linkname xor_bytes_inner crypto/internal/fips140/subtle.xorBytes
//go:noescape
extern function xor_bytes_inner(dst: &byte, a: &byte, b: &byte, n: integer)
