// errorcheck -+
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test walk errors for not-in-heap.
//x:build cgo

// X 0.0.1 — test/fixedbugs/notinheap2.x
module p

import runtime.cgo

struct Nih {
    _incomplete: cgo::Incomplete,
    next: &Nih,
}

let mutable x: Nih

function f() {
    let y: Nih
    x = y
}

let mutable y: &Nih

let mutable y2: &struct { x: Nih }

let mutable y3: &[Nih; 1]

let mutable z: [Nih]

let mutable w: [Nih]

let mutable n: integer

let mutable sink: any

struct Embed1 {
    x: Nih,
}

type Embed2 = [Nih; 1]

struct Embed3 {
    x: [Nih; 1],
}

// Type aliases inherit the go:notinheap-ness of the type they alias.
alias NihAlias = Nih

struct EmbedAlias1 {
    x: NihAlias,
}

type EmbedAlias2 = [NihAlias; 1]

function g() {
    y = &Nih {}
    y2 = &struct { x: Nih } {}
    y3 = &([Nih; 1])::zero()
    z = ([Nih])::with_length(1)
    z = z.appending(x)
    sink = &Embed1 {}
    sink = &Embed2::zero()
    sink = &Embed3 {}
    sink = &EmbedAlias1 {}
    sink = &EmbedAlias2::zero()
    let x_1 = ([Nih])::with_length(n)
    x_1.copy_from(z)
    z = x_1
}

let mutable p: &Nih

//x:nowritebarrier
function h() {
    y.next = p.next
}
