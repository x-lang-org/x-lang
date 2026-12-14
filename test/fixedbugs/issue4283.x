// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4283: nil == nil can't be done as the type is unknown.

// X 0.0.1 — test/fixedbugs/issue4283.x
module p

export function f1() -> boolean {
    return nil == nil
}

export function f2() -> boolean {
    return nil != nil
}
