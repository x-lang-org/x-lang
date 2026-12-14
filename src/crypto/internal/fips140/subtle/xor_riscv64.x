// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build riscv64 && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/subtle/xor_riscv64.go
module subtle

import crypto.internal.fips140deps.cpu

//go:noescape
extern function xor_bytes_riscv64(dst: &byte, a: &byte, b: &byte, n: integer, has_v: boolean)

function xor_bytes_inner(dst: &byte, a: &byte, b: &byte, n: integer) {
    xor_bytes_riscv64(dst, a, b, n, cpu::riscv64_has_v)
}
