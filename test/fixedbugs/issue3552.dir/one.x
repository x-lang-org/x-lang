// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue3552.dir/one.x
module one

export struct T {
    int: integer,
}

export function (t: T).f() -> integer {
    return t.int
}

export struct U {
    int: integer,
}

export function (u: U).f() -> integer {
    return u.int
}

type Lint = integer

export struct V {
    lint: Lint,
}

export function (v: V).f() -> integer {
    return v.lint as integer
}

export struct W {
    lint: Lint,
}

export function (w: W).f() -> integer {
    return w.lint as integer
}
