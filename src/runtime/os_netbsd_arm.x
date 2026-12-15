// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/os_netbsd_arm.x
module runtime

import internal.abi
import unsafe

function lwp_mcontext_init(mutable mc: &Mcontextt, stk: unsafe::Pointer, mp: &M_inner, gp: &G_inner, fn: uintptr) {
    mc.gregs[REG_R15] = abi::func_pcabi0(lwp_tramp) as uint32
    mc.gregs[REG_R13] = stk as uintptr as uint32
    mc.gregs[REG_R0] = mp as unsafe::Pointer as uintptr as uint32
    mc.gregs[REG_R1] = gp as unsafe::Pointer as uintptr as uint32
    mc.gregs[REG_R2] = fn as uint32
}

function checkgoarm() {
    if get_cpu_count() > 1 and goarm < 7 {
        print("runtime: this system has multiple CPUs and must use\n")
        print("atomic synchronization instructions. Recompile using GOARM=7.\n")
        exit(1)
    }
}

//x:nosplit
function cputicks_inner() -> int64 {
    return nanotime_inner()
}
