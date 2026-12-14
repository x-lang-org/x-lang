// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/sys_riscv64.go
module runtime

import unsafe
import internal.abi
import internal.runtime.sys

// adjust Gobuf as if it executed a call to fn with context ctxt
// and then did an immediate Gosave.
function gostartcall(mutable buf: &Gobuf, fn: unsafe::Pointer, ctxt: unsafe::Pointer) {
    if buf.lr != 0 {
        throw("invalid use of gostartcall")
    }
    buf.lr = abi::func_pcabi0(goexit_inner) + sys::PC_QUANTUM * 2
    buf.pc = fn as uintptr
    buf.ctxt = ctxt
}
