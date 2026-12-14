// errorcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51232.x
module p

export interface RC<RG> = [RG]

export type Fn<RCT: RC<RG>, RG> = (RCT) -> unit

export interface F<RCT: RC<RG>, RG> {
    function fn() -> Fn<RCT>
}

struct ConcreteF<RCT: RC<RG>, RG> {
    make_fn: () -> Fn<RCT>,
}

export function (c: &ConcreteF<RCT, RG>).fn() -> Fn<RCT> {
    return c.make_fn()
}

export function new_concrete<RCT: RC<RG>, RG>(rc: RCT) -> F<RCT> {
    return &ConcreteF<RCT> { make_fn: nil }
}
