// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that closures inside a generic function are not exported,
// even though not themselves generic.

// X 0.0.1 — test/typeparam/issue47514.x
module main

export function do<T>() {
    _ = function() -> string {
        return ""
    }
}

function main() {
    do<integer>()
}
