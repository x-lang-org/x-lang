// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

extern function undefined()

function defined1() -> integer {
    undefined()
    undefined()
    return 0
}

function defined2() {
    undefined()
    undefined()
}

function init() {
    _ = defined1()
    defined2()
}
