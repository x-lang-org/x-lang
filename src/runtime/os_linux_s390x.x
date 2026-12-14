// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/os_linux_s390x.x
module runtime

import internal.cpu
import unsafe as _

const HWCAP_VX = 1 << 11

function archauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_HWCAP => {
            cpu::hw_cap = val as uint
        }
    }
}

//x:linkname check_s390x_cpu runtime.checkS390xCPU
function check_s390x_cpu() {
    if cpu::hw_cap & HWCAP_VX == 0 {
        print("runtime: This CPU has no floating point hardware, so this program cannot be run. \n")
        exit(1)
    }
}
