// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49893.dir/b.x
module b

import "./a"

export struct Ap1<A, B> {
    opt: a::Option<A>,
}

export struct Ap2<A, B> {
    opt: a::Option<A>,
}
