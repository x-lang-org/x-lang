// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Crashes 6g, 8g
// https://golang.org/issue/238

// X 0.0.1 — test/fixedbugs/bug218.x
module main

function main() {
    let bar = Channel<boolean>::new()
    wait race {
        _ = bar.receive() => {
            return
        }
    }
}
