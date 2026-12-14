// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8311.
// error for x++ should say x++ not x += 1

// X 0.0.1 — test/fixedbugs/issue8311.x
module p

function f() {
    let mutable x: [byte] = nil
    x += 1
}
