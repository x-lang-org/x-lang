// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build msan

// Translated from go1.27.5 src/runtime/msan.go
module runtime

import unsafe

export function m_san_read(addr: unsafe::Pointer, len: integer) {
    msanread(addr, len as uintptr)
}

export function m_san_write(addr: unsafe::Pointer, len: integer) {
    msanwrite(addr, len as uintptr)
}

// Private interface for the runtime.
const MSANENABLED = true

// If we are running on the system stack, the C program may have
// marked part of that stack as uninitialized. We don't instrument
// the runtime, but operations like a slice copy can call msanread
// anyhow for values on the stack. Just ignore msanread when running
// on the system stack. The other msan functions are fine.
//go:linkname msanread
//go:nosplit
function msanread(addr: unsafe::Pointer, sz: uintptr) {
    let gp = getg()
    if gp == nil or gp.m == nil or gp == gp.m.g0 or gp == gp.m.gsignal {
        return
    }
    domsanread(addr, sz)
}

//go:noescape
extern function domsanread(addr: unsafe::Pointer, sz: uintptr)

//go:linkname msanwrite
//go:noescape
extern function msanwrite(addr: unsafe::Pointer, sz: uintptr)

//go:linkname msanmalloc
//go:noescape
extern function msanmalloc(addr: unsafe::Pointer, sz: uintptr)

//go:linkname msanfree
//go:noescape
extern function msanfree(addr: unsafe::Pointer, sz: uintptr)

//go:linkname msanmove
//go:noescape
extern function msanmove(dst: unsafe::Pointer, src: unsafe::Pointer, sz: uintptr)
