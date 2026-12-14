// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !msan
// Dummy MSan support API, used when not built with -msan.

// Translated from go1.27.5 src/runtime/msan0.go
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
