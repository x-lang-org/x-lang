// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48185a.dir/p_test.x
module main

import "./p"

function main() {
    _ = p::marshal_func_v1<integer>(function(_: integer) -> ([byte], Error) {
        return (nil, nil)
    })
}
