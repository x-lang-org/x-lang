// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !faketime

// X 0.0.2 — src/runtime/time_plan9.x
module runtime

import unsafe as _

// Do not remove or change the type signature.
// See comment in timestub.go.
//x:linkname time_now time.now
function time_now() -> (int64, int32, int64) {
    let mutable sec: int64 = 0
    let mutable nsec: int32 = 0
    let mutable mono: int64 = 0
    let mutable t: [uint64; 4] = ([uint64; 4])::zero()
    if readtime(&t[0], 1, 4) == 4 {
        mono = frombe(t[3]) as int64
    } else {
        mono = frombe(t[0]) as int64
    }
    (sec, nsec) = timesplit(frombe(t[0]))
    return (sec, nsec, mono)
}
