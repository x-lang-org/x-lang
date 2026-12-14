// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to run out of registers on 8g.  Issue 868.

// X 0.0.1 — test/fixedbugs/bug288.x
module main

function main() {
    let mutable r: uint32 = 0
    let buf: [byte; 4] = ([byte; 4])::zero()
    let a = buf[0..<4]
    r = ((((((a[3] as uint32) << 8) | (a[2] as uint32)) << 8) | (a[1] as uint32)) << 8) | (a[0] as uint32)
    _ = r
}
