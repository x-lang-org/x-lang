// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue37246.x
module main

function main() {
    let n: int64 = 0
    let mutable a: int64 = 0
    let mutable b: int64 = 0
    {
        let mutable i = 2 as int64
        while i < 10 {
            {
                let mutable j = i
                while j < 10 {
                    if n % (i * j) == 0 and j > 1 and n / (i * j) == 1 {
                        (a, b) = (i, 0)
                        a = n / (i * j)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    if a != b and a != n {
        println("yes")
    }
}
