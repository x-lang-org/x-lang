// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 17918: slice out-of-bounds in ssa/cse

// X 0.0.1 — test/fixedbugs/issue17918.x
module dead

import fmt
import time

let units: [struct { divisor: time::Duration, unit: character }] = [
    struct { divisor: time::Duration, unit: int32 } { divisor: 1000000, unit: 's' },
    struct { divisor: time::Duration, unit: int32 } { divisor: 60, unit: 'm' },
    struct { divisor: time::Duration, unit: int32 } { divisor: 60, unit: 'h' },
    struct { divisor: time::Duration, unit: int32 } { divisor: 24, unit: 'd' },
    struct { divisor: time::Duration, unit: int32 } { divisor: 7, unit: 'w' }
]

function foobar(mutable d: time::Duration) -> string {
    d /= time::MICROSECOND
    let mutable unit_val = 'u'
    for f in units {
        if d % f.divisor != 0 {
            break
        }
        d /= f.divisor
        unit_val = f.unit
    }
    return fmt::sprintf("%d%c", d, unit_val)
}
