// asmcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check to make sure that we recognize when the length of an append
// is constant. We check this by making sure that the constant length
// is folded into a load offset.

// X 0.0.1 — test/codegen/issue56440.x
module codegen

function f(x: [integer]) -> integer {
    let mutable s = ([integer])::with_length(3)
    s = s.appending_all([4, 5])
    return x[s.length()]
}

function g(x: [integer], p: &boolean) -> integer {
    let mutable s = ([integer])::with_length(3)
    loop {
        s = s[..<3]
        if s.capacity() < 5 {
            s = ([integer])::with_length_and_capacity(3, 5)
        }
        s = s.appending_all([4, 5])
        if *p {
            return x[s.length()]
        }
    }
    return 0
}
