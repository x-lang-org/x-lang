// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Mention of field with large offset in struct literal causes crash

// X 0.0.1 — test/fixedbugs/issue14405.x
module p

export struct T {
    export slice: [[integer]; 1 << 20],
    export ptr: &integer,
}

export function new(p: &integer) -> &T {
    return &T { ptr: p }
}
