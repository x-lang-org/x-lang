// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33219.dir/b.x
module b

import "./a"

export type Service = uint64

let mutable q: &Service

let mutable r: &Service

struct F {}

let mutable fk: F

export function no(s: a::A, qq: uint8) -> &Service {
    defer function() {
        (q, r) = (r, q)
    }()
    return q
}

export function yes(s: a::A, p: &uint64) -> a::A {
    return a::v(s, fk, p)
}
