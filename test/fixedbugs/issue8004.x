// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8004.x
module main

import reflect
import runtime
import unsafe

function main() {
    test1()
    test2()
}

function test1() {
    let mutable all: [any] = nil
    {
        let mutable i = 0
        while i < 100 {
            let mutable p = &([integer])::zero()
            *p = (*p).appending_all([1, 2, 3, 4])
            let h = p as unsafe::Pointer as &reflect::SliceHeader
            all = all.appending_all([h, p])
            i += 1
        }
    }
    runtime::gc()
    {
        let mutable i = 0
        while i < 100 {
            let p = *assert_as<&[integer]>(all[2 * i + 1])
            if p[0] != 1 or p[1] != 2 or p[2] != 3 or p[3] != 4 {
                println("BUG test1: bad slice at index", i, p[0], p[1], p[2], p[3])
                return
            }
            i += 1
        }
    }
}

export struct T {
    export h: &reflect::SliceHeader,
    export p: &[integer],
}

function test2() {
    let mutable all: [T] = nil
    {
        let mutable i = 0
        while i < 100 {
            let mutable p = &([integer])::zero()
            *p = (*p).appending_all([1, 2, 3, 4])
            let h = p as unsafe::Pointer as &reflect::SliceHeader
            all = all.appending_all([T { h: h }, T { p: p }])
            i += 1
        }
    }
    runtime::gc()
    {
        let mutable i = 0
        while i < 100 {
            let p = *all[2 * i + 1].p
            if p[0] != 1 or p[1] != 2 or p[2] != 3 or p[3] != 4 {
                println("BUG test2: bad slice at index", i, p[0], p[1], p[2], p[3])
                return
            }
            i += 1
        }
    }
}
