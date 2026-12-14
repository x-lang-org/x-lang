// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.1 — src/crypto/internal/fips140/sha3/sha3_amd64.x
module sha3

import unsafe as _

//x:linkname keccak_f1600 crypto/internal/fips140/sha3.keccakF1600
//x:noescape
extern function keccak_f1600(a: &[byte; 200])

function (mutable d: &Digest).write_inner(p: [byte]) -> (integer, Error) {
    return d.write_generic(p)
}

function (mutable d: &Digest).read(out: [byte]) -> (integer, Error) {
    return d.read_generic(out)
}

function (mutable d: &Digest).sum_inner(b: [byte]) -> [byte] {
    return d.sum_generic(b)
}
