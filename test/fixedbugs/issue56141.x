// compile -d=libfuzzer
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56141.x
module p

function f(x: integer, y: integer) {
    _ = x > y
    _ = y > x
}
