// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/internal/runtime/cxbench/funcs.x
module cxbench

import "C" as c
import unsafe as _

//x:linkname empty_c internal/runtime/cxbench.EmptyC
export function empty_c() {
    c::empty()
}

//x:linkname callback_c internal/runtime/cxbench.CallbackC
export function callback_c() {
    c::callback()
}

//export go_empty_callback
function go_empty_callback() {
}

//x:linkname empty internal/runtime/cxbench.Empty
//x:noinline
export function empty() {
}
