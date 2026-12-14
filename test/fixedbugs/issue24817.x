// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check all ways to compare a non-constant string to the empty string.

// X 0.0.1 — test/fixedbugs/issue24817.x
module main

import fmt
import os

let s = "abc"

let e = ""

let mutable failed: boolean

function main() {
    want(true, "" < s, "\"\" < s")
    want(false, s < "", "s < \"\"")
    want(false, "" < e, "\"\" < e")
    want(false, e < "", "e < \"\"")
    want(true, "" <= s, "\"\" <= s")
    want(false, s <= "", "s <= \"\"")
    want(true, "" <= e, "\"\" <= e")
    want(true, e <= "", "e <= \"\"")
    want(false, "" > s, "\"\" > s")
    want(true, s > "", "s > \"\"")
    want(false, "" > e, "\"\" > e")
    want(false, e > "", "e > \"\"")
    want(false, "" >= s, "\"\" >= s")
    want(true, s >= "", "s >= \"\"")
    want(true, "" >= e, "\"\" >= e")
    want(true, e >= "", "e >= \"\"")
    want(false, "" == s, "\"\" == s")
    want(false, s == "", "s == \"\"")
    want(true, "" == e, "\"\" == e")
    want(true, e == "", "e == \"\"")
    want(true, "" != s, "\"\" != s")
    want(true, s != "", "s != \"\"")
    want(false, "" != e, "\"\" != e")
    want(false, e != "", "e != \"\"")
    if failed {
        os::exit(1)
    }
}

//x:noinline
function want(b: boolean, have: boolean, msg: string) {
    if b != have {
        fmt::println(msg)
        failed = true
    }
}
