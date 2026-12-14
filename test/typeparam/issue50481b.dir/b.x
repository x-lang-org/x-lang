// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50481b.dir/b.x
module b

import fmt

export struct Foo<T1: string, T2: integer> {
    export value_a: T1,
    export value_b: T2,
}

export function (f: &Foo<_, _>).string() -> string {
    return fmt::sprintf("%v %v", f.value_a, f.value_b)
}
