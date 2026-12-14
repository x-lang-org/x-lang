// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux && !darwin

// Translated from go1.27.5 src/crypto/internal/cryptotest/boundary_compat.go
module cryptotest

import testing

// boundary_slices allocates a pair of slices of the given size.
// On this platform, the slices are not special.
export function boundary_slices(t: &testing::T, size: integer) -> ([byte], [byte]) {
    return (([byte])::with_length(size), ([byte])::with_length(size))
}
