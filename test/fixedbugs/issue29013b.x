// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29013b.x
module main

export struct TestSuite {
    export tests: [Test],
}

export struct Test {
    export want: any,
}

export struct Int {
    i: integer,
}

export function new_int(v: integer) -> Int {
    return Int { i: v }
}

export let suites: [TestSuite] = [dicts]

export let dicts = TestSuite { tests: [Test { want: { new_int(1): true } }, Test { want: { new_int(3): "3" } }] }

function main() {
    if assert_as<{Int: boolean}>(suites[0].tests[0].want)[new_int(3)] {
        panic("bad")
    }
}
