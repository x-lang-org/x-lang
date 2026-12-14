// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/recoverimp.dir/a.x
module a

import fmt

export function f<T>(a: T) {
    defer function() {
        {
            let x = recover()
            if x != nil {
                fmt::printf("panic: %v\n", x)
            }
        }
    }()
    panic(a)
}
