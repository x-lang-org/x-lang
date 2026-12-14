// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue63332.x
module codegen

function issue63332(c: Channel<integer>) {
    let mutable x = 0
    x += 2
    c.send(x)
}
