// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build fips140v1.0

// X 0.0.1 — src/crypto/internal/rand/rand_fips140v1.0.x
module rand

import io

function fips140_set_testing_reader(r: io::Reader) {
    panic("cryptotest.SetGlobalRandom is not supported when building against Go Cryptographic Module v1.0.0")
}
