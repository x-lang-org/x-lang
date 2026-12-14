// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48962.dir/b.x
module b

import "./a"

type LA<P> = [P; 10]

struct LS<P> {
    f: P,
}

type LP<P> = &P

type LM<K: Comparable, V> = {K: V}

export type A = LA<A>

export type S = LS<S>

export type P = LP<P>

export type M1 = LM<integer, M1>

export type M2 = LM<LA<byte>, M2>

export type A2 = LA<LS<LP<A2>>>

export type A3 = LA<LS<LS<A3>>>

export type Ai = a::A<Ai>

export type Si = a::S<Si>

export type Pi = a::P<Pi>

export type M1i = a::M<integer, M1i>

export type M2i = a::M<a::A<byte>, M2i>

export type A2i = a::A<a::S<a::P<A2i>>>

export type A3i = a::A<a::S<a::S<A3i>>>

export type T2 = a::S<T0<T2>>

export type T3 = T0<Ai>

export struct T0<P> {
    f: P,
}

export struct T1 {
    _pad0: T0<T1>,
}
