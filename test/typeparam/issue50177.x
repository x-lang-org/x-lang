// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50177.x
module main

import fmt

export type Fn<T> = (T) -> unit

export type FnErr<T> = (T) -> Error

// Test that local generic types across functions don't conflict, and they also don't
// conflict with local non-generic types and local variables.
function caller0() {
    struct X<T> {
        fn: Fn<integer>,
    }
    let x = X<integer> { fn: function(v: integer) {
        fmt::println(v)
    } }
    x.fn(0)
}

function caller1(val: integer) {
    struct X<T> {
        fn: FnErr<integer>,
    }
    let x = X<integer> { fn: function(v: integer) -> Error {
        fmt::println(v)
        return nil
    } }
    x.fn(0)
}

function caller1a(val: integer) {
    struct X {
        fn: (float) -> Error,
    }
    let x = X { fn: function(v: float) -> Error {
        fmt::println(v)
        return nil
    } }
    x.fn(3.2 as float)
}

function caller1b(val: integer) {
    struct Y {
        fn: (float) -> Error,
    }
    let x = Y { fn: function(v: float) -> Error {
        fmt::println(v)
        return nil
    } }
    x.fn(3.2 as float)
}

// Test that local generic types within different if clauses don't conflict.
function caller2(val: integer) {
    if val > 2 {
        struct X<T> {
            fn: (integer) -> float,
        }
        let x = X<integer> { fn: function(v: integer) -> float {
            fmt::println(v)
            return 1.5
        } }
        x.fn(0)
    } else {
        struct X<T> {
            fn: (integer) -> integer,
        }
        let x = X<integer> { fn: function(v: integer) -> integer {
            fmt::println(v)
            return 5
        } }
        x.fn(0)
    }
}

// Test that local generic types within different cases don't conflict with each
// other or with local non-generic types or local variables.
function caller3(val: integer) {
    when val is {
        0 => {
            struct X<T> {
                fn: (integer) -> float,
            }
            let x = X<integer> { fn: function(v: integer) -> float {
                fmt::println(v)
                return 1.5
            } }
            x.fn(0)
        }
        1 => {
            struct X<T> {
                fn: (integer) -> integer,
            }
            let x = X<integer> { fn: function(v: integer) -> integer {
                fmt::println(v)
                return 5
            } }
            x.fn(0)
        }
        2 => {
            struct X {
                fn: (integer) -> boolean,
            }
            let x = X { fn: function(v: integer) -> boolean {
                fmt::println(v)
                return false
            } }
            x.fn(0)
        }
        3 => {
            struct Y {
                fn: (integer) -> boolean,
            }
            let x_1 = Y { fn: function(v: integer) -> boolean {
                fmt::println(v)
                return false
            } }
            x_1.fn(0)
        }
    }
}
