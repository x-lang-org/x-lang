// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 13779: provide better error message when directly assigning to struct field in map

// X 0.0.1 — test/fixedbugs/issue13779.x
module main

function main() {
    struct Person {
        age: integer,
        weight: integer,
        height: integer,
    }
    let mutable students = { "sally": Person { age: 12, weight: 50, height: 32 } }
    students["sally"].age = 3
}
