// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31252.dir/c.x
module c

import "./a"
import "./b"

export type HandlerFunc = (&string) -> unit

export function router_init() {
    let home_index = &a::IndexController {}
    get("/home/index/index", home_index.index)
    let admin_index = &b::IndexController {}
    get("/admin/index/index", admin_index.index)
    return
}

export function get(path: string, handlers: [HandlerFunc]...) {
    return
}
