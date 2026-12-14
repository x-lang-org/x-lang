// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/pow10.go
module math

import unsafe as _

// pow10tab stores the pre-computed values 10**i for i < 32.
let pow10tab = ([float; 32]) { 1e00, 1e01, 1e02, 1e03, 1e04, 1e05, 1e06, 1e07, 1e08, 1e09, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22, 1e23, 1e24, 1e25, 1e26, 1e27, 1e28, 1e29, 1e30, 1e31 }

// pow10postab32 stores the pre-computed value for 10**(i*32) at index i.
let pow10postab32 = ([float; 10]) { 1e00, 1e32, 1e64, 1e96, 1e128, 1e160, 1e192, 1e224, 1e256, 1e288 }

// pow10negtab32 stores the pre-computed value for 10**(-i*32) at index i.
let pow10negtab32 = ([float; 11]) { 1e-00, 1e-32, 1e-64, 1e-96, 1e-128, 1e-160, 1e-192, 1e-224, 1e-256, 1e-288, 1e-320 }

//go:linkname pow10 math.Pow10
// pow10 returns 10**n, the base-10 exponential of n.
// Special cases are:
// Pow10(n) =    0 for n < -323
// Pow10(n) = +Inf for n > 308
export function pow10(n: integer) -> float {
    if 0 <= n and n <= 308 {
        return pow10postab32[(n as uint) / 32] * pow10tab[(n as uint) % 32]
    }
    if -323 <= n and n < 0 {
        return pow10negtab32[((-n) as uint) / 32] / pow10tab[((-n) as uint) % 32]
    }
    if n > 0 {
        return inf(1)
    }
    return 0
}
