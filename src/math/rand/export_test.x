// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/export_test.go
module rand

export function int31n_for_test(mutable r: &Rand, n: int32) -> int32 {
    return r.int31n_inner(n)
}

export function get_normal_distribution_parameters() -> (float, [uint32; 128], [float32; 128], [float32; 128]) {
    return (RN, kn, wn, fn)
}

export function get_exponential_distribution_parameters() -> (float, [uint32; 256], [float32; 256], [float32; 256]) {
    return (RE, ke, we, fe)
}
