// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/alias3.dir/a.x
module a

import go.build

export alias Float64 = float

export alias Rune = character

export type Int = integer

export alias IntAlias = Int

export alias IntAlias2 = IntAlias

export struct S {
    export int: Int,
    export int_alias: IntAlias,
    export int_alias2: IntAlias2,
}

export alias Context = build::Context

export interface I1 {
    function m1(_: IntAlias2) -> Float64
    function m2() -> Context
}

export alias I2 = interface { function m1(_: Int) -> float; function m2() -> build::Context }

let mutable i1: I1

let i2: I2 = i1
