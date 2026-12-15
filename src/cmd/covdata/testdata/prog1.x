// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import prog.dep

//x:noinline
function first() {
    println("whee")
}

//x:noinline
function second() {
    println("oy")
}

//x:noinline
function third(mutable x: integer) -> integer {
    if x != 0 {
        return 42
    }
    println("blarg")
    return 0
}

//x:noinline
function fourth() -> integer {
    return 99
}

function main() {
    println(dep::dep1())
    dep::p_dep(2)
    if os::args.length() > 1 {
        second()
        third(1)
    } else if os::args.length() > 2 {
        fourth()
    } else {
        first()
        third(0)
    }
}
