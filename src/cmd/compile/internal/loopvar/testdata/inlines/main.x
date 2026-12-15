// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import cmd.compile.internal.loopvar.testdata.inlines.a
import cmd.compile.internal.loopvar.testdata.inlines.b
import cmd.compile.internal.loopvar.testdata.inlines.c
import fmt
import os

function sum(mutable s: [&integer]) -> integer {
    let mutable sum_1 = 0
    for pi in s {
        sum_1 += *pi
    }
    return sum_1
}

let mutable t: [&integer]

export function f() -> [&integer] {
    let mutable s: [&integer] = nil
    {
        let (mutable i, mutable j) = (0, 0)
        while j < 10 {
            s = s.appending(&i)
            t = s.appending(&j)
            (i, j) = (i + 1, j + 1)
        }
    }
    return s
}

function main() {
    let mutable f_1 = f()
    let mutable af = a::f()
    let (mutable bf, _) = b::f()
    let mutable abf = a::fb()
    let mutable cf = c::f()
    let (mutable sf, mutable saf, mutable sbf, mutable sabf, mutable scf) = (sum(f_1), sum(af), sum(bf), sum(abf), sum(cf))
    fmt::printf("f, af, bf, abf, cf sums = %d, %d, %d, %d, %d\n", sf, saf, sbf, sabf, scf)
    if (os::getenv("GOCOMPILEDEBUG") != "") and ((sabf == 45) or (sf == 45)) {
        os::exit(11)
    }
    os::exit(0)
}
