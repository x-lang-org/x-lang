// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/huge_test.go
module math_test

import math as .
import testing
import unsafe as _

//go:linkname trig_huge math.trigHuge
// Inputs to test trig_reduce
let trig_huge = [
    1 << 28, 1 << 29, 1 << 30, 1 << 35, 1 << 120, 1 << 240, 1 << 480, 1234567891234567 << 180,
    1234567891234567 << 300, MAX_FLOAT64
]

//go:linkname cos_huge math.cosHuge
// Results for trigHuge[i] calculated with https://github.com/robpike/ivy
// using 4096 bits of working precision.   Values requiring less than
// 102 decimal digits (1 << 120, 1 << 240, 1 << 480, 1234567891234567 << 180)
// were confirmed via https://keisan.casio.com/
let cos_huge = [
    -0.16556897949057876, -0.94517382606089662, 0.78670712294118812, -0.76466301249635305,
    -0.92587902285483787, 0.93601042593353793, -0.28282777640193788, -0.14616431394103619,
    -0.79456058210671406, -0.99998768942655994
]

//go:linkname sin_huge math.sinHuge
let sin_huge = [
    -0.98619821183697566, 0.32656766301856334, -0.61732641504604217, -0.64443035102329113,
    0.37782010936075202, -0.35197227524865778, 0.95917070894368716, 0.98926032637023618,
    -0.60718488235646949, 0.00496195478918406
]

//go:linkname tan_huge math.tanHuge
let tan_huge = [
    5.95641897939639421, -0.34551069233430392, -0.78469661331920043, 0.84276385870875983,
    -0.40806638884180424, -0.37603456702698076, -3.39135965054779932, -6.76813854009065030,
    0.76417695016604922, -0.00496201587444489
]

//go:linkname test_huge_cos math.TestHugeCos
// Check that trig values of huge angles return accurate results.
// This confirms that argument reduction works for very large values
// up to MaxFloat64.
export function test_huge_cos(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < trig_huge.length() {
            let f1 = cos_huge[i]
            let f2 = cos(trig_huge[i])
            if not close(f1, f2) {
                t.errorf("Cos(%g) = %g, want %g", trig_huge[i], f2, f1)
            }
            let f3 = cos(-trig_huge[i])
            if not close(f1, f3) {
                t.errorf("Cos(%g) = %g, want %g", -trig_huge[i], f3, f1)
            }
            i += 1
        }
    }
}

//go:linkname test_huge_sin math.TestHugeSin
export function test_huge_sin(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < trig_huge.length() {
            let f1 = sin_huge[i]
            let f2 = sin(trig_huge[i])
            if not close(f1, f2) {
                t.errorf("Sin(%g) = %g, want %g", trig_huge[i], f2, f1)
            }
            let f3 = sin(-trig_huge[i])
            if not close(-f1, f3) {
                t.errorf("Sin(%g) = %g, want %g", -trig_huge[i], f3, -f1)
            }
            i += 1
        }
    }
}

//go:linkname test_huge_sin_cos math.TestHugeSinCos
export function test_huge_sin_cos(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < trig_huge.length() {
            let f1 = sin_huge[i]
            let g1 = cos_huge[i]
            let (f2, g2) = sincos(trig_huge[i])
            if not close(f1, f2) or not close(g1, g2) {
                t.errorf("Sincos(%g) = %g, %g, want %g, %g", trig_huge[i], f2, g2, f1, g1)
            }
            let (f3, g3) = sincos(-trig_huge[i])
            if not close(-f1, f3) or not close(g1, g3) {
                t.errorf("Sincos(%g) = %g, %g, want %g, %g", -trig_huge[i], f3, g3, -f1, g1)
            }
            i += 1
        }
    }
}

//go:linkname test_huge_tan math.TestHugeTan
export function test_huge_tan(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < trig_huge.length() {
            let f1 = tan_huge[i]
            let f2 = tan(trig_huge[i])
            if not close(f1, f2) {
                t.errorf("Tan(%g) = %g, want %g", trig_huge[i], f2, f1)
            }
            let f3 = tan(-trig_huge[i])
            if not close(-f1, f3) {
                t.errorf("Tan(%g) = %g, want %g", -trig_huge[i], f3, -f1)
            }
            i += 1
        }
    }
}
