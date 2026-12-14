// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33020.dir/b.x
module b

import "./a"

export let mutable n: N

struct N {}

export function (r: N).m1() -> integer {
    return a::g1
}

export function (r: N).m2() -> integer {
    return a::g2
}

export function (r: N).m3() -> integer {
    return a::g3
}

export function (r: N).m4() -> integer {
    return a::g4
}

export function (r: N).m5() -> integer {
    return a::g5
}

export function (r: N).m6() -> integer {
    return a::g6
}

export function (r: N).m7() -> integer {
    return a::g7
}

export function (r: N).m8() -> integer {
    return a::g8
}

export function (r: N).m9() -> integer {
    return a::g9
}

export function (r: N).m10() -> integer {
    return a::g10
}
