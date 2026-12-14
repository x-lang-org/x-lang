// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test checks if the compiler's internal constant
// arithmetic correctly rounds denormal float32 values.

// X 0.0.1 — test/fixedbugs/issue14553.x
module main

import fmt
import math

function main() {
    for t in [
        struct { value: float32, bits: uint32 } { value: 0e+00, bits: 0x00000000 },
        struct { value: float32, bits: uint32 } { value: 1e-46, bits: 0x00000000 },
        struct { value: float32, bits: uint32 } { value: 0.5e-45, bits: 0x00000000 },
        struct { value: float32, bits: uint32 } { value: 0.8e-45, bits: 0x00000001 },
        struct { value: float32, bits: uint32 } { value: 1e-45, bits: 0x00000001 },
        struct { value: float32, bits: uint32 } { value: 2e-45, bits: 0x00000001 },
        struct { value: float32, bits: uint32 } { value: 3e-45, bits: 0x00000002 },
        struct { value: float32, bits: uint32 } { value: 4e-45, bits: 0x00000003 },
        struct { value: float32, bits: uint32 } { value: 5e-45, bits: 0x00000004 },
        struct { value: float32, bits: uint32 } { value: 6e-45, bits: 0x00000004 },
        struct { value: float32, bits: uint32 } { value: 7e-45, bits: 0x00000005 },
        struct { value: float32, bits: uint32 } { value: 8e-45, bits: 0x00000006 },
        struct { value: float32, bits: uint32 } { value: 9e-45, bits: 0x00000006 },
        struct { value: float32, bits: uint32 } { value: 1.0e-44, bits: 0x00000007 },
        struct { value: float32, bits: uint32 } { value: 1.1e-44, bits: 0x00000008 },
        struct { value: float32, bits: uint32 } { value: 1.2e-44, bits: 0x00000009 }
    ] {
        let got = math::float32bits(t.value)
        let want = t.bits
        if got != want {
            panic(fmt::sprintf("bits(%g) = 0x%08x; want 0x%08x", t.value, got, want))
        }
    }
}
