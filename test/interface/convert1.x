// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test static interface conversion of interface value nil.

// X 0.0.1 — test/interface/convert1.x
module main

export interface R {
    function r()
}

export interface RW {
    function r()
    function w()
}

let mutable e: any

let mutable r: R

let mutable rw: RW

function main() {
    r = r
    r = rw
    e = r
    e = rw
    rw = rw
}
