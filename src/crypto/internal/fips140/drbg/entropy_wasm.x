// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasm

// Translated from go1.27.5 src/crypto/internal/fips140/drbg/entropy_wasm.go
module drbg

function get_entropy() -> &[byte; SEED_SIZE] {
    panic("FIPS 140-3 entropy generation is not supported on Wasm")
}
