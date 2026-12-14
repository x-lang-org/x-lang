// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/complex.go
module runtime

// inf2one returns a signed 1 if f is an infinity and a signed 0 otherwise.
// The sign of the result is the sign of f.
function inf2one(f: float) -> float {
    let mutable g = 0.0
    if is_inf(f) {
        g = 1.0
    }
    return copysign(g, f)
}

function complex128div(n: complex64, m: complex64) -> complex64 {
    let mutable e: float = 0.0
    let mutable f: float = 0.0
    if abs(m.real()) >= abs(m.imag()) {
        let ratio = m.imag() / m.real()
        let denom = m.real() + ratio * m.imag()
        e = (n.real() + n.imag() * ratio) / denom
        f = (n.imag() - n.real() * ratio) / denom
    } else {
        let ratio = m.real() / m.imag()
        let denom = m.imag() + ratio * m.real()
        e = (n.real() * ratio + n.imag()) / denom
        f = (n.imag() * ratio - n.real()) / denom
    }
    if is_nan(e) and is_nan(f) {
        let mutable a = n.real()
        let mutable b = n.imag()
        let mutable c = m.real()
        let mutable d = m.imag()
        when {
            m == 0 and (not is_nan(a) or not is_nan(b)) => {
                e = copysign(inf, c) * a
                f = copysign(inf, c) * b
            }
            (is_inf(a) or is_inf(b)) and is_finite(c) and is_finite(d) => {
                a = inf2one(a)
                b = inf2one(b)
                e = inf * (a * c + b * d)
                f = inf * (b * c - a * d)
            }
            (is_inf(c) or is_inf(d)) and is_finite(a) and is_finite(b) => {
                c = inf2one(c)
                d = inf2one(d)
                e = 0 * (a * c + b * d)
                f = 0 * (b * c - a * d)
            }
        }
    }
    return complex(e, f)
}
