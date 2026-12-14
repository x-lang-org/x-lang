// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53600.x
module main

import math

function main() {
    f()
    g()
    h()
    j(math::MIN_INT64)
}

function f() {
    {
        let mutable i = math::MAX_INT64 as int64
        while i <= math::MAX_INT64 {
            if i < 0 {
                println("done")
                return
            }
            println(i, i < 0)
            i += 1
        }
    }
}

function g() {
    {
        let mutable i = (math::MAX_INT64 as int64) - 1
        while i <= math::MAX_INT64 {
            if i < 0 {
                println("done")
                return
            }
            println(i, i < 0)
            i += 1
        }
    }
}

function h() {
    {
        let mutable i = (math::MAX_INT64 as int64) - 2
        while i <= math::MAX_INT64 {
            if i < 0 {
                println("done")
                return
            }
            println(i, i < 0)
            i += 2
        }
    }
}

//x:noinline
function j(i: int64) {
    {
        let mutable j = math::MAX_INT64 as int64
        while j <= i - 1 {
            if j < 0 {
                break
            }
            println(j)
            j += 1
        }
    }
}
