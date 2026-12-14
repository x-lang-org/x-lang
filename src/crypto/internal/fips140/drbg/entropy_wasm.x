// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasm

// X 0.0.1 — src/crypto/internal/fips140/drbg/entropy_wasm.x
module drbg

function get_entropy() -> &[byte; SEED_SIZE] {
    panic("FIPS 140-3 entropy generation is not supported on Wasm")
}
