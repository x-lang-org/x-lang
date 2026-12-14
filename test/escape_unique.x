// errorcheck -0 -m -l
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for unique.

// X 0.0.1 — test/escape_unique.x
module escape

import unique

export type T = string

function f1(s: string) -> unique::Handle<string> {
    return unique::make(s)
}

function f1a(s: [byte]) -> unique::Handle<string> {
    return unique::make(s as string)
}

function gen<S: string>(s: S) -> unique::Handle<S> {
    return unique::make(s)
}

function f2(s: T) -> unique::Handle<T> {
    return unique::make(s)
}

function f3(s: T) -> unique::Handle<T> {
    return gen(s)
}

struct Pair {
    s1: string,
    s2: string,
}

function f4(s1: string, s2: string) -> unique::Handle<Pair> {
    return unique::make(Pair { s1: s1, s2: s2 })
}

struct ViaInterface {
    s: any,
}

function f5(s: string) -> unique::Handle<ViaInterface> {
    return unique::make(ViaInterface { s: s })
}

let mutable sink: any

function f6(s: string) -> unique::Handle<string> {
    sink = s
    return unique::make(s)
}

function f6a(s: [byte]) -> unique::Handle<string> {
    sink = s
    return unique::make(s as string)
}
