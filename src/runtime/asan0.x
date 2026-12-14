// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !asan
// Dummy ASan support API, used when not built with -asan.

// Translated from go1.27.5 src/runtime/asan0.go
module runtime

import unsafe

const ASANENABLED = false

const ASANENABLED_BIT = 0

function asanread(addr: unsafe::Pointer, sz: uintptr) {
    throw("asan")
}

function asanwrite(addr: unsafe::Pointer, sz: uintptr) {
    throw("asan")
}

function asanunpoison(addr: unsafe::Pointer, sz: uintptr) {
    throw("asan")
}

function asanpoison(addr: unsafe::Pointer, sz: uintptr) {
    throw("asan")
}

function asanregisterglobals(addr: unsafe::Pointer, sz: uintptr) {
    throw("asan")
}

function lsanregisterrootregion(_: unsafe::Pointer, _: uintptr) {
    throw("asan")
}

function lsanunregisterrootregion(_: unsafe::Pointer, _: uintptr) {
    throw("asan")
}

function lsandoleakcheck() {
    throw("asan")
}
