// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/valimp.dir/a.x
module a

export struct Value<T> {
    val: T,
}

//x:noinline
export function get<T>(v: &Value<T>) -> T {
    return v.val
}

//x:noinline
export function set<T>(mutable v: &Value<T>, val: T) {
    v.val = val
}

//x:noinline
export function (mutable v: &Value<T>).set(val: T) {
    v.val = val
}

//x:noinline
export function (v: &Value<T>).get() -> T {
    return v.val
}
