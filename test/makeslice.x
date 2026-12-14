// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/makeslice.x
module main

import strings
import unsafe

function main() {
    let n = -1
    test_ints(n as uint64)
    test_bytes(n as uint64)
    let t: &byte = nil
    if unsafe::sizeof(t) == 8 {
        test_ints(1 << 59)
        test_ints((1 << 63) - 1)
        test_ints((1 << 64) - 1)
        test_bytes((1 << 64) - 1)
    } else {
        test_ints((1 << 31) - 1)
        test_ints((1 << 32) - 1)
        test_bytes((1 << 32) - 1)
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

function test_ints(n: uint64) {
    test_make_ints(n)
    test_make_copy_ints(n)
    test_make_in_append_ints(n)
}

function test_bytes(n: uint64) {
    test_make_bytes(n)
    test_make_copy_bytes(n)
    test_make_in_append_bytes(n)
}

// Test make panics for given length or capacity n.
function test_make_ints(n: uint64) {
    type T = [integer]
    should_panic("len out of range", function() {
        _ = T::with_length(n as integer)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as integer)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as uint)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as uint)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as int64)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as int64)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as uint64)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as uint64)
    })
}

function test_make_bytes(n: uint64) {
    type T = [byte]
    should_panic("len out of range", function() {
        _ = T::with_length(n as integer)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as integer)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as uint)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as uint)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as int64)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as int64)
    })
    should_panic("len out of range", function() {
        _ = T::with_length(n as uint64)
    })
    should_panic("cap out of range", function() {
        _ = T::with_capacity(n as uint64)
    })
}

// Test make+copy panics since the gc compiler optimizes these
// to runtime.makeslicecopy calls.
function test_make_copy_ints(n: uint64) {
    type T = [integer]
    let c = T::with_length(8)
    should_panic("len out of range", function() {
        let x = T::with_length(n as integer)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as integer)
        x.copy_from(c)
    })
    should_panic("len out of range", function() {
        let x = T::with_length(n as uint)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as uint)
        x.copy_from(c)
    })
    should_panic("len out of range", function() {
        let x = T::with_length(n as int64)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as int64)
        x.copy_from(c)
    })
    should_panic("len out of range", function() {
        let x = T::with_length(n as uint64)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as uint64)
        x.copy_from(c)
    })
}

function test_make_copy_bytes(n: uint64) {
    type T = [byte]
    let c = T::with_length(8)
    should_panic("len out of range", function() {
        let x = T::with_length(n as integer)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as integer)
        x.copy_from(c)
    })
    should_panic("len out of range", function() {
        let x = T::with_length(n as uint)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as uint)
        x.copy_from(c)
    })
    should_panic("len out of range", function() {
        let x = T::with_length(n as int64)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as int64)
        x.copy_from(c)
    })
    should_panic("len out of range", function() {
        let x = T::with_length(n as uint64)
        x.copy_from(c)
    })
    should_panic("cap out of range", function() {
        let x = T::with_capacity(n as uint64)
        x.copy_from(c)
    })
}

// Test make in append panics for int slices since the gc compiler optimizes makes in appends.
function test_make_in_append_ints(n: uint64) {
    type T = [integer]
    for length in [0, 1] {
        let t = T::with_length(length)
        should_panic("len out of range", function() {
            _ = t.extend(T::with_length(n as integer))
        })
        should_panic("cap out of range", function() {
            _ = t.extend(T::with_capacity(n as integer))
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

function test_make_in_append_bytes(n: uint64) {
    type T = [byte]
    for length in [0, 1] {
        let t = T::with_length(length)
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
    }
}
