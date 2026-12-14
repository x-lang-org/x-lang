// runoutput
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3866
// runtime.equal failed to take padding between arguments and
// return values into account, so in certain cases gc-generated
// code will read a random bool from the stack as the result of
// the comparison.
// This program generates a lot of equality tests and hopes to
// catch this.
// NOTE: this program assumes comparing instance of T and T's
// underlying []byte will make gc emit calls to runtime.equal,
// and if gc optimizes this case, then the test will no longer
// be correct (in the sense that it no longer tests runtime.equal).

// X 0.0.1 — test/fixedbugs/bug449.x
module main

import bytes
import fmt
import strconv
import strings

const NTEST = 1024

function main() {
    let mutable decls = bytes::Buffer {}
    let mutable calls = bytes::Buffer {}
    {
        let mutable i = 1
        while i <= NTEST {
            let s = strconv::itoa(i)
            decls.write_string(strings::replace(DECL, "$", s, -1))
            calls.write_string(strings::replace("call(test$)\n\t", "$", s, -1))
            i += 1
        }
    }
    program = strings::replace(program, "$DECLS", decls.string(), 1)
    program = strings::replace(program, "$CALLS", calls.string(), 1)
    fmt::print(program)
}

let program = "package main\n\nvar count int\n\nfunc call(f func() bool) {\n\tif f() {\n\t\tcount++\n\t}\n}\n\n$DECLS\n\nfunc main() {\n\t$CALLS\n\tif count != 0 {\n\t\tprintln(\"failed\", count, \"case(s)\")\n\t}\n}\n"

const DECL = "\ntype T$ [$]uint8\nfunc test$() bool {\n\tv := T${1}\n\treturn v == [$]uint8{2} || v != [$]uint8{1}\n}"
