// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6402: spurious 'use of untyped nil' error

// X 0.0.1 — test/fixedbugs/issue6402.x
module p

function f() -> uintptr {
    return nil
}
