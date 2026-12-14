// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha3/sha3_arm64.go
module sha3

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import runtime
import unsafe as _

//go:linkname use_sha3 crypto/internal/fips140/sha3.useSHA3
// On non-Apple ARM64, the SHA-3 instructions are apparently slower than the
// pure Go implementation. Checking GOOS is a bit blunt, as it also excludes
// Asahi Linux; we might consider checking the MIDR model in the future.
let mutable use_sha3 = cpu::arm64_has_sha3 and runtime::GOOS == "darwin"

function init() {
    impl::register("sha3", "Armv8.2", &use_sha3)
}

//go:linkname keccak_f1600_neon crypto/internal/fips140/sha3.keccakF1600NEON
//go:noescape
extern function keccak_f1600_neon(a: &[byte; 200])

//go:linkname keccak_f1600 crypto/internal/fips140/sha3.keccakF1600
function keccak_f1600(a: &[byte; 200]) {
    if use_sha3 {
        keccak_f1600_neon(a)
    } else {
        keccak_f1600_generic(a)
    }
}

function (mutable d: &Digest).write_inner(p: [byte]) -> (integer, Error) {
    return d.write_generic(p)
}

function (mutable d: &Digest).read(out: [byte]) -> (integer, Error) {
    return d.read_generic(out)
}

function (mutable d: &Digest).sum_inner(b: [byte]) -> [byte] {
    return d.sum_generic(b)
}
