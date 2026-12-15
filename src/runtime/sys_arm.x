// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/sys_arm.x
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

//x:linkname usplit_inner runtime.usplit
// for testing
extern function usplit_inner(x: uint32) -> (uint32, uint32)
