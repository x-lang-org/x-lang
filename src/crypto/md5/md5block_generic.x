// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!386 && !amd64 && !arm && !arm64 && !loong64 && !ppc64 && !ppc64le && !riscv64 && !s390x) || purego

// Translated from go1.27.5 src/crypto/md5/md5block_generic.go
module md5

const HAVE_ASM = false

function block(dig: &Digest, p: [byte]) {
    block_generic(dig, p)
}
