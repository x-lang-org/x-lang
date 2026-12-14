// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48276b.x
module main

function main() {
    f<any>(nil)
}

function f<T>(x: T) {
    x
}
