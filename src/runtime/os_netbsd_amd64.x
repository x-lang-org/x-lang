// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_netbsd_amd64.go
module runtime

import internal.abi
import unsafe

function lwp_mcontext_init(mutable mc: &Mcontextt, stk: unsafe::Pointer, mp: &M, gp: &G, fn: uintptr) {
    mc.gregs[REG_RIP] = abi::func_pcabi0(lwp_tramp) as uint64
    mc.gregs[REG_RSP] = stk as uintptr as uint64
    mc.gregs[REG_R8] = mp as unsafe::Pointer as uintptr as uint64
    mc.gregs[REG_R9] = gp as unsafe::Pointer as uintptr as uint64
    mc.gregs[REG_R12] = fn as uint64
}
