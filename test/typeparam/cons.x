// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/cons.x
module main

import fmt

// Overriding the predeclare "any", so it can be used as a type constraint or a type
// argument
interface AnyType {}

export interface Function<A, B> {
    function apply(x: A) -> B
}

struct Incr {
    n: integer,
}

export function (this: Incr).apply(x: integer) -> integer {
    return x + this.n
}

struct Pos {}

export function (this: Pos).apply(x: integer) -> boolean {
    return x > 0
}

struct Compose<A, B, C> {
    f: Function<A, B>,
    g: Function<B, C>,
}

export function (this: Compose<A, B, C>).apply(x: A) -> C {
    return this.g.apply(this.f.apply(x))
}

interface Eq<A> {
    function equal(_: A) -> boolean
}

export type Int = integer

export function (this: Int).equal(that: integer) -> boolean {
    return this as integer == that
}

export interface List<A> {
    function match(casenil: Function<Nil<A>, any>, casecons: Function<Cons<A>, any>) -> any
}

export struct Nil<A> {}

export function (xs: Nil<A>).match(casenil: Function<Nil<A>, any>, casecons: Function<Cons<A>, any>) -> any {
    return casenil.apply(xs)
}

export struct Cons<A> {
    export head: A,
    export tail: List<A>,
}

export function (xs: Cons<A>).match(casenil: Function<Nil<A>, any>, casecons: Function<Cons<A>, any>) -> any {
    return casecons.apply(xs)
}

struct MapNil<A, B> {}

export function (m: MapNil<A, B>).apply(_: Nil<A>) -> any {
    return Nil<B> {}
}

struct MapCons<A, B> {
    f: Function<A, B>,
}

export function (m: MapCons<A, B>).apply(xs: Cons<A>) -> any {
    return Cons<B> { head: m.f.apply(xs.head), tail: map<A, B>(m.f, xs.tail) }
}

export function map<A, B>(f: Function<A, B>, xs: List<A>) -> List<B> {
    return assert_as<List<B>>(xs.match(MapNil<A, B> {}, MapCons<A, B> { f: f }))
}

function main() {
    let xs: List<integer> = Cons<integer> { head: 3, tail: Cons<integer> { head: 6, tail: Nil<integer> {} } }
    let ys: List<integer> = map<integer, integer>(Incr { n: -5 }, xs)
    let xz: List<boolean> = map<integer, boolean>(Pos {}, ys)
    let cs1 = assert_as<Cons<boolean>>(xz)
    let cs2 = assert_as<Cons<boolean>>(cs1.tail)
    let (_, ok) = try_as<Nil<boolean>>(cs2.tail)
    if cs1.head != false or cs2.head != true or not ok {
        panic(fmt::sprintf("got %v, %v, %v, expected false, true, true", cs1.head, cs2.head, ok))
    }
}
