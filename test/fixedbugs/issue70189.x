// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue70189.x
module main

function nan() -> float {
    let x: float = 0.0
    let y: float = 0.0
    return x / y
}

function main() {
    let mutable m = ({float: integer})::new()
    {
        let mutable i = 0
        while i < 8 {
            m[nan()] = i
            i += 1
        }
    }
    let mutable start = true
    for v in m.values() {
        if start {
            {
                let mutable i = 0
                while i < 10 {
                    m[i as float] = i
                    i += 1
                }
            }
            m.clear()
            start = false
        } else {
            panic(v)
        }
    }
}
