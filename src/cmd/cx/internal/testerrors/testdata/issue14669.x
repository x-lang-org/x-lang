// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 14669: test that fails when build with CX_CFLAGS selecting
// optimization.

module p

import "C" as c

export function f() {
    _ = C::S { c: C::E }
}
