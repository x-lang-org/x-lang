// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/math/nextafter.x
module math

import unsafe as _

//x:linkname nextafter32 math.Nextafter32
// nextafter32 returns the next representable float32 value after x towards y.
// Special cases are:
// Nextafter32(x, y)   = x when x == y
// Nextafter32(0, y)   = ±SmallestNonzeroFloat32 towards y, for y ≠ 0
// Nextafter32(NaN, y) = NaN
// Nextafter32(x, NaN) = NaN
export function nextafter32(x: float32, y: float32) -> float32 {
    let mutable r: float32 = 0.0
    when {
        is_nan(x as float) or is_nan(y as float) => {
            r = nan() as float32
        }
        x == y => {
            r = x
        }
        x == 0 => {
            r = copysign(float32frombits(1) as float, y as float) as float32
        }
        (y > x) == (x > 0) => {
            r = float32frombits(float32bits(x) + 1)
        }
        _ => {
            r = float32frombits(float32bits(x) - 1)
        }
    }
    return r
}

//x:linkname nextafter math.Nextafter
// nextafter returns the next representable float64 value after x towards y.
// Special cases are:
// Nextafter(x, y)   = x when x == y
// Nextafter(0, y)   = ±SmallestNonzeroFloat64 towards y, for y ≠ 0
// Nextafter(NaN, y) = NaN
// Nextafter(x, NaN) = NaN
export function nextafter(x: float, y: float) -> float {
    let mutable r: float = 0.0
    when {
        is_nan(x) or is_nan(y) => {
            r = nan()
        }
        x == y => {
            r = x
        }
        x == 0 => {
            r = copysign(float64frombits(1), y)
        }
        (y > x) == (x > 0) => {
            r = float64frombits(float64bits(x) + 1)
        }
        _ => {
            r = float64frombits(float64bits(x) - 1)
        }
    }
    return r
}
