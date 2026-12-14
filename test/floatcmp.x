// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test floating-point comparison involving NaN.

// X 0.0.1 — test/floatcmp.x
module main

import math

struct FloatTest {
    name: string,
    expr: boolean,
    want: boolean,
}

let nan: float = math::nan()

let f: float = 1

let tests: [FloatTest] = [
    FloatTest { name: "nan == nan", expr: nan == nan, want: false },
    FloatTest { name: "nan != nan", expr: nan != nan, want: true },
    FloatTest { name: "nan < nan", expr: nan < nan, want: false },
    FloatTest { name: "nan > nan", expr: nan > nan, want: false },
    FloatTest { name: "nan <= nan", expr: nan <= nan, want: false },
    FloatTest { name: "nan >= nan", expr: nan >= nan, want: false },
    FloatTest { name: "f == nan", expr: f == nan, want: false },
    FloatTest { name: "f != nan", expr: f != nan, want: true },
    FloatTest { name: "f < nan", expr: f < nan, want: false },
    FloatTest { name: "f > nan", expr: f > nan, want: false },
    FloatTest { name: "f <= nan", expr: f <= nan, want: false },
    FloatTest { name: "f >= nan", expr: f >= nan, want: false },
    FloatTest { name: "nan == f", expr: nan == f, want: false },
    FloatTest { name: "nan != f", expr: nan != f, want: true },
    FloatTest { name: "nan < f", expr: nan < f, want: false },
    FloatTest { name: "nan > f", expr: nan > f, want: false },
    FloatTest { name: "nan <= f", expr: nan <= f, want: false },
    FloatTest { name: "nan >= f", expr: nan >= f, want: false },
    FloatTest { name: "!(nan == nan)", expr: not (nan == nan), want: true },
    FloatTest { name: "!(nan != nan)", expr: not (nan != nan), want: false },
    FloatTest { name: "!(nan < nan)", expr: not (nan < nan), want: true },
    FloatTest { name: "!(nan > nan)", expr: not (nan > nan), want: true },
    FloatTest { name: "!(nan <= nan)", expr: not (nan <= nan), want: true },
    FloatTest { name: "!(nan >= nan)", expr: not (nan >= nan), want: true },
    FloatTest { name: "!(f == nan)", expr: not (f == nan), want: true },
    FloatTest { name: "!(f != nan)", expr: not (f != nan), want: false },
    FloatTest { name: "!(f < nan)", expr: not (f < nan), want: true },
    FloatTest { name: "!(f > nan)", expr: not (f > nan), want: true },
    FloatTest { name: "!(f <= nan)", expr: not (f <= nan), want: true },
    FloatTest { name: "!(f >= nan)", expr: not (f >= nan), want: true },
    FloatTest { name: "!(nan == f)", expr: not (nan == f), want: true },
    FloatTest { name: "!(nan != f)", expr: not (nan != f), want: false },
    FloatTest { name: "!(nan < f)", expr: not (nan < f), want: true },
    FloatTest { name: "!(nan > f)", expr: not (nan > f), want: true },
    FloatTest { name: "!(nan <= f)", expr: not (nan <= f), want: true },
    FloatTest { name: "!(nan >= f)", expr: not (nan >= f), want: true },
    FloatTest { name: "!!(nan == nan)", expr: not (not (nan == nan)), want: false },
    FloatTest { name: "!!(nan != nan)", expr: not (not (nan != nan)), want: true },
    FloatTest { name: "!!(nan < nan)", expr: not (not (nan < nan)), want: false },
    FloatTest { name: "!!(nan > nan)", expr: not (not (nan > nan)), want: false },
    FloatTest { name: "!!(nan <= nan)", expr: not (not (nan <= nan)), want: false },
    FloatTest { name: "!!(nan >= nan)", expr: not (not (nan >= nan)), want: false },
    FloatTest { name: "!!(f == nan)", expr: not (not (f == nan)), want: false },
    FloatTest { name: "!!(f != nan)", expr: not (not (f != nan)), want: true },
    FloatTest { name: "!!(f < nan)", expr: not (not (f < nan)), want: false },
    FloatTest { name: "!!(f > nan)", expr: not (not (f > nan)), want: false },
    FloatTest { name: "!!(f <= nan)", expr: not (not (f <= nan)), want: false },
    FloatTest { name: "!!(f >= nan)", expr: not (not (f >= nan)), want: false },
    FloatTest { name: "!!(nan == f)", expr: not (not (nan == f)), want: false },
    FloatTest { name: "!!(nan != f)", expr: not (not (nan != f)), want: true },
    FloatTest { name: "!!(nan < f)", expr: not (not (nan < f)), want: false },
    FloatTest { name: "!!(nan > f)", expr: not (not (nan > f)), want: false },
    FloatTest { name: "!!(nan <= f)", expr: not (not (nan <= f)), want: false },
    FloatTest { name: "!!(nan >= f)", expr: not (not (nan >= f)), want: false }
]

function main() {
    let mutable bad = false
    for t in tests {
        if t.expr != t.want {
            if not bad {
                bad = true
                println("BUG: floatcmp")
            }
            println(t.name, "=", t.expr, "want", t.want)
        }
    }
    if bad {
        panic("floatcmp failed")
    }
}
