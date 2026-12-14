// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41247.x
module p

function f() -> [integer; 2] {
    return ([integer; 3]) { 0, 0, 0 }
}
