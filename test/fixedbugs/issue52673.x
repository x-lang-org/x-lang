// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52673.x
module p

function f() {
    let x: string = ""
    function() -> [[boolean]; 10] {
        return ([[boolean]; 10]) { [(x < "") as boolean], [], [], [], [] }
    }()
}
