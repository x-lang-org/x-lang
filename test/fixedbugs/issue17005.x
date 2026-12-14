// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This tickles (a version of) the PPC64 back end to
// emit a BVS instruction.

// X 0.0.1 — test/fixedbugs/issue17005.x
module foo

export type Flag = integer

export const IDENTITY: Flag = -2

export const RESCALING: Flag = -1

export struct DrotmParams {
    export flag: Flag,
}

export function drotmg(d1: float, d2: float, x1: float, y1: float) -> (DrotmParams, float, float, float) {
    let mutable p = DrotmParams {}
    let mutable rd1: float = 0.0
    let rd2: float = 0.0
    let mutable rx1: float = 0.0
    const GAM = 4.0
    const GAMSQ = 16.0
    const RGAMSQ = 5e-8
    if d1 < 0 {
        p.flag = RESCALING
        return (p, rd1, rd2, rx1)
    }
    while rd1 <= RGAMSQ or rd1 >= GAMSQ {
        if rd1 <= RGAMSQ {
            rd1 *= GAM * GAM
            rx1 /= GAM
        } else {
            rd1 /= GAM * GAM
            rx1 *= GAM
        }
    }
    return (p, rd1, rd2, rx1)
}
