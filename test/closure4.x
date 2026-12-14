// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that calling a nil func causes a proper panic.

// X 0.0.1 — test/closure4.x
module main

function main() {
    defer function() {
        let err = recover()
        if err == nil {
            panic("panic expected")
        }
    }()
    let f: () -> unit = nil
    f()
}
