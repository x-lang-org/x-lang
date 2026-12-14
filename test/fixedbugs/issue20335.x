// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20335: don't reorder loads with stores.
// This test should fail on the ssacheck builder
// without the fix in the CL that added this file.
// TODO: check the generated assembly?

// X 0.0.1 — test/fixedbugs/issue20335.x
module a

import sync.atomic

function f(p: &int32, q: &int32) -> boolean {
    let x = *q
    return atomic::add_int32(p, 1) == x
}
