// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (386 || arm || loong64 || riscv64) && !purego

// Translated from go1.27.5 src/crypto/sha1/sha1block_decl.go
module sha1

//go:noescape
extern function block(dig: &Digest, p: [byte])
