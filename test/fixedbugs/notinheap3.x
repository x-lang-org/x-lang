// errorcheck -+ -0 -l -d=wb
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test write barrier elimination for notinheap.
//x:build cgo

// X 0.0.1 — test/fixedbugs/notinheap3.x
module p

import runtime.cgo

struct T1 {
    x: &Nih,
    s: [Nih],
    y: [byte; 1024],
}

struct T2 {
    x: &Ih,
    s: [Ih],
    y: [byte; 1024],
}

struct Nih {
    _incomplete: cgo::Incomplete,
    x: uintptr,
}

struct Ih {
    x: uintptr,
}

let mutable v1: T1

let mutable v2: T2

let mutable v1s: [T1]

let mutable v2s: [T2]

function f() {
    v1.x = nil
    v2.x = nil
    v1.s = nil as [Nih]
    v2.s = nil as [Ih]
}

function g() {
    v1 = T1 { x: nil }
    v2 = T2 { x: nil }
}

function h() {
    v1s.copy_from(v1s[1..])
    v2s.copy_from(v2s[1..])
    _ = v1s.extend(v1s)
    _ = v2s.extend(v2s)
}

let mutable slice_ih: [&Ih]

let mutable slice_nih: [&Nih]

function slice_clear() {
    for i in 0..<slice_ih.length() {
        slice_ih[i] = nil
    }
    for i in 0..<slice_nih.length() {
        slice_nih[i] = nil
    }
}
