// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file is used to generate an object file which
// serves as test file for gcimporter_test.go.
//
// Function bodies are never read, so panics are used
// for brevity. Struct contents are also never filled
// in.

module genmeth

// monads
export struct Either<A, B> {
}

export function (mutable self_recv: Either<A, B>).a() -> A {
    panic(42)
}

export function (mutable self_recv: Either<A, B>).b() -> B {
    panic(42)
}

export struct Option<T> {
}

export function (mutable self_recv: Option<T>).get() -> T {
    panic(42)
}

export function (mutable self_recv: Option<T>).get_or_default<U>(mutable u: U) -> Either<T, U> {
    panic(42)
}

export function (mutable self_recv: Option<T>).map_if_present<U>(mutable f: (T) -> U) -> Option<U> {
    panic(42)
}

// pointer receiver
export struct Box<P> {
}

export function (mutable self_recv: &Box<P>).get() -> P {
    panic(42)
}

export function (mutable self_recv: &Box<P>).set(mutable p: P) {
    panic(42)
}

// streaming
export type List<E> = [E]

export function (mutable self_recv: List<E>).map<R>(mutable f: (E) -> R) -> List<R> {
    panic(42)
}

export function (mutable self_recv: List<E>).flat_map<R>(mutable f: (E) -> List<R>) -> List<R> {
    panic(42)
}

export function (mutable self_recv: List<E1>).zip<E2, R>(mutable l: List<E2>, mutable f: (E1, E2) -> R) -> List<R> {
    panic(42)
}

export struct Pair<A, B> {
}

export type BiList<A, B> = List<Pair<A, B>>

export function (mutable self_recv: BiList<A, B>).flip() -> BiList<B, A> {
    panic(42)
}

export function (mutable self_recv: BiList<A, B>).map_keys<R>(mutable f: (A) -> R) -> BiList<R, B> {
    panic(42)
}

export function (mutable self_recv: BiList<A, B>).map_values<R>(mutable f: (B) -> R) -> BiList<A, R> {
    panic(42)
}

export function (mutable self_recv: BiList<A, B>).flat_map_values<R>(mutable f: (B) -> List<R>) -> BiList<A, R> {
    panic(42)
}

export function (mutable self_recv: BiList<A, B>).map_entries<K, V>(mutable f: (Pair<A, B>) -> Pair<K, V>) -> BiList<K, V> {
    panic(42)
}

export type OrderedList<E: Comparable> = [E]

export function (mutable self_recv: OrderedList<E>).min() -> Option<E> {
    panic(42)
}

export function (mutable self_recv: OrderedList<E>).max() -> Option<E> {
    panic(42)
}
