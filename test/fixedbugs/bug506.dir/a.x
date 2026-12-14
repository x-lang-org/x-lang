// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug506.dir/a.x
module a

struct Internal {
    f1: string,
    f2: float,
}

export struct S {
    export f: struct { export i: Internal },
}
