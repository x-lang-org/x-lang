// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/writebarrier.x
module codegen

function combine2string(mutable p: &[string; 2], a: string, b: string) {
    p[0] = a
    p[1] = b
}

function combine4string(mutable p: &[string; 4], a: string, b: string, c: string, d: string) {
    p[0] = a
    p[1] = b
    p[2] = c
    p[3] = d
}

function combine2slice(mutable p: &[[byte]; 2], a: [byte], b: [byte]) {
    p[0] = a
    p[1] = b
}

function combine4slice(mutable p: &[[byte]; 4], a: [byte], b: [byte], c: [byte], d: [byte]) {
    p[0] = a
    p[1] = b
    p[2] = c
    p[3] = d
}

function tricky_write_nil(p: &integer, mutable q: &&integer) {
    if p == nil {
        *q = p
    }
}

export struct S {
    a: string,
    b: string,
    c: &integer,
}

let mutable g1: &integer

let mutable g2: &integer

function issue71228(mutable dst: &S, ptr: &integer) {
    _ = *dst
    let mutable s = S {}
    let mutable sp = &s
    g1 = nil
    sp.c = ptr
    g2 = nil
    *dst = *sp
}

function write_double(mutable p: &[&integer; 2], x: &integer, y: &integer) {
    p[0] = x
    p[1] = y
}

function write_double_nil(mutable p: &[&integer; 2]) {
    p[0] = nil
    p[1] = nil
}
