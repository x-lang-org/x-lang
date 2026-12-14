// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14164.dir/a.x
module a

// f is an exported function, small enough to be inlined.
// It defines a local interface with an unexported method
// f, which will appear with a package-qualified method
// name in the export data.
export function f(x: any) -> boolean {
    let (_, ok) = try_as<interface { private function f() }>(x)
    return ok
}

// Like F but with the unexported interface method f
// defined via an embedded interface t. The compiler
// always flattens embedded interfaces so there should
// be no difference between F and G. Alas, currently
// G is not inlineable (at least via export data), so
// the issue is moot, here.
export function g(x: any) -> boolean {
    interface T0 {
        private function f()
    }
    let (_, ok) = try_as<interface { T0 }>(x)
    return ok
}

// Like G but now the embedded interface is declared
// at package level. This function is inlineable via
//export data. The export data representation is like
// for F.
export function h(x: any) -> boolean {
    let (_, ok) = try_as<interface { T1 }>(x)
    return ok
}

interface T1 {
    private function f()
}
