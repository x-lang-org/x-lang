// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59411.x
module main

import math
import reflect

function main() {
    {
        let mutable i = 0
        while i < 100 {
            f()
            g()
            i += 1
        }
    }
}

function f() {
    let mutable m = ({float: integer})::new()
    // Fill to just before a growth trigger.
    const N = 13 << 4
    {
        let mutable i = 0
        while i < N {
            m[math::nan()] = i
            i += 1
        }
    }
    m[math::nan()] = N
    let mutable i = 0
    for _ in m.keys() {
        if i == 6 {
            m.clear()
        } else if i > 6 {
            panic("BAD")
        }
        i += 1
    }
    if m.length() != 0 {
        panic("clear did not empty the map")
    }
}

function g() {
    let mutable m = ({float: integer})::new()
    // Fill to just before a growth trigger.
    const N = 13 << 4
    {
        let mutable i = 0
        while i < N {
            m[math::nan()] = i
            i += 1
        }
    }
    m[math::nan()] = N
    let mutable i = 0
    let v = reflect::value_of(m)
    let mutable iter = v.map_range()
    while iter.next() {
        if i == 6 {
            v.clear()
        } else if i > 6 {
            panic("BAD")
        }
        i += 1
    }
    if v.len() != 0 {
        panic("clear did not empty the map")
    }
}
