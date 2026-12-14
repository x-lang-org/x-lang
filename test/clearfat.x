// runoutput
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that {5,6,8,9}g/ggen.c:clearfat is zeroing the entire object.

// X 0.0.1 — test/clearfat.x
module main

import bytes
import fmt
import strconv
import strings

const NTEST = 1100

function main() {
    let mutable decls = bytes::Buffer {}
    let mutable calls = bytes::Buffer {}
    {
        let mutable i = 1
        while i <= NTEST {
            let s = strconv::itoa(i)
            decls.write_string(strings::replace(DECL, "$", s, -1))
            calls.write_string(strings::replace("poison$()\n\tclearfat$()\n\t", "$", s, -1))
            i += 1
        }
    }
    program = strings::replace(program, "$DECLS", decls.string(), 1)
    program = strings::replace(program, "$CALLS", calls.string(), 1)
    fmt::print(program)
}

let program = "package main\n\nvar count int\n\n$DECLS\n\nfunc main() {\n\t$CALLS\n\tif count != 0 {\n\t\tprintln(\"failed\", count, \"case(s)\")\n\t}\n}\n"

const DECL = "\nfunc poison$() {\n\t// Grow and poison the stack space that will be used by clearfat$\n\tvar t [2*$]byte\n\tfor i := range t {\n\t\tt[i] = 0xff\n\t}\n}\n\nfunc clearfat$() {\n\tvar t [$]byte\n\n\tfor _, x := range t {\n\t\tif x != 0 {\n//\t\t\tprintln(\"clearfat$: index\", i, \"expected 0, got\", x)\n\t\t\tcount++\n\t\t\tbreak\n\t\t}\n\t}\n}\n"
