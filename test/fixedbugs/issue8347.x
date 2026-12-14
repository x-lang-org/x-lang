// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8347.x
module main

function main() {
    let c = Channel<boolean>::new(1)
    let mutable ok = true
    {
        let mutable i = 0
        while i < 12 {
            wait race {
                (_, ok) = c.receive() => {
                    if i < 10 and not ok {
                        panic("BUG")
                    }
                }
                _ => {
                }
            }
            if i < 10 and not ok {
                panic("BUG")
            }
            if i >= 10 and ok {
                c.close()
            }
            i += 1
        }
    }
}
