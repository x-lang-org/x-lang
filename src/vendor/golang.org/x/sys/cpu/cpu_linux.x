// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !386 && !amd64 && !amd64p32 && !arm64

// X 0.0.1 — src/vendor/golang.org/x/sys/cpu/cpu_linux.x
module cpu

import unsafe as _

//x:linkname arch_init vendor/golang.org/x/sys/cpu.archInit
function arch_init() {
    {
        let err = read_hwcap()
        if err != nil {
            return
        }
    }
    doinit()
    initialized = true
}
