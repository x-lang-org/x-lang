// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/vdso_freebsd_arm64.x
module runtime

import unsafe as _

const VDSO_TH_ALGO_ARM_GENTIM = 1

//x:linkname get_cntxct runtime.getCntxct
extern function get_cntxct(physical: boolean) -> uint32

//x:nosplit
function (th: &VdsoTimehands).get_timecounter() -> (uint32, boolean) {
    when th.algo is {
        VDSO_TH_ALGO_ARM_GENTIM => {
            return (get_cntxct(th.physical != 0), true)
        }
        _ => {
            return (0, false)
        }
    }
}
