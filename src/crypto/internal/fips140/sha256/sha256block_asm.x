// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (386 || loong64 || riscv64) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/sha256block_asm.go
module sha256

//go:noescape
extern function block(dig: &Digest, p: [byte])
