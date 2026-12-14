// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 16804: internal error for math.Sqrt as statement
//              rather than expression

// X 0.0.1 — test/fixedbugs/issue16804.x
module main

import math

function sqrt() {
    math::sqrt(2.0)
}
