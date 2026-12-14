// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/jn.go
module math

import unsafe as _

//go:linkname jn math.Jn
// jn returns the order-n Bessel function of the first kind.
// Special cases are:
// Jn(n, ±Inf) = 0
// Jn(n, NaN) = NaN
export function jn(mutable n: integer, mutable x: float) -> float {
    const TWO_M29 = 1.0 / (1 << 29)
    const TWO302 = 1 << 302
    when {
        is_nan(x) => {
            return x
        }
        is_inf(x, 0) => {
            return 0
        }
    }
    if n == 0 {
        return j0(x)
    }
    if x == 0 {
        return 0
    }
    if n < 0 {
        (n, x) = (-n, -x)
    }
    if n == 1 {
        return j1(x)
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        if n & 1 == 1 {
            sign = true
        }
    }
    let mutable b: float = 0.0
    if n as float <= x {
        if x >= TWO302 {
            let mutable temp: float = 0.0
            {
                let (s, c) = sincos(x)
                when n & 3 is {
                    0 => {
                        temp = c + s
                    }
                    1 => {
                        temp = -c + s
                    }
                    2 => {
                        temp = -c - s
                    }
                    3 => {
                        temp = c - s
                    }
                }
            }
            b = 1 / SQRT_PI * temp / sqrt(x)
        } else {
            b = j1(x)
            {
                let mutable i = 1
                let mutable a = j0(x)
                while i < n {
                    (a, b) = (b, b * ((i + i) as float) / x - a)
                    i += 1
                }
            }
        }
    } else {
        if x < TWO_M29 {
            if n > 33 {
                b = 0
            } else {
                let temp = x * 0.5
                b = temp
                let mutable a = 1.0
                {
                    let mutable i = 2
                    while i <= n {
                        a *= i as float
                        b *= temp
                        i += 1
                    }
                }
                b /= a
            }
        } else {
            let w = ((n + n) as float) / x
            let h = 2 / x
            let mutable q0 = w
            let mutable z = w + h
            let mutable q1 = w * z - 1
            let mutable k = 1
            while q1 < 1e9 {
                k += 1
                z += h
                (q0, q1) = (q1, z * q1 - q0)
            }
            let m = n + n
            let mutable t = 0.0
            {
                let mutable i = 2 * (n + k)
                while i >= m {
                    t = 1 / ((i as float) / x - t)
                    i -= 2
                }
            }
            let mutable a = t
            b = 1
            let mutable tmp = n as float
            let v = 2 / x
            tmp = tmp * log(abs(v * tmp))
            if tmp < 7.09782712893383973096e+02 {
                {
                    let mutable i = n - 1
                    while i > 0 {
                        let di = (i + i) as float
                        (a, b) = (b, b * di / x - a)
                        i -= 1
                    }
                }
            } else {
                {
                    let mutable i = n - 1
                    while i > 0 {
                        let di = (i + i) as float
                        (a, b) = (b, b * di / x - a)
                        if b > 1e100 {
                            a /= b
                            t /= b
                            b = 1
                        }
                        i -= 1
                    }
                }
            }
            b = t * j0(x) / b
        }
    }
    if sign {
        return -b
    }
    return b
}

//go:linkname yn math.Yn
// yn returns the order-n Bessel function of the second kind.
// Special cases are:
// Yn(n, +Inf) = 0
// Yn(n ≥ 0, 0) = -Inf
// Yn(n < 0, 0) = +Inf if n is odd, -Inf if n is even
// Yn(n, x < 0) = NaN
// Yn(n, NaN) = NaN
export function yn(mutable n: integer, x: float) -> float {
    const TWO302 = 1 << 302
    when {
        x < 0 or is_nan(x) => {
            return nan()
        }
        is_inf(x, 1) => {
            return 0
        }
    }
    if n == 0 {
        return y0(x)
    }
    if x == 0 {
        if n < 0 and n & 1 == 1 {
            return inf(1)
        }
        return inf(-1)
    }
    let mutable sign = false
    if n < 0 {
        n = -n
        if n & 1 == 1 {
            sign = true
        }
    }
    if n == 1 {
        if sign {
            return -y1(x)
        }
        return y1(x)
    }
    let mutable b: float = 0.0
    if x >= TWO302 {
        let mutable temp: float = 0.0
        {
            let (s, c) = sincos(x)
            when n & 3 is {
                0 => {
                    temp = s - c
                }
                1 => {
                    temp = -s - c
                }
                2 => {
                    temp = -s + c
                }
                3 => {
                    temp = s + c
                }
            }
        }
        b = 1 / SQRT_PI * temp / sqrt(x)
    } else {
        let mutable a = y0(x)
        b = y1(x)
        {
            let mutable i = 1
            while i < n and not is_inf(b, -1) {
                (a, b) = (b, ((i + i) as float) / x * b - a)
                i += 1
            }
        }
    }
    if sign {
        return -b
    }
    return b
}
