// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/minmax.go
module runtime

import unsafe

function strmin(x: string, y: string) -> string {
    if y < x {
        return y
    }
    return x
}

function strmax(x: string, y: string) -> string {
    if y > x {
        return y
    }
    return x
}

function fmin32(x: float32, y: float32) -> float32 {
    return fmin(x, y)
}

function fmin64(x: float, y: float) -> float {
    return fmin(x, y)
}

function fmax32(x: float32, y: float32) -> float32 {
    return fmax(x, y)
}

function fmax64(x: float, y: float) -> float {
    return fmax(x, y)
}

interface Floaty = float32 | float

function fmin<F: Floaty>(x: F, y: F) -> F {
    if y != y or y < x {
        return y
    }
    if x != x or x < y or x != 0 {
        return x
    }
    return forbits(x, y)
}

function fmax<F: Floaty>(x: F, y: F) -> F {
    if y != y or y > x {
        return y
    }
    if x != x or x > y or x != 0 {
        return x
    }
    return fandbits(x, y)
}

function forbits<F: Floaty>(mutable x: F, mutable y: F) -> F {
    when unsafe::sizeof(x) is {
        4 => {
            *((&x) as unsafe::Pointer as &uint32) |= *((&y) as unsafe::Pointer as &uint32)
        }
        8 => {
            *((&x) as unsafe::Pointer as &uint64) |= *((&y) as unsafe::Pointer as &uint64)
        }
    }
    return x
}

function fandbits<F: Floaty>(mutable x: F, mutable y: F) -> F {
    when unsafe::sizeof(x) is {
        4 => {
            *((&x) as unsafe::Pointer as &uint32) &= *((&y) as unsafe::Pointer as &uint32)
        }
        8 => {
            *((&x) as unsafe::Pointer as &uint64) &= *((&y) as unsafe::Pointer as &uint64)
        }
    }
    return x
}
