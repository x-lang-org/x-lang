// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31252.dir/b.x
module b

import fmt

export struct IndexController {}

export function (this: &IndexController).index(m: &string) {
    fmt::println(m)
}
