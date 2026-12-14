// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/internal/rand/rand_fips140v1.26.go
module rand

import crypto.internal.fips140.drbg
import io

function fips140_set_testing_reader(r: io::Reader) {
    drbg::set_testing_reader(r)
}
