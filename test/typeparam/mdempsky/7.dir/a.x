// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/7.dir/a.x
module a

export interface I<T> {
    function m() -> T
}

export let mutable x: I<integer>
