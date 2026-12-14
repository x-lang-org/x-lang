// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue52228.x
module main

export interface SomeInterface {
    function whatever()
}

export function x<T>() -> T {
    let m: T = T::zero()
    {
        let (_, ok) = try_as<SomeInterface>(m as any)
        if ok {
            let dst: SomeInterface = nil
            (_, _) = try_as<T>(dst)
            return assert_as<T>(dst)
        }
    }
    return m
}

struct Holder {}

function main() {
    x<Holder>()
}
