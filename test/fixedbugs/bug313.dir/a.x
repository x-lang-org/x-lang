// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug313.dir/a.x
module main

import fmt

function a() {
    fmt::does_not_exist()
}
