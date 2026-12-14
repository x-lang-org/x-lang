// build -goexperiment arenas
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/arenas/smoke.x
module main

import arena
import log
import reflect

function main() {
    let mutable a = arena::new_arena()
    defer a.free()
    const I_VALUE = 10
    let mutable i = arena::new<integer>(a)
    *i = I_VALUE
    if *i != I_VALUE {
        log::fatalf("bad i value: got %d, want %d", *i, I_VALUE)
    }
    const WANT_LEN = 125
    const WANT_CAP = 1912
    let mutable sl = arena::make_slice<&integer>(a, WANT_LEN, WANT_CAP)
    if sl.length() != WANT_LEN {
        log::fatalf("bad arena slice length: got %d, want %d", sl.length(), WANT_LEN)
    }
    if sl.capacity() != WANT_CAP {
        log::fatalf("bad arena slice capacity: got %d, want %d", sl.capacity(), WANT_CAP)
    }
    sl = sl[..<sl.capacity()]
    for j in 0..<sl.length() {
        sl[j] = i
    }
    for j in 0..<sl.length() {
        if *sl[j] != I_VALUE {
            log::fatalf("bad sl[j] value: got %d, want %d", *sl[j], I_VALUE)
        }
    }
    let t = reflect::type_of(0 as integer)
    let v = reflect::arena_new(a, t)
    {
        let want = reflect::pointer_to(t)
        if v.type() != want {
            log::fatalf("unexpected type for arena-allocated value: got %s, want %s", v.type(), want)
        }
    }
    let mutable i2 = assert_as<&integer>(v.interface())
    *i2 = I_VALUE
    if *i2 != I_VALUE {
        log::fatalf("bad i2 value: got %d, want %d", *i2, I_VALUE)
    }
}
