// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5125.dir/bug.x
module bug

export interface Node {
    function eval(s: &Scene)
}

struct Plug {
    node: Node,
}

export struct Scene {
    changed: {Plug: boolean},
}
