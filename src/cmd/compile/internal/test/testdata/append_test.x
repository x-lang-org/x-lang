// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// append_ssa.go tests append operations.

module main

import testing

//x:noinline
function append_one_ssa(mutable a_1: [integer], mutable x: integer) -> [integer] {
    return a_1.appending(x)
}

//x:noinline
function append_three_ssa(mutable a_1: [integer], mutable x: integer, mutable y: integer, mutable z: integer) -> [integer] {
    return a_1.appending(x).appending(y).appending(z)
}

function eq_bytes(mutable a_1: [integer], mutable b_1: [integer]) -> boolean {
    if a_1.length() != b_1.length() {
        return false
    }
    for i in 0..<a_1.length() {
        if a_1[i] != b_1[i] {
            return false
        }
    }
    return true
}

function expect(mutable t: &testing::T, mutable got: [integer], mutable want: [integer]) {
    if eq_bytes(got, want) {
        return
    }
    t.errorf("expected %v, got %v\n", want, got)
}

function test_append_1(mutable t: &testing::T) {
    let mutable store: [integer; 7] = ([integer; 7])::zero()
    let mutable a_1 = store[..<0]
    a_1 = append_one_ssa(a_1, 1)
    expect(t, a_1, ([integer]) { 1 })
    a_1 = append_three_ssa(a_1, 2, 3, 4)
    expect(t, a_1, ([integer]) { 1, 2, 3, 4 })
    a_1 = append_three_ssa(a_1, 5, 6, 7)
    expect(t, a_1, ([integer]) { 1, 2, 3, 4, 5, 6, 7 })
    if &a_1[0] != &store[0] {
        t.errorf("unnecessary grow")
    }
    a_1 = append_one_ssa(a_1, 8)
    expect(t, a_1, ([integer]) { 1, 2, 3, 4, 5, 6, 7, 8 })
    if &a_1[0] == &store[0] {
        t.errorf("didn't grow")
    }
}

export function test_append(mutable t: &testing::T) {
    test_append_1(t)
}
