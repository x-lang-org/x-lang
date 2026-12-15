// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (loong64 || riscv64) && !purego

// X 0.0.2 — src/crypto/internal/fips140/sha512/sha512block_asm.x
module sha512

//x:noescape
extern function block(dig: &Digest, p: [byte])
