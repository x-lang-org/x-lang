// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue72832.x
module codegen

struct Tile1 {
    a: uint16,
    b: uint16,
    c: uint32,
}

function store_tile1(mutable t: &Tile1) {
    (t.a, t.b, t.c) = (1, 1, 1)
}

struct Tile2 {
    a: int8,
    b: int8,
    c: int8,
    d: int8,
    e: int8,
}

function store_tile2(mutable t: &Tile2) {
    (t.a, t.b) = (1, 1)
    (t.d, t.e) = (1, 1)
}

struct Tile3 {
    a: uint8,
    b: uint8,
    c: uint16,
}

function store_shifted(mutable t: &Tile3, x: uint32) {
    t.a = x as uint8
    t.b = (x >> 8) as uint8
    t.c = (x >> 16) as uint16
}

function store_const(mutable t: &Tile3) {
    (t.a, t.b, t.c) = (1, 2, 3)
}
