// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (ppc64 || ppc64le)

// X 0.0.2 — src/runtime/os_linux_ppc64x.x
module runtime

import internal.cpu

function archauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_HWCAP => {
            cpu::hw_cap = val as uint
        }
        AT_HWCAP2 => {
            cpu::hw_cap2 = val as uint
        }
    }
}
