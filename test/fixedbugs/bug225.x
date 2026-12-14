// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug225.x
module main

function main() {
    let c = Channel<boolean>::new(1)
    wait race {
        _ = c.receive() => {
            panic("BUG: recv should not")
        }
        _ => {
        }
    }
    c.send(true)
    wait race {
        _ = c.receive() => {
        }
        _ => {
            panic("BUG: recv should")
        }
    }
}
