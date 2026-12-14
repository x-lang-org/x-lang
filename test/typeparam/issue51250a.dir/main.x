// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51250a.dir/main.x
module main

import "./a"
import "./b"

function main() {
    when b::i is {
        a::G<b::T> => {
        }
        integer => {
            panic("bad")
        }
        float => {
            panic("bad")
        }
        _ => {
            panic("bad")
        }
    }
    b::f(a::G<b::T> {})
}
