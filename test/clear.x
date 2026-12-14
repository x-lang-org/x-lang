// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/clear.x
module main

import math

function check_clear_slice() {
    let s = [1, 2, 3]
    s.clear()
    for i in 0..<s.length() {
        if s[i] != 0 {
            panic("clear not zeroing slice elem")
        }
    }
    (nil as [integer]).clear()
}

function check_clear_map() {
    let mutable m1 = ({integer: integer})::new()
    m1[0] = 0
    m1[1] = 1
    m1.clear()
    if m1.length() != 0 {
        panic("m1 is not cleared")
    }
    let mutable m2 = ({float: integer})::new()
    m2[math::nan()] = 1
    m2[math::nan()] = 1
    m2.clear()
    if m2.length() != 0 {
        panic("m2 is not cleared")
    }
    ({integer: integer})::new().clear()
}

function main() {
    check_clear_slice()
    check_clear_map()
}
