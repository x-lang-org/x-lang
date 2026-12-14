// asmcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These tests check that atomic instructions without dynamic checks are
// generated for architectures that support them

// X 0.0.1 — test/codegen/atomics.x
module codegen

import sync.atomic

export struct Counter {
    count: int32,
}

export function (mutable c: &Counter).increment() {
    atomic::add_int32(&c.count, 1)
}

function atomic_logical64(mutable x: &atomic::Uint64) -> uint64 {
    let mutable r: uint64 = 0
    x.and(11)
    r += x.and(22)
    x.or(33)
    r += x.or(44)
    return r
}

function atomic_logical32(mutable x: &atomic::Uint32) -> uint32 {
    let mutable r: uint32 = 0
    x.and(11)
    r += x.and(22)
    x.or(33)
    r += x.or(44)
    return r
}
