// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49309.x
module main

function genfunc<T>(f: (T) -> unit) {
    let r: T = T::zero()
    f(r)
}

function myfunc(c: string) {
    test2(c)
}

//x:noinline
function test2(a: any) {
    _ = assert_as<string>(a)
}

function main() {
    genfunc(myfunc)
}
