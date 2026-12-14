// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8060.dir/b.x
module b

import "./a"

export let x = a::a

function b() {
    _ = ([[float; 1]; 3])::zero()
}
