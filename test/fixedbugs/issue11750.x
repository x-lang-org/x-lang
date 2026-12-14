// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11750: mkdotargslice: typecheck failed

// X 0.0.1 — test/fixedbugs/issue11750.x
module main

function main() {
    let fn = function(names: string) {
    }
    function(names: [string]...) {
        for name in names {
            fn(name)
        }
    }("one", "two")
}
