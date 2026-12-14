// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure floating point operations that generate flags
// are scheduled correctly on s390x.

// X 0.0.1 — test/fixedbugs/issue38356.x
module p

function f1(x: float, y: float, z: integer) -> float {
    let a = x + y
    if z == 0 {
        return a
    }
    if a > 0 {
        return y
    }
    return x
}

function f2(x: float, y: float, z: integer) -> float {
    let a = x - y
    if z == 0 {
        return a
    }
    if a > 0 {
        return y
    }
    return x
}

function f3(x: float32, y: float32, z: integer) -> float32 {
    let a = x + y
    if z == 0 {
        return a
    }
    if a > 0 {
        return y
    }
    return x
}

function f4(x: float32, y: float32, z: integer) -> float32 {
    let a = x - y
    if z == 0 {
        return a
    }
    if a > 0 {
        return y
    }
    return x
}
