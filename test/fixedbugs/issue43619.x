// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43619.x
module main

import fmt
import math

//x:noinline
function fcmplt(a: float, b: float, mutable x: uint64) -> uint64 {
    if a < b {
        x = 0
    }
    return x
}

//x:noinline
function fcmple(a: float, b: float, mutable x: uint64) -> uint64 {
    if a <= b {
        x = 0
    }
    return x
}

//x:noinline
function fcmpgt(a: float, b: float, mutable x: uint64) -> uint64 {
    if a > b {
        x = 0
    }
    return x
}

//x:noinline
function fcmpge(a: float, b: float, mutable x: uint64) -> uint64 {
    if a >= b {
        x = 0
    }
    return x
}

//x:noinline
function fcmpeq(a: float, b: float, mutable x: uint64) -> uint64 {
    if a == b {
        x = 0
    }
    return x
}

//x:noinline
function fcmpne(a: float, b: float, mutable x: uint64) -> uint64 {
    if a != b {
        x = 0
    }
    return x
}

function main() {
    type Fn = (float, float, uint64) -> uint64
    struct TestCase {
        f: Fn,
        a: float,
        b: float,
        x: uint64,
        want: uint64,
    }
    let nan = math::nan()
    for t in [
        TestCase { f: fcmplt, a: 1.0, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmple, a: 1.0, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmpgt, a: 1.0, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpge, a: 1.0, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmpeq, a: 1.0, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmpne, a: 1.0, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmplt, a: 1.0, b: 2.0, x: 123, want: 0 },
        TestCase { f: fcmple, a: 1.0, b: 2.0, x: 123, want: 0 },
        TestCase { f: fcmpgt, a: 1.0, b: 2.0, x: 123, want: 123 },
        TestCase { f: fcmpge, a: 1.0, b: 2.0, x: 123, want: 123 },
        TestCase { f: fcmpeq, a: 1.0, b: 2.0, x: 123, want: 123 },
        TestCase { f: fcmpne, a: 1.0, b: 2.0, x: 123, want: 0 },
        TestCase { f: fcmplt, a: 2.0, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmple, a: 2.0, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpgt, a: 2.0, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmpge, a: 2.0, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmpeq, a: 2.0, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpne, a: 2.0, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmplt, a: 1.0, b: nan, x: 123, want: 123 },
        TestCase { f: fcmple, a: 1.0, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpgt, a: 1.0, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpge, a: 1.0, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpeq, a: 1.0, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpne, a: 1.0, b: nan, x: 123, want: 0 },
        TestCase { f: fcmplt, a: nan, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmple, a: nan, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpgt, a: nan, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpge, a: nan, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpeq, a: nan, b: 1.0, x: 123, want: 123 },
        TestCase { f: fcmpne, a: nan, b: 1.0, x: 123, want: 0 },
        TestCase { f: fcmplt, a: nan, b: nan, x: 123, want: 123 },
        TestCase { f: fcmple, a: nan, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpgt, a: nan, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpge, a: nan, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpeq, a: nan, b: nan, x: 123, want: 123 },
        TestCase { f: fcmpne, a: nan, b: nan, x: 123, want: 0 }
    ] {
        let got = t.f(t.a, t.b, t.x)
        if got != t.want {
            panic(fmt::sprintf("want %v, got %v", t.want, got))
        }
    }
}
