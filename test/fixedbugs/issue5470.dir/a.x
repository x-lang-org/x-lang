// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5470.dir/a.x
module a

export interface Foo {
    function hi() -> string
}

export function test1() -> Foo {
    return Tst1::new()
}

type Tst1 = {string: boolean}

export function (r: Tst1).hi() -> string {
    return "Hi!"
}

export function test2() -> Foo {
    return Tst2::with_length(0)
}

type Tst2 = [string]

export function (r: Tst2).hi() -> string {
    return "Hi!"
}

export function test3() -> Foo {
    return Tst3::new()
}

type Tst3 = Channel<string>

export function (r: Tst3).hi() -> string {
    return "Hi!"
}
