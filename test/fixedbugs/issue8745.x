// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that the error says s[2] is a byte, not a uint8.

// X 0.0.1 — test/fixedbugs/issue8745.x
module p

function f(s: string) {
    s[2]
}
