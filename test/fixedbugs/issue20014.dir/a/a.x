// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20014.dir/a/a.x
module a

export struct T {
    export x: integer,
    export y: integer,
    export z: integer,
}

export function (t: &T).get_x() -> integer {
    return t.x
}

export function (t: &T).get_y() -> integer {
    return t.y
}

export function (t: &T).get_z() -> integer {
    return t.z
}
