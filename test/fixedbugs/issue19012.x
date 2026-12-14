// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19012: if we have any unknown type at a call site,
// we must ensure that we return to the user a suppressed
// error message saying instead of including <T> in
// the message.

// X 0.0.1 — test/fixedbugs/issue19012.x
module main

function f(x: integer, y: uint) {
    if true {
        return "a" > 10
    }
    return ("gopher" == true, 10)
}

function main() {
    f(2, 3 < "x", 10)
    f(10, 10, "a")
}
