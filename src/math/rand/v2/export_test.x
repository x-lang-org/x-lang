// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/rand/v2/export_test.x
module rand

export function get_normal_distribution_parameters() -> (float, [uint32; 128], [float32; 128], [float32; 128]) {
    return (RN, kn, wn, fn)
}

export function get_exponential_distribution_parameters() -> (float, [uint32; 256], [float32; 256], [float32; 256]) {
    return (RE, ke, we, fe)
}
