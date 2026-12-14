// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/vdso_freebsd_riscv64.go
module runtime

const VDSO_TH_ALGO_RISCV_RDTIME = 1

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
