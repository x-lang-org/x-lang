// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import prog.dep

//x:noinline
function fifth() {
    println("hubba")
}

//x:noinline
function sixth() {
    println("wha?")
}

function main() {
    println(dep::dep1())
    if os::args.length() > 1 {
        fifth()
    } else {
        sixth()
    }
}
