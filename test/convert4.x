// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test conversion from slice to array pointer.

// X 0.0.1 — test/convert4.x
module main

function want_panic(fn: () -> unit, s: string) {
    defer function() {
        let err = recover()
        if err == nil {
            panic("expected panic")
        }
        {
            let got = (assert_as<Error>(err)).error()
            if got != s {
                panic("expected panic " + s + " got " + got)
            }
        }
    }()
    fn()
}

function main() {
    let mutable s = ([byte])::with_length_and_capacity(8, 10)
    for i in 0..<s.length() {
        s[i] = i as byte
    }
    {
        let mutable p = s as &[byte; 8]
        if &p[0] != &s[0] {
            panic("*[8]byte conversion failed")
        }
    }
    if s as [byte; 8] != *(s as &[byte; 8]) {
        panic("[8]byte conversion failed")
    }
    want_panic(function() {
        _ = s as &[byte; 9]
    }, "runtime error: cannot convert slice with length 8 to array or pointer to array with length 9")
    want_panic(function() {
        _ = s as [byte; 9]
    }, "runtime error: cannot convert slice with length 8 to array or pointer to array with length 9")
    let n: [byte] = nil
    {
        let p = n as &[byte; 0]
        if p != nil {
            panic("nil slice converted to *[0]byte should be nil")
        }
    }
    _ = n as [byte; 0]
    let z = ([byte])::with_length(0)
    {
        let p = z as &[byte; 0]
        if p == nil {
            panic("empty slice converted to *[0]byte should be non-nil")
        }
    }
    _ = z as [byte; 0]
    let p: &[byte] = nil
    want_panic(function() {
        _ = (*p) as [byte; 0]
    }, "runtime error: invalid memory address or nil pointer dereference")
    // Test with named types
    type Slice = [integer]
    type Int4 = [integer; 4]
    type PInt4 = &[integer; 4]
    let mutable ii = Slice::with_length(4)
    {
        let mutable p = ii as &Int4
        if &p[0] != &ii[0] {
            panic("*Int4 conversion failed")
        }
    }
    {
        let mutable p = ii as PInt4
        if &p[0] != &ii[0] {
            panic("PInt4 conversion failed")
        }
    }
}

let ss = ([string])::with_length(10)

let s5 = ss as &[string; 5]

let s10 = ss as &[string; 10]

let mutable ns: [string]

let ns0 = ns as &[string; 0]

let zs = ([string])::with_length(0)

let zs0 = zs as &[string; 0]

function init() {
    if &ss[0] != &s5[0] {
        panic("s5 conversion failed")
    }
    if &ss[0] != &s10[0] {
        panic("s5 conversion failed")
    }
    if ns0 != nil {
        panic("ns0 should be nil")
    }
    if zs0 == nil {
        panic("zs0 should not be nil")
    }
}
