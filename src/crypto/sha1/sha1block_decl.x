// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (386 || arm || loong64 || riscv64) && !purego

// X 0.0.2 — src/crypto/sha1/sha1block_decl.x
module sha1

//x:noescape
extern function block(dig: &Digest, p: [byte])
