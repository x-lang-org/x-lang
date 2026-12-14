// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5291.dir/pkg1.x
module pkg1

import runtime

export type T2 = &[string]

export struct Data {
    export t1: &[T2],
}

export function crash_call() -> Error {
    let mutable d = Data {}
    {
        let mutable count = 0
        while count < 10 {
            runtime::gc()
            let len = 2
            let mutable x = ([T2])::with_length(len)
            d = Data { t1: &x }
            {
                let mutable j = 0
                while j < len {
                    let mutable y = ([string])::with_length(1)
                    (*d.t1)[j] = &y
                    j += 1
                }
            }
            count += 1
        }
    }
    return nil
}
