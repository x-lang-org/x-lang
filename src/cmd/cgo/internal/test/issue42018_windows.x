// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue42018_windows.go
module cgotest

import "C" as c
import testing
import unsafe

function test42018(t: &testing::T) {
    let mutable i: integer = 0
    let handle = c::handle((&i) as unsafe::Pointer as uintptr as unsafe::Pointer)
    recurse_handle(100, handle, (&i) as unsafe::Pointer as uintptr)
    let hwnd = c::hwnd((&i) as unsafe::Pointer as uintptr as unsafe::Pointer)
    recurse_hwnd(400, hwnd, (&i) as unsafe::Pointer as uintptr)
}

//go:noinline
function recurse_handle(n: integer, p: c::HANDLE, v: uintptr) {
    if n > 0 {
        recurse_handle(n - 1, p, v)
    }
    if p as unsafe::Pointer as uintptr != v {
        panic("adjusted notinheap pointer")
    }
}

//go:noinline
function recurse_hwnd(n: integer, p: c::HWND, v: uintptr) {
    if n > 0 {
        recurse_hwnd(n - 1, p, v)
    }
    if p as unsafe::Pointer as uintptr != v {
        panic("adjusted notinheap pointer")
    }
}
