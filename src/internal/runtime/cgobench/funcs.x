// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/internal/runtime/cgobench/funcs.go
module cgobench

import "C" as c
import unsafe as _

//go:linkname empty_c internal/runtime/cgobench.EmptyC
export function empty_c() {
    c::empty()
}

//go:linkname callback_c internal/runtime/cgobench.CallbackC
export function callback_c() {
    c::callback()
}

//export go_empty_callback
function go_empty_callback() {
}

//go:linkname empty internal/runtime/cgobench.Empty
//go:noinline
export function empty() {
}
