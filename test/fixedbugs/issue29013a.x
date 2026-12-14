// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29013a.x
module main

export struct TestSuite {
    export tests: [integer],
}

export let suites: [TestSuite] = [dicts]

export let dicts = TestSuite { tests: [0] }

function main() {
    if &dicts.tests[0] != &suites[0].tests[0] {
        panic("bad")
    }
}
