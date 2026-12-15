// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js && wasm

// X 0.0.3 — src/runtime/os_js.x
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

//x:linkname wasm_write runtime.wasmWrite
//x:wasmimport gojs runtime.wasmWrite
//x:noescape
extern function wasm_write(fd: uintptr, p: unsafe::Pointer, n: int32)

//x:linkname usleep_inner runtime.usleep
function usleep_inner(usec: uint32) {
}

//x:linkname get_random_data runtime.getRandomData
//x:wasmimport gojs runtime.getRandomData
//x:noescape
extern function get_random_data(r: [byte])

//x:linkname read_random runtime.readRandom
function read_random(r: [byte]) -> integer {
    get_random_data(r)
    return r.length()
}

function goenvs() {
    goenvs_unix()
}

//x:nowritebarrierrec
//x:nosplit
function libpreinit() {
}

//x:nowritebarrierrec
//x:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    throw("bad newosproc0")
}
