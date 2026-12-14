// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build fips140v1.0 || fips140v1.26

// Translated from go1.27.5 src/crypto/internal/rand/random_fips140v1.0.go
module rand

import crypto.internal.fips140.drbg
import io

// is_default_reader reports whether r is the default [crypto/rand.Reader].
// If true, the Read method of r can be assumed to call `drbg::read`.
export function is_default_reader(r: io::Reader) -> boolean {
    let (_, ok) = try_as<drbg::DefaultReader>(r)
    return ok
}
