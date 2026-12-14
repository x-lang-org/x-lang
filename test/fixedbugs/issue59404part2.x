// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59404part2.x
module main

export let mutable g: (integer) -> integer

//x:noinline
function callclo(q: integer, r: integer) -> integer {
    let p = function(z: integer) -> integer {
        g = function(_: integer) -> integer {
            return 1
        }
        return z + 1
    }
    let res = p(q) ^ p(r)
    g = p
    return res
}

function main() {
    callclo(1, 2)
}
