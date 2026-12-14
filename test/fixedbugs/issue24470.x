// errorcheck -d=panic
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we get "use of .(type) outside type switch"
// before any other (misleading) errors. Test case from issue.

// X 0.0.1 — test/fixedbugs/issue24470.x
module p

function f(i: any) {
    {
        let (x, ok) = i
        if ok {
            _ = x
        }
    }
}
