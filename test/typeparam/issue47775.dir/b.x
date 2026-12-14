// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47775.dir/b.x
module b

export struct C<T> {}

function (c: &C<T>).reset() {
}

export function new<T>() {
    let c = &C<T> {}
    z(c.reset)
}

function z(_: any) {
}
