// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case that gccgo failed to compile.

// X 0.0.1 — test/fixedbugs/bug493.x
module p

export function f() -> [string] {
    return [""]
}

export let v = append(f())
