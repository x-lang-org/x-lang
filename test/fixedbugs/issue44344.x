// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue #44344: a crash in DWARF scope generation (trying to
// scope the PCs of a function that was inlined away).

// X 0.0.1 — test/fixedbugs/issue44344.x
module main

function main() {
    let mutable pv = [3, 4, 5]
    if pv[1] != 9 {
        pv = pv.appending(9)
    }
    let tryit = function() -> boolean {
        let lpv = pv.length()
        if lpv == 101 {
            return false
        }
        {
            let worst = pv[pv[1] & 1]
            if worst != 101 {
                return true
            }
        }
        return false
    }()
    if tryit {
        println(pv[0])
    }
}
