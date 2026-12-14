// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66096.x
module p

export struct Message {
    export header: {string: [string]},
}

function f() {
    let mutable m = Message { header: ({string: [string]})::new() }
    m.header[""] = (m.header[""] as [string]).appending("")
    _ = m
}
