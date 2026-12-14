// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || 386

// Translated from go1.27.5 src/runtime/sys_x86.go
module runtime

import internal.goarch
import unsafe

// adjust Gobuf as if it executed a call to fn with context ctxt
// and then stopped before the first instruction in fn.
function gostartcall(mutable buf: &Gobuf, fn: unsafe::Pointer, ctxt: unsafe::Pointer) {
    let mutable sp = buf.sp
    sp -= goarch::PTR_SIZE
    *(sp as unsafe::Pointer as &uintptr) = buf.pc
    buf.sp = sp
    buf.pc = fn as uintptr
    buf.ctxt = ctxt
}
