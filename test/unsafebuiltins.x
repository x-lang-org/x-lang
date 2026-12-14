// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/unsafebuiltins.x
module main

import math
import unsafe

const MAX_UINTPTR = 1 << (8 * unsafe::sizeof(0 as uintptr))

function main() {
    let mutable p: [byte; 10] = ([byte; 10])::zero()
    {
        let p1 = (&p[1]) as unsafe::Pointer
        assert(unsafe::add(p1, 1) == (&p[2]) as unsafe::Pointer)
        assert(unsafe::add(p1, -1) == (&p[0]) as unsafe::Pointer)
    }
    {
        let mutable s = unsafe::slice(&p[0], p.length())
        assert(&s[0] == &p[0])
        assert(s.length() == p.length())
        assert(s.capacity() == p.length())
        assert(unsafe::slice(nil as &integer, 0) == nil)
        must_panic(function() {
            _ = unsafe::slice(nil as &integer, 1)
        })
        let neg: integer = -1
        must_panic(function() {
            _ = unsafe::slice(&byte::zero(), neg)
        })
        let too_big: uint64 = math::MAX_UINT64
        must_panic(function() {
            _ = unsafe::slice(&byte::zero(), too_big)
        })
        must_panic(function() {
            _ = unsafe::slice(&uint64::zero(), MAX_UINTPTR / 8)
        })
        must_panic(function() {
            _ = unsafe::slice(&uint64::zero(), MAX_UINTPTR / 8 + 1)
        })
        let last = (~(0 as uintptr)) as unsafe::Pointer as &byte
        _ = unsafe::slice(last, 1)
        must_panic(function() {
            _ = unsafe::slice(last, 2)
        })
    }
    {
        let s = unsafe::string(&p[0], p.length())
        assert(s == p[..] as string)
        assert(s.length() == p.length())
        assert(unsafe::string(nil, 0) == "")
        must_panic(function() {
            _ = unsafe::string(nil, 1)
        })
        let neg: integer = -1
        must_panic(function() {
            _ = unsafe::string(&byte::zero(), neg)
        })
        let too_big: uint64 = math::MAX_UINT64
        must_panic(function() {
            _ = unsafe::string(&byte::zero(), too_big)
        })
        let last = (~(0 as uintptr)) as unsafe::Pointer as &byte
        _ = unsafe::string(last, 1)
        must_panic(function() {
            _ = unsafe::string(last, 2)
        })
    }
    {
        let s = "string"
        assert(unsafe::slice(unsafe::string_data(s), s.length()) as string == s)
    }
    {
        let s = "slice" as [byte]
        assert(unsafe::string(unsafe::slice_data(s), s.length()) == s as string)
    }
}

function assert(ok: boolean) {
    if not ok {
        panic("FAIL")
    }
}

function must_panic(f: () -> unit) {
    defer function() {
        assert(recover() != nil)
    }()
    f()
}
