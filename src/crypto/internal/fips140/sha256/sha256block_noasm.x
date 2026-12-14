// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!386 && !amd64 && !arm64 && !loong64 && !ppc64 && !ppc64le && !riscv64 && !s390x) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/sha256block_noasm.go
module sha256

function block(dig: &Digest, p: [byte]) {
    block_generic(dig, p)
}
