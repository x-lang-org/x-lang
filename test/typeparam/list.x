// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/list.x
module main

import fmt

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

// List is a linked list of ordered values of type T.
struct List<T: Ordered> {
    next: &List<T>,
    val: T,
}

export function (l: &List<T>).largest() -> T {
    let mutable max: T = T::zero()
    {
        let mutable p = l
        while p != nil {
            if p.val > max {
                max = p.val
            }
            p = p.next
        }
    }
    return max
}

export interface OrderedNum = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

// ListNum is a linked _List of ordered numeric values of type T.
struct ListNum<T: OrderedNum> {
    next: &ListNum<T>,
    val: T,
}

export const CLIP = 5

// ListNum.clipped_largest returns the largest in the list of OrderNums, but a max of 5.
// Test use of untyped constant in an expression with a generically-typed parameter
export function (l: &ListNum<T>).clipped_largest() -> T {
    let mutable max: T = T::zero()
    {
        let mutable p = l
        while p != nil {
            if p.val > max and p.val < CLIP {
                max = p.val
            }
            p = p.next
        }
    }
    return max
}

function main() {
    let i3 = &List<integer> { next: nil, val: 1 }
    let i2 = &List<integer> { next: i3, val: 3 }
    let mutable i1 = &List<integer> { next: i2, val: 2 }
    {
        let got = i1.largest()
        let want = 3
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let b3 = &List<byte> { next: nil, val: 1 as byte }
    let b2 = &List<byte> { next: b3, val: 3 as byte }
    let mutable b1 = &List<byte> { next: b2, val: 2 as byte }
    {
        let got = b1.largest()
        let want = 3 as byte
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let f3 = &List<float> { next: nil, val: 13.5 }
    let f2 = &List<float> { next: f3, val: 1.2 }
    let mutable f1 = &List<float> { next: f2, val: 4.5 }
    {
        let got = f1.largest()
        let want = 13.5
        if got != want {
            panic(fmt::sprintf("got %f, want %f", got, want))
        }
    }
    let s3 = &List<string> { next: nil, val: "dd" }
    let s2 = &List<string> { next: s3, val: "aa" }
    let mutable s1 = &List<string> { next: s2, val: "bb" }
    {
        let got = s1.largest()
        let want = "dd"
        if got != want {
            panic(fmt::sprintf("got %s, want %s", got, want))
        }
    }
    let j3 = &ListNum<integer> { next: nil, val: 1 }
    let j2 = &ListNum<integer> { next: j3, val: 32 }
    let mutable j1 = &ListNum<integer> { next: j2, val: 2 }
    {
        let got = j1.clipped_largest()
        let want = 2
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let g3 = &ListNum<float> { next: nil, val: 13.5 }
    let g2 = &ListNum<float> { next: g3, val: 1.2 }
    let mutable g1 = &ListNum<float> { next: g2, val: 4.5 }
    {
        let got = g1.clipped_largest()
        let want = 4.5
        if got != want {
            panic(fmt::sprintf("got %f, want %f", got, want))
        }
    }
}
