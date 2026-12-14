// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68322.x
module main

import math

let do_not_fold = 18446744073709549568.0

function main() {
    if math::trunc(do_not_fold) != do_not_fold {
        panic("big (over 2**63-1) math.Trunc is incorrect")
    }
}
