// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50437.dir/b.x
module b

import "./a"

function f() {
    a::marshal(({integer: integer})::new())
}
