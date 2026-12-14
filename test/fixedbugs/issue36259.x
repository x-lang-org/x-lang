// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue36259.x
module main

function rotate(s: [integer], mutable m: integer) {
    let l = s.length()
    m = m % l
    let buf = ([integer])::with_length(m)
    buf.copy_from(s)
    s.copy_from(s[m..])
    s[l - m..].copy_from(buf)
}

function main() {
    let a0 = ([integer; 5]) { 1, 2, 3, 4, 5 }
    println(a0[0])
    rotate(a0[..], 1)
    println(a0[0])
    rotate(a0[..], -3)
    println(a0[0])
}
