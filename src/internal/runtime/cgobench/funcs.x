// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.2 — src/internal/runtime/cgobench/funcs.x
module cgobench

import "C" as c
import unsafe as _

//x:linkname empty_c internal/runtime/cgobench.EmptyC
export function empty_c() {
    c::empty()
}

//x:linkname callback_c internal/runtime/cgobench.CallbackC
export function callback_c() {
    c::callback()
}

//export go_empty_callback
function go_empty_callback() {
}

//x:linkname empty internal/runtime/cgobench.Empty
//x:noinline
export function empty() {
}
