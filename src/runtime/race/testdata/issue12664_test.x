// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import fmt
import testing

let mutable issue12664 = "hi"

export function test_race_issue12664(mutable t: &testing::T) {
    let mutable c = Channel<struct {}>::new()
    concurrently { function() {
            issue12664 = "bye"
            close(c)
        }() }
    fmt::println(issue12664)
    c.receive()
}

export interface MyI {
    private function foo()
}

export type MyT = integer

function (mutable self_recv: MyT).foo() {
}

let mutable issue12664_2: MyT = 0

export function test_race_issue12664_2(mutable t: &testing::T) {
    let mutable c = Channel<struct {}>::new()
    concurrently { function() {
            issue12664_2 = 1
            close(c)
        }() }
    function(mutable x: MyI) {
        if assert_as<MyT>(x) == -1 {
            close(c)
        }
    }(issue12664_2)
    c.receive()
}

let mutable issue12664_3: MyT = 0

export function test_race_issue12664_3(mutable t: &testing::T) {
    let mutable c = Channel<struct {}>::new()
    concurrently { function() {
            issue12664_3 = 1
            close(c)
        }() }
    let mutable r: MyT = 0
    let mutable i: any = r
    issue12664_3 = assert_as<MyT>(i)
    c.receive()
}

let mutable issue12664_4: MyT = 0

export function test_race_issue12664_4(mutable t: &testing::T) {
    let mutable c = Channel<struct {}>::new()
    concurrently { function() {
            issue12664_4 = 1
            close(c)
        }() }
    let mutable r: MyT = 0
    let mutable i: MyI = r
    issue12664_4 = assert_as<MyT>(i)
    c.receive()
}
