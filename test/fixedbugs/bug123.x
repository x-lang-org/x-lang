// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug123.x
module main

export const F = 1

function fn(i: integer) -> integer {
    if i == F() {
        return 0
    }
    return 1
}
