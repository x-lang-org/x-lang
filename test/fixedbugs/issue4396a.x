// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4396. Arrays of bytes are not required to be
// word aligned. 5g should use MOVB to load the address
// of s.g[0] for its nil check.
//
// This test _may_ fail on arm, but requires the host to 
// trap unaligned loads. This is generally done with
//
// echo "4" > /proc/cpu/alignment

// X 0.0.1 — test/fixedbugs/issue4396a.x
module main

let s = struct { a: uint16, b: uint16, c: uint16, d: uint16, e: uint16, f: [uint8; 4096], g: [uint8; 4096] } {}

function main() {
    s.g[0] = 1
}
