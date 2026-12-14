// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that generic interface-interface comparisons resulting from
// value switch statements are handled correctly.

// X 0.0.1 — test/typeparam/issue53477.x
module main

function main() {
    f<X>(0)
}

export interface Mer<T> {
    function m(_: T)
}

export interface MNer<T> extends Mer<T> {
    function n()
}

export type X = integer

export function (X).m(_: X) {
}

export function (X).n() {
}

function f<T: MNer<T>>(t: T) {
    when t as Mer<T> is {
        t as MNer<T> => {
        }
        _ => {
            panic("FAIL")
        }
    }
}
