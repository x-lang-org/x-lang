// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/uintptrescapes.dir/a.x
module a

import unsafe

function recurse(i: integer, mutable s: [byte]) -> byte {
    s[0] = i as byte
    if i == 0 {
        return s[i]
    } else {
        let a: [byte; 1024] = ([byte; 1024])::zero()
        let r = recurse(i - 1, a[..])
        return r + a[0]
    }
}

//x:uintptrescapes
export function f1(a: uintptr) {
    let s: [byte; 16] = ([byte; 16])::zero()
    recurse(4096, s[..])
    *(a as unsafe::Pointer as &integer) = 42
}

//x:uintptrescapes
export function f2(a: [uintptr]...) {
    let s: [byte; 16] = ([byte; 16])::zero()
    recurse(4096, s[..])
    *(a[0] as unsafe::Pointer as &integer) = 42
}

struct T {}

export function get_t() -> &T {
    return &T {}
}

//x:uintptrescapes
export function (&T).m1(a: uintptr) {
    let s: [byte; 16] = ([byte; 16])::zero()
    recurse(4096, s[..])
    *(a as unsafe::Pointer as &integer) = 42
}

//x:uintptrescapes
export function (&T).m2(a: [uintptr]...) {
    let s: [byte; 16] = ([byte; 16])::zero()
    recurse(4096, s[..])
    *(a[0] as unsafe::Pointer as &integer) = 42
}
