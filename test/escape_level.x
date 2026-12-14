// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test indirection level computation in escape analysis.

// X 0.0.1 — test/escape_level.x
module escape

let mutable sink: any

function level0() {
    let mutable i = 0
    let mutable p0 = &i
    let mutable p1 = &p0
    let mutable p2 = &p1
    sink = &p2
}

function level1() {
    let mutable i = 0
    let mutable p0 = &i
    let mutable p1 = &p0
    let p2 = &p1
    sink = p2
}

function level2() {
    let mutable i = 0
    let mutable p0 = &i
    let mutable p1 = &p0
    let p2 = &p1
    sink = *p2
}

function level3() {
    let mutable i = 0
    let mutable p0 = &i
    let mutable p1 = &p0
    let p2 = &p1
    sink = **p2
}

function level4() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let mutable p2 = p1
    sink = &p2
}

function level5() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let p2 = p1
    sink = p2
}

function level6() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let p2 = p1
    sink = *p2
}

function level7() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let mutable p2 = *p1
    sink = &p2
}

function level8() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let p2 = *p1
    sink = p2
}

function level9() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let p2 = *p1
    sink = *p2
}

function level10() {
    let mutable i = 0
    let p0 = &i
    let mutable p1 = *p0
    let p2 = &p1
    sink = *p2
}

function level11() {
    let mutable i = 0
    let mutable p0 = &i
    let p1 = &p0
    let mutable p2 = **p1
    sink = &p2
}
