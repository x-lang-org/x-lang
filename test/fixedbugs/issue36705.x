// run fake-arg-to-force-use-of-go-run
//x:build cgo && !windows
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue36705.x
module main

import "C" as c
import os

function main() {
    os::setenv("FOO", "bar")
    let mutable s = c::go_string(c::getenv(c::c_string("FOO")))
    if s != "bar" {
        panic("bad setenv, environment variable only has value \"" + s + "\"")
    }
    os::unsetenv("FOO")
    s = c::go_string(c::getenv(c::c_string("FOO")))
    if s != "" {
        panic("bad unsetenv, environment variable still has value \"" + s + "\"")
    }
}
