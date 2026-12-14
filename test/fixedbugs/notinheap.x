// errorcheck -+
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test type-checking errors for not-in-heap types.
//x:build cgo

// X 0.0.1 — test/fixedbugs/notinheap.x
module p

import runtime.cgo

struct Nih {
    _incomplete: cgo::Incomplete,
}

type Embed4 = {Nih: integer}

type Embed5 = {integer: Nih}

type Emebd6 = Channel<Nih>

type Okay1 = &Nih

type Okay2 = [Nih]

type Okay3 = (Nih) -> Nih

interface Okay4 {
    private function f(x: Nih) -> Nih
}

function f() {
    type Embed7 = {Nih: integer}
    type Embed8 = {integer: Nih}
    type Emebd9 = Channel<Nih>
}
