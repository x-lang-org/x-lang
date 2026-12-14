// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue67190.x
module main

function main() {
    let ch1 = Channel<struct {}>::new()
    let ch2: Channel<struct {}> = ch1
    when ch1 is {
        ch2 => {
        }
        _ => {
            panic("bad narrow case")
        }
    }
    when ch2 is {
        ch1 => {
        }
        _ => {
            panic("bad narrow switch")
        }
    }
}
