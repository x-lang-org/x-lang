// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// WARNING: Please avoid updating this file.
// See the warning in ../devirt.go for more details.

module mult

let mutable sink: integer

export interface Multiplier {
    function multiply(a: integer, b: integer) -> integer
}

export struct Mult {
}

export function (mutable self_recv: Mult).multiply(mutable a: integer, mutable b: integer) -> integer {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return a * b
}

export struct NegMult {
}

export function (mutable self_recv: NegMult).multiply(mutable a: integer, mutable b: integer) -> integer {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return (-1 * a) * b
}

// N.B. Different types than AddFunc to test intra-line disambiguation.
export type MultFunc = (int64, int64) -> int64

export function mult_fn(mutable a: int64, mutable b: int64) -> int64 {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return a * b
}

export function neg_mult_fn(mutable a: int64, mutable b: int64) -> int64 {
    {
        let mutable i = 0
        while i < 1000 {
            sink += 1
            i += 1
        }
    }
    return (-1 * a) * b
}

//x:noinline
export function mult_closure() -> MultFunc {
    let mutable c = 1
    return function(mutable a: int64, mutable b: int64) -> int64 {
        {
            let mutable i = 0
            while i < 1000 {
                sink += 1
                i += 1
            }
        }
        return (a * b) * (c as int64)
    }
}

//x:noinline
export function neg_mult_closure() -> MultFunc {
    let mutable c = 1
    return function(mutable a: int64, mutable b: int64) -> int64 {
        {
            let mutable i = 0
            while i < 1000 {
                sink += 1
                i += 1
            }
        }
        return ((-1 * a) * b) * (c as int64)
    }
}
