// errorcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51233.x
module p

export interface RC<RG> = [RG]

export type Fn<RCT: RC<RG>, RG> = (RCT) -> unit

export type FFn<RCT: RC<RG>, RG> = () -> Fn<RCT>

export interface F<RCT: RC<RG>, RG> {
    function fn() -> Fn<RCT>
}

struct ConcreteF<RCT: RC<RG>, RG> {
    make_fn: FFn<RCT>,
}

export function (c: &ConcreteF<RCT, RG>).fn() -> Fn<RCT> {
    return c.make_fn()
}
