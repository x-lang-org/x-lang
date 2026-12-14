// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue51839.x
module main

function main() {
    test_recover()
}

function test_recover() {
    if false {
        function() {
            defer function() {
                _ = recover()
            }()
        }()
    }
}
