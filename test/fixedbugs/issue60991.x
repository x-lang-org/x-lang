// build
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue60991.x
module p

import math

function f() {
    _ = min(0.1, 0.2, math::sqrt(1))
}
