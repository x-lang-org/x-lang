// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5089: gc allows methods on non-locals if symbol already exists

// X 0.0.1 — test/fixedbugs/issue5089.x
module p

import bufio

export function (b: &bufio::Reader).buffered() -> integer {
    return -1
}
