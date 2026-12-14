// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66663.x
module p

export type Iterator<A> = () -> (boolean, A)

export interface Range<A> {
    function blocks() -> Iterator<Block<A>>
}

export interface Block<A> extends Range<A> {}

struct RangeImpl<A> {}

export function (r: &RangeImpl<A>).blocks() -> Iterator<Block<A>> {
    return function() -> (boolean, Block<A>) {
        let a: Block<A> = nil
        return (false, a)
    }
}

export function new_range<A>() -> Range<A> {
    return &RangeImpl<A> {}
}

export struct AddrImpl {}
