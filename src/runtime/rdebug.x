// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/rdebug.go
module runtime

import unsafe as _

//go:linkname set_max_stack runtime/debug.setMaxStack
function set_max_stack(in: integer) -> integer {
    let mutable out: integer = 0
    out = maxstacksize as integer
    maxstacksize = in as uintptr
    return out
}

//go:linkname set_panic_on_fault runtime/debug.setPanicOnFault
function set_panic_on_fault(new: boolean) -> boolean {
    let mutable old: boolean = false
    let mutable gp = getg()
    old = gp.paniconfault
    gp.paniconfault = new
    return old
}
