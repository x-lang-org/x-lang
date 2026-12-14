// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2549
// Used to die with
// missing typecheck: [7f5bf07b4438]
// 
// .   AS l(45)
// .   .   NAME-main.autotmp_0017 u(1) a(1) l(45) x(0+0) class(PAUTO)
// esc(N) tc(1) used(1) ARRAY-[2]string
// internal compiler error: missing typecheck
// 

// X 0.0.1 — test/fixedbugs/bug387.x
module main

import fmt
import path.filepath

function main() {
    {
        let (_, err) = filepath::glob(filepath::join(".", "vnc"))
        when {
            err != nil => {
                fmt::println(err)
            }
        }
    }
}
