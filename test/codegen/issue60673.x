// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue60673.x
module codegen

//x:noinline
function f(x: int32) {
}

function g(p: &int32) {
    let x = *p
    f(x)
}
