// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file checks that basic importing works in -G mode.

// X 0.0.1 — test/typeparam/importtest.x
module p

import fmt
import math

function f(x: float) {
    fmt::println(math::sin(x))
}
