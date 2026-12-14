// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50109b.x
module main

function main() {
    f<any>()
}

export function f<T>() -> I<T> {
    return nil as &S1<T>
}

export interface I<T> {}

export struct S1<T> {
    export s2: &S2<T>,
}

export struct S2<T> {
    export s3: &S3<T>,
}

export struct S3<T> {
    x: integer,
}
