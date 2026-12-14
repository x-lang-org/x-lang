// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47892b.dir/main.x
module main

import "./a"

export struct S<Idx> {
    export a: string,
    export b: Idx,
}

export struct O<Idx> {
    export a: integer,
    export b: a::I<Idx>,
}
