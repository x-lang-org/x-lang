// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 7690 - Stack and other routines did not back up initial PC
// into CALL instruction, instead reporting line number of next instruction,
// which might be on a different line.

// X 0.0.1 — test/fixedbugs/issue7690.x
module main

import bytes
import regexp
import runtime
import strconv

function main() {
    let mutable buf1 = ([byte])::with_length(1000)
    let mutable buf2 = ([byte])::with_length(1000)
    runtime::stack(buf1, false)
    let n = runtime::stack(buf2, false)
    buf1 = buf1[..<bytes::index_byte(buf1, 0)]
    buf2 = buf2[..<n]
    let mutable re = regexp::must_compile("(?m)^main\\.main\\(\\)\\n.*/issue7690.go:([0-9]+)")
    let m1 = re.find_string_submatch(buf1 as string)
    if m1 == nil {
        println("BUG: cannot find main.main in first trace")
        return
    }
    let m2 = re.find_string_submatch(buf2 as string)
    if m2 == nil {
        println("BUG: cannot find main.main in second trace")
        return
    }
    let (n1, _) = strconv::atoi(m1[1])
    let (n2, _) = strconv::atoi(m2[1])
    if n1 + 1 != n2 {
        println("BUG: expect runtime.Stack on back to back lines, have", n1, n2)
        println(buf1 as string)
        println(buf2 as string)
    }
}
