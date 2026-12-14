// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug213.x
module main

function main() {
    let v: any = 0
    when v is {
        integer => {
        }
        _ => {
            panic("fell through")
        }
    }
}
