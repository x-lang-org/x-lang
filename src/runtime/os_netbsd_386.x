// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_netbsd_386.go
module runtime

import internal.abi
import unsafe

function lwp_mcontext_init(mutable mc: &Mcontextt, stk: unsafe::Pointer, mp: &M, gp: &G, fn: uintptr) {
    mc.gregs[REG_EIP] = abi::func_pcabi0(lwp_tramp) as uint32
    mc.gregs[REG_UESP] = stk as uintptr as uint32
    mc.gregs[REG_EBX] = mp as unsafe::Pointer as uintptr as uint32
    mc.gregs[REG_EDX] = gp as unsafe::Pointer as uintptr as uint32
    mc.gregs[REG_ESI] = fn as uint32
}
