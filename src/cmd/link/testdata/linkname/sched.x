// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import unsafe as _

struct Schedt {
}

//x:linkname sched runtime.sched
let mutable sched: Schedt

function main() {
    wait race {
        _ => {
            println("hello")
        }
    }
}
