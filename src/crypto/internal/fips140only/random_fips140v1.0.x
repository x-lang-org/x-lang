// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build fips140v1.0 || fips140v1.26

// X 0.0.3 — src/crypto/internal/fips140only/random_fips140v1.0.x
module fips140only

import crypto.internal.fips140.drbg
import io

export function approved_random_reader(r: io::Reader) -> boolean {
    let (_, ok) = try_as<drbg::DefaultReader>(r)
    return ok
}
