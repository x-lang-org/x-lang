// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/listimp.dir/a.x
module a

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

// List is a linked list of ordered values of type T.
export struct List<T: Ordered> {
    export next: &List<T>,
    export val: T,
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
export struct ListNum<T: OrderedNum> {
    export next: &ListNum<T>,
    export val: T,
}

export const CLIP = 5

// ListNum.clipped_largest returns the largest in the list of OrderNums, but a max of 5.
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
