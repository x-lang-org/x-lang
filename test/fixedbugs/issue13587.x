// errorcheck -0 -l -d=wb
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test write barrier for implicit assignments to result parameters
// that have escaped to the heap.

// X 0.0.1 — test/fixedbugs/issue13587.x
module issue13587

import errors

extern function escape(p: &Error)

export function f() -> Error {
    let mutable err: Error = nil
    escape(&err)
    return errors::new("error")
}
