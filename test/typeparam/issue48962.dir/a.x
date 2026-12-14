// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48962.dir/a.x
module a

export type A<P> = [P; 10]

export struct S<P> {
    f: P,
}

export type P<P> = &P

export type M<K: Comparable, V> = {K: V}
