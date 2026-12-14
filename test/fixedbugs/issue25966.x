// compile -N
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 25966: liveness code complains autotmp live on
// function entry.

// X 0.0.1 — test/fixedbugs/issue25966.x
module p

export let f: [() -> unit] = [function() -> () -> unit {
    return nil as () -> unit
}()]

export let a: [integer] = []

struct Ss {
    string: string,
    float64: float,
    i: integer,
}

export let v = a[Ss {}.i]
