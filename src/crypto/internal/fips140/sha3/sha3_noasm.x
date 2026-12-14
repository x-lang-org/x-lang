// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !arm64 && !s390x) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/sha3/sha3_noasm.go
module sha3

import unsafe as _

//go:linkname keccak_f1600 crypto/internal/fips140/sha3.keccakF1600
function keccak_f1600(a: &[byte; 200]) {
    keccak_f1600_generic(a)
}

function (d: &Digest).write(p: [byte]) -> (integer, Error) {
    return d.write_generic(p)
}

function (d: &Digest).read(out: [byte]) -> (integer, Error) {
    return d.read_generic(out)
}

function (d: &Digest).sum(b: [byte]) -> [byte] {
    return d.sum_generic(b)
}
