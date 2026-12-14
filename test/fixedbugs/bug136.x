// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug136.x
module main

function main() {
    label 'l:
    {
        let mutable i = 0
        while i < 10 {
            println(i)
            break 'l
            i += 1
        }
    }
    label 'l1:
    {
        {
            let mutable i = 0
            while i < 10 {
                println(i)
                break 'l1
                i += 1
            }
        }
    }
}
