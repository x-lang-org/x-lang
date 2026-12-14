// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/runtime/os_js.go
module runtime

import unsafe

extern function exit(code: int32)

function write1(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32 {
    if fd > 2 {
        throw("runtime.write to fd > 2 is unsupported")
    }
    wasm_write(fd, p, n)
    return n
}

//go:linkname wasm_write runtime.wasmWrite
//go:wasmimport gojs runtime.wasmWrite
//go:noescape
extern function wasm_write(fd: uintptr, p: unsafe::Pointer, n: int32)

function usleep(usec: uint32) {
}

//go:linkname get_random_data runtime.getRandomData
//go:wasmimport gojs runtime.getRandomData
//go:noescape
extern function get_random_data(r: [byte])

//go:linkname read_random runtime.readRandom
function read_random(r: [byte]) -> integer {
    get_random_data(r)
    return r.length()
}

function goenvs() {
    goenvs_unix()
}

//go:nowritebarrierrec
//go:nosplit
function libpreinit() {
}

//go:nowritebarrierrec
//go:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    throw("bad newosproc0")
}
