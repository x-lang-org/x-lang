// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm64

// Translated from go1.27.5 src/runtime/os_linux_arm64.go
module runtime

import internal.cpu

function archauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_HWCAP => {
            cpu::hw_cap = val as uint
        }
    }
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}
