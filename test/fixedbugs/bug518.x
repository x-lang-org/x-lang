// errorcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gofrontend used to accept this.

// X 0.0.1 — test/fixedbugs/bug518.x
module p

export function f2(a: int32) -> boolean {
    return a == C
}

export const C = 34 as uint32
