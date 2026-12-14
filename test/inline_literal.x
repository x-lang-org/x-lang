// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/inline_literal.x
module main

import log
import reflect
import runtime

function hello() -> string {
    return "Hello World"
}

function foo() -> string {
    let x = hello()
    let y = hello()
    return x + y
}

function bar() -> string {
    let x = hello()
    return x
}

// func_pc returns the PC for the func value f.
function func_pc(f: any) -> uintptr {
    return reflect::value_of(f).pointer()
}

// Test for issue #15453. Previously, line 26 would appear in foo().
function main() {
    let mutable pc = func_pc(foo)
    let mutable f = runtime::func_for_pc(pc)
    while runtime::func_for_pc(pc) == f {
        let (file, line) = f.file_line(pc)
        if line == 0 {
            pc += 1
            continue
        }
        if line != 16 and not (line >= 19 and line <= 22) {
            log::fatalf("unexpected line at PC=%d: %s:%d\n", pc, file, line)
        }
        pc += 1
    }
}
