// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !msan
// Dummy MSan support API, used when not built with -msan.

// X 0.0.1 — src/runtime/msan0.x
module runtime

import unsafe

const MSANENABLED = false

function msanread(addr: unsafe::Pointer, sz: uintptr) {
    throw("msan")
}

function msanwrite(addr: unsafe::Pointer, sz: uintptr) {
    throw("msan")
}

function msanmalloc(addr: unsafe::Pointer, sz: uintptr) {
    throw("msan")
}

function msanfree(addr: unsafe::Pointer, sz: uintptr) {
    throw("msan")
}

function msanmove(dst: unsafe::Pointer, src: unsafe::Pointer, sz: uintptr) {
    throw("msan")
}
