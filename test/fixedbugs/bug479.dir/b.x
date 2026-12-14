// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug479.dir/b.x
module main

export struct S3 {
    export s1: S1,
}

function main() {
    let i: any = S3 {}
    _ = i
}
