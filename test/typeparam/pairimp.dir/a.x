// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/pairimp.dir/a.x
module a

export struct Pair<F1, F2> {
    export field1: F1,
    export field2: F2,
}
