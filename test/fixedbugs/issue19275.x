// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19275.x
module main

import fmt

export struct PI {
    export enabled: boolean,
}

export struct SI {
    export m: {string: &PI},
}

//x:noinline
function (s: &SI).test(name: string) -> (&integer, Error) {
    let mutable n = &integer::zero()
    *n = 99
    {
        let err = add_update(n, s.m[name].enabled, "enabled")
        if err != nil {
            return (nil, fmt::errorf(" error adding update for enable flag %t : %s", s.m[name].enabled, err))
        }
    }
    return (n, nil)
}

//x:noinline
function add_update(n: &integer, in: any, s: [string]...) -> Error {
    if *n != 99 {
        println("FAIL, *n should be 99, not", *n)
    }
    return nil
}

function main1() {
    let mutable s = &SI { m: ({string: &PI})::new() }
    s.m["dog"] = &PI {}
    s.test("dog")
}

//x:noinline
function g(b: &byte, i: any) -> Error {
    if *b != 17 {
        println("FAIL, *b should be 17, not", *b)
    }
    return nil
}

//x:noinline
function f(x: &byte, m: {string: &boolean}) {
    {
        let err = g(x, *m["hello"])
        if err != nil {
            return
        }
    }
}

function main2() {
    let mutable m = ({string: &boolean})::new()
    let mutable x = false
    m["hello"] = &x
    let mutable b = 17 as byte
    f(&b, m)
}

function main() {
    main2()
    main1()
}
