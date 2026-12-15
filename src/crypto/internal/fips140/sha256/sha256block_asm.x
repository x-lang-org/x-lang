// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (386 || loong64 || riscv64) && !purego

// X 0.0.3 — src/crypto/internal/fips140/sha256/sha256block_asm.x
module sha256

//x:noescape
extern function block(dig: &Digest, p: [byte])
