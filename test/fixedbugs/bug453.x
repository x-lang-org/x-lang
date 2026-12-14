// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4138: bug in floating-point registers numbering.
// Makes 6g unable to use more than 11 registers.

// X 0.0.1 — test/fixedbugs/bug453.x
module main

function formula() -> float32 {
    let m_a = ([float32; 1]) { 1.0 }
    let det1 = m_a[0]
    let det2 = m_a[0]
    let det3 = m_a[0]
    let det4 = m_a[0]
    let det5 = m_a[0]
    let det6 = m_a[0]
    let det7 = m_a[0]
    let det8 = m_a[0]
    let det9 = m_a[0]
    let det10 = m_a[0]
    let det11 = m_a[0]
    let det12 = m_a[0]
    return det1 + det2 * det3 + det4 * det5 + det6 * det7 + det8 * det9 + det10 * det11 + det12
}

function main() {
    let x = formula()
    if x != 7.0 {
        println(x, 7.0)
        panic("x != 7.0")
    }
}
