// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/3.dir/b.x
module b

import "./a"

function g() {
    a::f(Channel<integer>::new())
}
