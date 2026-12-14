// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 21887: println(^uint(0)) fails to compile

// X 0.0.1 — test/fixedbugs/issue21887.x
module main

import strconv

function main() {
    if strconv::INT_SIZE == 32 {
        println(~(0 as uint))
    } else {
        println(~(0 as uint32))
    }
    if strconv::INT_SIZE == 64 {
        println(~(0 as uint))
    } else {
        println(~(0 as uint64))
    }
}
