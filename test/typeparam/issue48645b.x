// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48645b.x
module main

export interface Iterator<T> {
    function iterate(fn: (T) -> boolean)
}

export type IteratorFunc<T> = ((T) -> boolean) -> unit

export function (f: IteratorFunc<T>).iterate(fn: (T) -> boolean) {
    f(fn)
}

export struct Stream<T> {
    it: Iterator<T>,
}

export function (s: Stream<T>).iterate(fn: (T) -> boolean) {
    if s.it == nil {
        return
    }
    s.it.iterate(fn)
}

export function from_iterator<T>(it: Iterator<T>) -> Stream<T> {
    return Stream<T> { it: it }
}

export function (s: Stream<T>).drop_while(fn: (T) -> boolean) -> Stream<T> {
    return pipe<T, T>(s, function(t: T) -> (T, boolean) {
        return (t, true)
    })
}

export function pipe<T, R>(s: Stream<T>, op: (T) -> (R, boolean)) -> Stream<R> {
    let it = function(fn: (R) -> boolean) {
    }
    return from_iterator<R>(it as IteratorFunc<R>)
}

export function reduce<T, U>(s: Stream<T>, identity: U, acc: (U, T) -> U) -> U {
    let mutable r: U = U::zero()
    r = identity
    s.iterate(function(t: T) -> boolean {
        r = acc(r, t)
        return true
    })
    return r
}

struct MyIterator {}

export function (MyIterator).iterate(fn: (integer) -> boolean) {
}

function main() {
    let mutable s = Stream<integer> {}
    s.it = MyIterator {}
    s = s.drop_while(function(i: integer) -> boolean {
        return false
    })
    reduce(s, nil, function(acc: [integer], e: integer) -> [integer] {
        return acc.appending(e)
    })
}
