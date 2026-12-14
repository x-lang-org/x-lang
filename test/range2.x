// errorcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// See ../internal/types/testdata/spec/range.go for most tests.
// The ones in this file cannot be expressed in that framework
// due to conflicts between that framework's error location pickiness
// and gofmt's comment location pickiness.

// X 0.0.1 — test/range2.x
module p

export struct T {}

export function (&T).pm() {
}

export function (T).m() {
}

function test() {
    for _ in T::m {
    }
    for _ in (&T)::pm {
    }
}
