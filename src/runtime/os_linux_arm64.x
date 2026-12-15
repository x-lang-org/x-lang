// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build arm64

// X 0.0.2 — src/runtime/os_linux_arm64.x
module runtime

import internal.cpu

function archauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_HWCAP => {
            cpu::hw_cap = val as uint
        }
    }
}

//x:nosplit
function cputicks_inner() -> int64 {
    return nanotime_inner()
}
