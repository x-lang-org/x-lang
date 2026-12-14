// errorcheck
//x:build 386 || amd64p32 || arm
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2444

// X 0.0.1 — test/fixedbugs/bug385_32.x
module main

function main() {
    let arr: [integer; 1000200030] = ([integer; 1000200030])::zero()
    let arr_bkup = arr
    _ = arr_bkup
}
