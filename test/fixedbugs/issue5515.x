// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5515: miscompilation doing inlining in generated method wrapper

// X 0.0.1 — test/fixedbugs/issue5515.x
module main

export type T = uint32

function main() {
    let mutable b = ([T])::with_length(8)
    b[0] = 0xdeadbeef
    let rs = b as Slice
    sort(rs)
}

export type Slice = [T]

export function (mutable s: Slice).swap(i: integer, j: integer) {
    let tmp = s[i]
    s[i] = s[j]
    s[j] = tmp
}

export interface Interface {
    function swap(i: integer, j: integer)
}

function sort(data: Interface) {
    data.swap(0, 4)
}
