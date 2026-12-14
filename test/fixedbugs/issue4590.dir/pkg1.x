// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4590.dir/pkg1.x
module pkg1

export interface A {
    function write() -> Error
}

export interface B {
    function hello()
    private function world()
}

export struct C {}

export function (c: C).write() -> Error {
    return nil
}

export let t = struct { export a: A } { a: nil }

export let u = struct { export b: B } { b: nil }

export let v: A = Anon_pkg1_0 { c: nil }

export let w = nil as interface { function write() -> Error; function hello() }

struct Anon_pkg1_0 {
    export c: &C,
}

export function (self_recv: Anon_pkg1_0).write() -> Error {
    return self_recv.c.write()
}
