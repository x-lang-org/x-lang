// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for maps.

// X 0.0.1 — test/escape_map.x
module escape

let mutable sink: any

function map0() {
    let mutable m = ({&integer: &integer})::new()
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
    _ = m
}

function map1() -> &integer {
    let mutable m = ({&integer: &integer})::new()
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
    return m[&i]
}

function map2() -> {&integer: &integer} {
    let mutable m = ({&integer: &integer})::new()
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
    return m
}

function map3() -> [&integer] {
    let mutable m = ({&integer: &integer})::new()
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
    let mutable r: [&integer] = nil
    for k in m.keys() {
        r = r.appending(k)
    }
    return r
}

function map4() -> [&integer] {
    let mutable m = ({&integer: &integer})::new()
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
    let mutable r: [&integer] = nil
    for (k, v) in m {
        if k != nil {
            r = r.appending(v)
        }
    }
    return r
}

function map5(mutable m: {&integer: &integer}) {
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
}

function map6(mutable m: {&integer: &integer}) {
    if m != nil {
        m = ({&integer: &integer})::new()
    }
    let mutable i = 0
    let mutable j = 0
    m[&i] = &j
}

function map7() {
    let mutable i = 0
    let mutable j = 0
    let m = { &i: &j }
    _ = m
}

function map8() {
    let mutable i = 0
    let mutable j = 0
    let m = { &i: &j }
    sink = m
}

function map9() -> &integer {
    let mutable i = 0
    let mutable j = 0
    let m = { &i: &j }
    return m[nil]
}
