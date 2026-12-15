// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/rdebug.x
module runtime

import unsafe as _

//x:linkname set_max_stack runtime/debug.setMaxStack
function set_max_stack(in: integer) -> integer {
    let mutable out: integer = 0
    out = maxstacksize as integer
    maxstacksize = in as uintptr
    return out
}

//x:linkname set_panic_on_fault runtime/debug.setPanicOnFault
function set_panic_on_fault(new: boolean) -> boolean {
    let mutable old: boolean = false
    let mutable gp = getg_inner()
    old = gp.paniconfault
    gp.paniconfault = new
    return old
}
