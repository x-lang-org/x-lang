// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug377.dir/one.x
module one

export function foo() -> (int64, &integer) {
    return (42, nil)
}
