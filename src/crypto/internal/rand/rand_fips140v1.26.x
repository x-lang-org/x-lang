// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !fips140v1.0

// X 0.0.2 — src/crypto/internal/rand/rand_fips140v1.26.x
module rand

import crypto.internal.fips140.drbg
import io

function fips140_set_testing_reader(r: io::Reader) {
    drbg::set_testing_reader(r)
}
