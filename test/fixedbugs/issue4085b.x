// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4085b.x
module main

import strings
import unsafe

export type T = [integer]

function main() {
    let mutable n = -1
    should_panic("len out of range", function() {
        _ = T::with_length(n)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as int64)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as int64)
    })
    test_make_in_append(n)
    let t: &byte = nil
    if unsafe::sizeof(t) == 8 {
        let mutable n2: int64 = 1 << 59
        should_panic("len out of range", function() {
            _ = T::with_length(n2 as integer)
        })
        should_panic("cap out of range", function() {
            _ = T::with_capacity(n2 as integer)
        })
        test_make_in_append(n2 as integer)
        n2 = (1 << 63) - 1
        should_panic("len out of range", function() {
            _ = T::with_length(n2 as integer)
        })
        should_panic("cap out of range", function() {
            _ = T::with_capacity(n2 as integer)
        })
        test_make_in_append(n2 as integer)
        let x: uint64 = (1 << 64) - 1
        should_panic("len out of range", function() {
            _ = ([byte])::with_length(x)
        })
        should_panic("cap out of range", function() {
            _ = T::with_capacity(x)
        })
        test_make_in_append(x as integer)
    } else {
        n = (1 << 31) - 1
        should_panic("len out of range", function() {
            _ = T::with_length(n)
        })
        should_panic("cap out of range", function() {
            _ = T::with_capacity(n)
        })
        should_panic("len out of range", function() {
            _ = T::with_length(n as int64)
        })
        should_panic("cap out of range", function() {
            _ = T::with_capacity(n as int64)
        })
        test_make_in_append(n)
        let x: uint64 = (1 << 32) - 1
        should_panic("len out of range", function() {
            _ = ([byte])::with_length(x)
        })
        should_panic("cap out of range", function() {
            _ = T::with_capacity(x)
        })
        test_make_in_append(x as integer)
    }
}

function should_panic(str: string, f: () -> unit) {
    defer function() {
        let err = recover()
        if err == nil {
            panic("did not panic")
        }
        let s = (assert_as<Error>(err)).error()
        if not strings::contains(s, str) {
            panic("got panic " + s + ", want " + str)
        }
    }()
    f()
}

// Test make in append panics since the gc compiler optimizes makes in appends.
function test_make_in_append(n: integer) {
    let lengths = [0, 1]
    for length in lengths {
        let t = T::with_length(length)
        should_panic("len out of range", function() {
            _ = t.extend(T::with_length(n))
        })
        should_panic("cap out of range", function() {
            _ = t.extend(T::with_capacity(n))
        })
        should_panic("len out of range", function() {
            _ = t.extend(T::with_length(n as int64))
        })
        should_panic("cap out of range", function() {
            _ = t.extend(T::with_capacity(n as int64))
        })
        should_panic("len out of range", function() {
            _ = t.extend(T::with_length(n as uint64))
        })
        should_panic("cap out of range", function() {
            _ = t.extend(T::with_capacity(n as uint64))
        })
        should_panic("len out of range", function() {
            _ = t.extend(T::with_length(n as integer))
        })
        should_panic("cap out of range", function() {
            _ = t.extend(T::with_capacity(n as integer))
        })
        should_panic("len out of range", function() {
            _ = t.extend(T::with_length(n as uint))
        })
        should_panic("cap out of range", function() {
            _ = t.extend(T::with_capacity(n as uint))
        })
    }
}
