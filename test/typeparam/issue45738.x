// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue45738.x
module main

//x:noinline
function f<T>() {
    let x = 5
    let g = function() -> integer {
        return x
    }
    g()
}

function main() {
    f<integer>()
}
