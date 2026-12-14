// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58341.x
module p

export struct S<T: Comparable> {
    m: {T: T},
}

export function (s: S<T>).m1(node: T) {
    defer s.m.remove(node)
}

export function (s: S<T>).m2(node: T) {
    defer function() {
        s.m.remove(node)
    }()
}

export function (s: S<T>).m3(node: T) {
    defer f(s.m, node)
}

//x:noinline
function f<T: Comparable>(_: {T: T}, _: T) {
}
