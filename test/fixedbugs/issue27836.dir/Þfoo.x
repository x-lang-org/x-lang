// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27836.dir/Þfoo.x
module Þfoo

export let þbar_v: integer = 101

export function þbar(x: integer) -> integer {
    defer function() {
        þbar_v += 3
    }()
    return þblix(x)
}

export function þblix(x: integer) -> integer {
    defer function() {
        þbar_v += 9
    }()
    return þbar_v + x
}
