// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8047.  Stack copier shouldn't crash if there
// is a nil defer.

// X 0.0.1 — test/fixedbugs/issue8047.x
module main

function stackit(n: integer) {
    if n == 0 {
        return
    }
    stackit(n - 1)
}

function main() {
    defer function() {
        let err = recover()
        if err == nil {
            panic("defer of nil func didn't panic")
        }
    }()
    defer (nil as () -> unit)()
    stackit(1000)
}
