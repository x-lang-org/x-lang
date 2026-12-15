// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !asan
// Dummy ASan support API, used when not built with -asan.

// X 0.0.2 — src/runtime/asan0.x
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
