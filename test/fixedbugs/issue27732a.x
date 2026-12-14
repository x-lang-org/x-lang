// errorcheck -0 -m -l -smallframes
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This checks that the -smallframes flag forces a large variable to heap.

// X 0.0.1 — test/fixedbugs/issue27732a.x
module main

const BUFFER_LEN = 200000

type Kbyte = [byte]

type CircularBuffer = [Kbyte; BUFFER_LEN]

let mutable sink: byte

function main() {
    let c: CircularBuffer = CircularBuffer::zero()
    sink = c[0][0]
}
