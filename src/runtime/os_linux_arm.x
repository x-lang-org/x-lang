// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_linux_arm.go
module runtime

import internal.cpu
import unsafe

const HWCAP_VFP = 1 << 6

const HWCAP_VF_PV3 = 1 << 13

//go:linkname vdso_call runtime.vdsoCall
extern function vdso_call()

function checkgoarm() {
    if GOOS == "android" {
        return
    }
    if cpu::hw_cap & HWCAP_VFP == 0 and goarmsoftfp == 0 {
        print("runtime: this CPU has no floating point hardware, so it cannot run\n")
        print("a binary compiled for hard floating point. Recompile adding ,softfloat\n")
        print("to GOARM.\n")
        exit(1)
    }
    if goarm > 6 and cpu::hw_cap & HWCAP_VF_PV3 == 0 and goarmsoftfp == 0 {
        print("runtime: this CPU has no VFPv3 floating point hardware, so it cannot run\n")
        print("a binary compiled for VFPv3 hard floating point. Recompile adding ,softfloat\n")
        print("to GOARM or changing GOARM to 6.\n")
        exit(1)
    }
}

function archauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_HWCAP => {
            cpu::hw_cap = val as uint
        }
        AT_HWCAP2 => {
            cpu::hw_cap2 = val as uint
        }
        AT_PLATFORM => {
            cpu::platform = gostringnocopy(val as unsafe::Pointer as &byte)
        }
    }
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}
