// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

// allocateStack extends the stack so that stack copying doesn't
// confuse the msan data structures.
//
//x:noinline
function allocate_stack(mutable i: integer) -> integer {
    if i == 0 {
        return i
    }
    return allocate_stack(i - 1)
}

// F1 marks a chunk of stack as uninitialized.
// C.f returns an uninitialized struct on the stack, so msan will mark
// the stack as uninitialized.
//
//x:noinline
export function f1() -> uintptr {
    let mutable s = C::f()
    return (s.a[0] as uintptr)
}

// F2 allocates a struct on the stack and converts it to an empty interface,
// which will call msanread and see that the data appears uninitialized.
//
//x:noinline
export function f2() -> any {
    return C::S {}
}

function poison_stack(mutable i: integer) -> integer {
    if i == 0 {
        return (f1() as integer)
    }
    f1()
    let mutable r = poison_stack(i - 1)
    f2()
    return r
}

function main() {
    allocate_stack(16384)
    poison_stack(128)
}
