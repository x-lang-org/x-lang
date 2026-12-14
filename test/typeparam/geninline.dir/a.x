// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/geninline.dir/a.x
module a

export interface IVal<T: Comparable> {
    private function check(want: T)
}

export struct Val<T: Comparable> {
    val: T,
}

//x:noinline
function (l: &Val<T>).check(want: T) {
    if l.val != want {
        panic("hi")
    }
}

export function test1() {
    let mutable l = Val<integer> {}
    if l.val != 0 {
        panic("hi")
    }
    _ = (&l) as IVal<integer>
}

export function test2() {
    let mutable l = Val<float> {}
    l.val = 3.0
    l.check(3 as float)
    _ = (&l) as IVal<float>
}

struct PrivateVal<T: Comparable> {
    val: T,
}

//x:noinline
function (l: &PrivateVal<T>).check(want: T) {
    if l.val != want {
        panic("hi")
    }
}

export struct Outer {
    val: PrivateVal<string>,
}

export function test3() {
    let mutable o = Outer {}
    o.val.check("")
    _ = (&o.val) as IVal<string>
}
