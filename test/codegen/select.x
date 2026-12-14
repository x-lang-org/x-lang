// asmcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/select.x
module codegen

function f() {
    let ch1 = Channel<integer>::new()
    let ch2 = Channel<integer>::new()
    loop {
        wait race {
            ch1.receive() => {
            }
            ch2.receive() => {
            }
            _ => {
            }
        }
    }
}
