// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_netbsd_arm64.go
module runtime

import internal.abi
import unsafe

function lwp_mcontext_init(mutable mc: &Mcontextt, stk: unsafe::Pointer, mp: &M, gp: &G, fn: uintptr) {
    mc.gregs[REG_ELR] = abi::func_pcabi0(lwp_tramp) as uint64
    mc.gregs[REG_X31] = stk as uintptr as uint64
    mc.gregs[REG_X0] = mp as unsafe::Pointer as uintptr as uint64
    mc.gregs[REG_X1] = mp.g0 as unsafe::Pointer as uintptr as uint64
    mc.gregs[REG_X2] = fn as uint64
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}
