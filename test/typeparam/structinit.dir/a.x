// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/structinit.dir/a.x
module a

export struct S<T> {}

function (b: &S<T>).build() -> &X<T> {
    return &X<T> { f: 0 }
}

export struct X<T> {
    f: integer,
}
