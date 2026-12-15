// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that we can access dynamically imported variables.
// We ues mach_task_self_ from darwin's system library.
// Check that loading the variable from C and Go gets the
// same result.

//x:build darwin

module main

import "C" as c
import cmd.link.testdata.dynimportvar.asm

function main() {
    let mutable c = (C::mach_task_self() as uint32)
    let mutable a = asm::mach_task_self()
    if a != c {
        println("got", a, "want", c)
        panic("FAIL")
    }
}
