// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31637.dir/a.x
module a

struct DO {
    x: integer,
}

export struct EDO {}

export function (EDO).apply(_: &DO) {
}

export let mutable x: EDO
