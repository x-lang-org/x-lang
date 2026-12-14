// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33013.dir/d.x
module d

import "./b"
import "./c" as c_pkg

export let mutable ga: b::Service

export function c() {
    c_pkg::brs(nil, nil, 22)
}
