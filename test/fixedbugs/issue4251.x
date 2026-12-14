// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4251: slice with inverted range is an error.

// X 0.0.1 — test/fixedbugs/issue4251.x
module p

export function f1(s: [byte]) -> [byte] {
    return s[2..<1]
}

export function f2(a: [byte; 10]) -> [byte] {
    return a[2..<1]
}

export function f3(s: string) -> string {
    return s[2..<1]
}
