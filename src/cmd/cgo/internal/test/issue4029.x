// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !static && !(darwin && internal)
// Excluded in darwin internal linking PIE (which is the default) mode,
// as dynamic export is not supported.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue4029.go
module cgotest

import "C" as c
import testing
import unsafe

let mutable callbacks: integer = 0

//export IMPIsOpaque
export function imp_is_opaque() {
    callbacks += 1
}

//export IMPInitWithFrame
export function imp_init_with_frame() {
    callbacks += 1
}

//export IMPDrawRect
export function imp_draw_rect() {
    callbacks += 1
}

//export IMPWindowResize
export function imp_window_resize() {
    callbacks += 1
}

function test4029(mutable t: &testing::T) {
    load_thy_self(t, "IMPWindowResize")
    load_thy_self(t, "IMPDrawRect")
    load_thy_self(t, "IMPInitWithFrame")
    load_thy_self(t, "IMPIsOpaque")
    if callbacks != 4 {
        t.common.errorf("got %d callbacks, expected 4", callbacks)
    }
}

function load_thy_self(mutable t: &testing::T, symbol: string) {
    let this_process = c::dlopen4029(nil, c::rtld_now)
    if this_process == 0 {
        t.common.error("dlopen:", c::go_string(c::dlerror()))
        return
    }
    defer c::dlclose4029(this_process)
    let sym_c_str = c::c_string(symbol)
    defer c::free(sym_c_str as unsafe::Pointer)
    let symbol_address = c::dlsym4029(this_process, sym_c_str)
    if symbol_address == 0 {
        t.common.error("dlsym:", c::go_string(c::dlerror()))
        return
    }
    t.common.log(symbol, symbol_address)
    c::call4029(symbol_address)
}
