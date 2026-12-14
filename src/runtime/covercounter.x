// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/covercounter.go
module runtime

import internal.coverage.rtcov
import unsafe

//go:linkname coverage_get_cov_counter_list internal/coverage/cfile.getCovCounterList
function coverage_get_cov_counter_list() -> [rtcov::CovCounterBlob] {
    let mutable res: [rtcov::CovCounterBlob] = []
    let u32sz = unsafe::sizeof(0 as uint32)
    {
        let mutable datap = &firstmoduledata
        while datap != nil {
            if datap.covctrs == datap.ecovctrs {
                datap = datap.next
                continue
            }
            res = res.appending(rtcov::CovCounterBlob { counters: datap.covctrs as unsafe::Pointer as &uint32, len: ((datap.ecovctrs - datap.covctrs) / u32sz) as uint64 })
            datap = datap.next
        }
    }
    return res
}
