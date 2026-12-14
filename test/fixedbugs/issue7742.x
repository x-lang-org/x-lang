// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7742: cannot use &autotmp_0001 (type *map[string]string) as type *string in function argument

// X 0.0.1 — test/fixedbugs/issue7742.x
module main

let mutable m: {string: string}

let mutable v: string

function main() {
    (m[v], _) = (v, v)
}
