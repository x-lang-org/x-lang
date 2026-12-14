// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52870: gofrontend gave incorrect error when incorrectly
// compiling ambiguous promoted method.

// X 0.0.1 — test/fixedbugs/issue52870.x
module p

export struct S1 {
    export s2: &S2,
}

export struct S2 {
    export t3: T3,
    export t4: T4,
}

export type T3 = int32

export function (T3).m() {
}

export type T4 = int32

export function (T4).m() {
}
