// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import os
import reflect

// Test that the struct field in anonunion.go was promoted.
let mutable v1: T

let v2 = v1.l

// Test that P, Q, and R all point to byte.
let v3 = Issue8478 { p: (nil as (&byte)), q: (nil as (&&byte)), r: (nil as (&&&byte)) }

// Test that N, A and B are fully defined
let v4 = N {}

let v5 = A {}

let v6 = B {}

// Test that S is fully defined
let v7 = S {}

// Test that #define'd type is fully defined
let mutable _ = Issue38649 { x: 0 }

// Test that prefixes do not cause duplicate field names.
let mutable _ = Issue48396 { fd: 1, bpf_fd: 2 }

function main() {
    let mutable pass = true
    let mutable bitfield_type = reflect::type_of(Bitfields {})
    let mutable check = function(mutable name: string) {
        let (_, mutable ok) = bitfield_type.field_by_name(name)
        if ok {
            fmt::fprintf(os::stderr, "found unexpected bitfields field %s\n", name)
            pass = false
        }
    }
    check("Short1")
    check("Short2")
    check("Short3")
    if not pass {
        os::exit(1)
    }
}
