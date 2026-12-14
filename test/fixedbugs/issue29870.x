// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we can compile "_" functions without crashing.

// X 0.0.1 — test/fixedbugs/issue29870.x
module main

import log

function _() {
    log::println("%2F")
}
