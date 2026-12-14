// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/990

// X 0.0.1 — test/fixedbugs/bug301.x
module main

function main() {
    defer function() {
        if recover() != nil {
            panic("non-nil recover")
        }
    }()
    panic(nil)
}
