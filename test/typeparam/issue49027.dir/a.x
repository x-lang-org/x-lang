// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49027.dir/a.x
module a

export function conv(v: any) -> string {
    return conv_inner<string>(v)
}

function conv_inner<T>(v: any) -> T {
    return assert_as<T>(v)
}

export function conv2(v: any) -> (string, boolean) {
    return conv2_inner<string>(v)
}

function conv2_inner<T>(v: any) -> (T, boolean) {
    let (x, ok) = try_as<T>(v)
    return (x, ok)
}

export function conv3(v: any) -> string {
    return conv3_inner<string>(v)
}

function conv3_inner<T>(v: any) -> T {
    when v is {
        T as v => {
            return v
        }
        _ => {
            let z: T = T::zero()
            return z
        }
    }
}

export type Mystring = string

export function (Mystring).foo() {
}

export function conv4(v: interface { function foo() }) -> Mystring {
    return conv4_inner<Mystring>(v)
}

function conv4_inner<T: interface { function foo() }>(v: interface { function foo() }) -> T {
    when v is {
        T as v => {
            return v
        }
        _ => {
            let z: T = T::zero()
            return z
        }
    }
}
