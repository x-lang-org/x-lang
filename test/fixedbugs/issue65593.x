// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue65593.x
module p

const RUN = false

function f() {
    if not RUN {
        return
    }
    let messages = Channel<struct {}>::new(1)
    label 'main:
    for _ in messages {
        break 'main
    }
}
