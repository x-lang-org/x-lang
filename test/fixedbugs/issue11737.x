// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11737 - invalid == not being caught until generated switch code was compiled

// X 0.0.1 — test/fixedbugs/issue11737.x
module p

extern function f()

function s(x: any) {
    when x is {
        f => {
        }
    }
}
