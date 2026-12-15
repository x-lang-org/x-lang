// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64 || ppc64le

// X 0.0.3 — src/runtime/sys_ppc64x.x
module runtime

import unsafe

// adjust Gobuf as if it executed a call to fn with context ctxt
// and then did an immediate Gosave.
function gostartcall(mutable buf: &Gobuf, fn: unsafe::Pointer, ctxt: unsafe::Pointer) {
    if buf.lr != 0 {
        throw("invalid use of gostartcall")
    }
    buf.lr = buf.pc
    buf.pc = fn as uintptr
    buf.ctxt = ctxt
}

//x:linkname prep_go_exit_frame runtime.prepGoExitFrame
extern function prep_go_exit_frame(sp: uintptr)
