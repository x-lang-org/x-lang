// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15838.dir/a.x
module a

export function f1() {
    label 'l:
    jump 'l
}

export function f2() {
    label 'l:
    loop {
        break 'l
    }
}

export function f3() {
    label 'l:
    loop {
        continue 'l
    }
}

export function f4() {
    when {
        true => {
        }
        _ => {
        }
    }
}

export struct T {}

export function (T).m1() {
    label 'l:
    jump 'l
}

export function (T).m2() {
    label 'l:
    loop {
        break 'l
    }
}

export function (T).m3() {
    label 'l:
    loop {
        continue 'l
    }
}

export function (T).m4() {
    when {
        true => {
        }
        _ => {
        }
    }
}
