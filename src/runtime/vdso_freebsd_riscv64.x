// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/vdso_freebsd_riscv64.go
module runtime

import unsafe as _

const VDSO_TH_ALGO_RISCV_RDTIME = 1

//go:linkname get_cntxct runtime.getCntxct
extern function get_cntxct() -> uint32

//go:nosplit
function (th: &VdsoTimehands).get_timecounter() -> (uint32, boolean) {
    when th.algo is {
        VDSO_TH_ALGO_RISCV_RDTIME => {
            return (get_cntxct(), true)
        }
        _ => {
            return (0, false)
        }
    }
}
