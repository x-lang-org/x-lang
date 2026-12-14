// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!386 && !amd64 && !arm && !arm64 && !loong64 && !riscv64 && !s390x) || purego

// Translated from go1.27.5 src/crypto/sha1/sha1block_generic.go
module sha1

function block(dig: &Digest, p: [byte]) {
    block_generic(dig, p)
}
