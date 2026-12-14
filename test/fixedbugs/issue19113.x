// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19113.x
module main

import reflect

let tests: [any] = [function(x: integer, s: integer) -> integer {
    return x << s
}, function(x: integer, s: int64) -> integer {
    return x << s
}, function(x: integer, s: int32) -> integer {
    return x << s
}, function(x: integer, s: int16) -> integer {
    return x << s
}, function(x: integer, s: int8) -> integer {
    return x << s
}, function(x: integer, s: integer) -> integer {
    return x >> s
}, function(x: integer, s: int64) -> integer {
    return x >> s
}, function(x: integer, s: int32) -> integer {
    return x >> s
}, function(x: integer, s: int16) -> integer {
    return x >> s
}, function(x: integer, s: int8) -> integer {
    return x >> s
}, function(x: uint, s: integer) -> uint {
    return x << s
}, function(x: uint, s: int64) -> uint {
    return x << s
}, function(x: uint, s: int32) -> uint {
    return x << s
}, function(x: uint, s: int16) -> uint {
    return x << s
}, function(x: uint, s: int8) -> uint {
    return x << s
}, function(x: uint, s: integer) -> uint {
    return x >> s
}, function(x: uint, s: int64) -> uint {
    return x >> s
}, function(x: uint, s: int32) -> uint {
    return x >> s
}, function(x: uint, s: int16) -> uint {
    return x >> s
}, function(x: uint, s: int8) -> uint {
    return x >> s
}]

function main() {
    for t in tests {
        run_test(reflect::value_of(t))
    }
}

function run_test(f: reflect::Value) {
    let xt = f.type().in(0)
    let st = f.type().in(1)
    for x in [1, 0, -1] {
        for s in [-99, -64, -63, -32, -31, -16, -15, -8, -7, -1, 0, 1, 7, 8, 15, 16, 31, 32, 63, 64, 99] {
            let args: [reflect::Value] = [reflect::value_of(x).convert(xt), reflect::value_of(s).convert(st)]
            if s < 0 {
                should_panic(function() {
                    f.call(args)
                })
            } else {
                f.call(args)
            }
        }
    }
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("did not panic")
        }
    }()
    f()
}
