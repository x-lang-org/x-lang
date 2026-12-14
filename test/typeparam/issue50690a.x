// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50690a.x
module main

import fmt

// Numeric expresses a type constraint satisfied by any numeric type.
export interface Numeric = uint | uint8 | uint16 | uint32 | uint64 | integer | int8 | int16 | int32 | int64 | float32 | float | complex32 | complex64

// sum returns the sum of the provided arguments.
export function sum<T: Numeric>(args: [T]...) -> T {
    let mutable sum: T = T::zero()
    {
        let mutable i = 0
        while i < args.length() {
            sum += args[i]
            i += 1
        }
    }
    return sum
}

// Ledger is an identifiable, financial record.
export struct Ledger<T: string, K: Numeric> {
    export id_: T,
    export amounts_: [K],
    export sum_fn_: ([K]) -> K,
}

export function (l: Ledger<T, _>).id() -> T {
    return l.id_
}

export function (l: Ledger<_, K>).amounts() -> [K] {
    return l.amounts_
}

export function (l: Ledger<_, K>).sum_fn() -> ([K]) -> K {
    return l.sum_fn_
}

export function print_ledger<T: string, K: Numeric, L: interface { function id() -> T; function amounts() -> [K]; function sum_fn() -> ([K]) -> K }>(l: L) {
    fmt::printf("%s has a sum of %v\n", l.id(), l.sum_fn()(l.amounts()...))
}

function main() {
    print_ledger(Ledger<string, integer> { id_: "fake", amounts_: [1, 2, 3], sum_fn_: sum<integer> })
}
