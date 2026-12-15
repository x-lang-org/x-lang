// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build fips140v1.0 || fips140v1.26

// X 0.0.2 — src/crypto/internal/rand/random_fips140v1.0.x
module rand

import crypto.internal.fips140.drbg
import io

// is_default_reader reports whether r is the default [crypto/rand.Reader].
// If true, the Read method of r can be assumed to call `drbg::read`.
export function is_default_reader(r: io::Reader) -> boolean {
    if r != nil and r == reader {
        return true
    }
    return drbg::is_default_reader(r)
}
