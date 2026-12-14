// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8074.
// was "cannot take the address of 1"

// X 0.0.1 — test/fixedbugs/issue8074.x
module main

function main() {
    let a = ([byte])::with_length(10)
    let m = ({float: [byte]})::new()
    concurrently { a.copy_from(m[1.0]) }
}
