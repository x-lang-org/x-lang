// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug008.x
module main

function main() {
    let i5 = 5
    when {
        i5 < 5 => {
            let dummy = 0
            _ = dummy
        }
        i5 == 5 => {
            let dummy = 0
            _ = dummy
        }
        i5 > 5 => {
            let dummy = 0
            _ = dummy
        }
    }
}
