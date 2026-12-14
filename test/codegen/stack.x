// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/stack.x
module codegen

import runtime
import unsafe

// 386:"TEXT .*, [$]0-"
// amd64:"TEXT .*, [$]0-"
// arm:"TEXT .*, [$]-4-"
// arm64:"TEXT .*, [$]0-"
// mips:"TEXT .*, [$]-4-"
// ppc64x:"TEXT .*, [$]0-"
// s390x:"TEXT .*, [$]0-"
export function stack_store() -> integer {
    let mutable x: integer = 0
    return *(&x)
}

export struct T {
    export a: integer,
    export b: integer,
    export c: integer,
    export d: integer,
    x: integer,
    y: integer,
    z: integer,
}

// 386:"TEXT .*, [$]0-"
// amd64:"TEXT .*, [$]0-"
// arm:"TEXT .*, [$]0-" (spills return address)
// arm64:"TEXT .*, [$]0-"
// mips:"TEXT .*, [$]-4-"
// ppc64x:"TEXT .*, [$]0-"
// s390x:"TEXT .*, [$]0-"
export function zero_large_struct(mutable x: &T) {
    let t = T {}
    *x = t
}

// Notes:
// - 386 fails due to spilling a register
// amd64:"TEXT .*, [$]0-"
// arm:"TEXT .*, [$]0-" (spills return address)
// arm64:"TEXT .*, [$]0-"
// ppc64x:"TEXT .*, [$]0-"
// s390x:"TEXT .*, [$]0-"
// Note: that 386 currently has to spill a register.
export function keep_wanted(mutable t: &T) {
    *t = T { a: t.a, b: t.b, c: t.c, d: t.d }
}

// Notes:
// - 386 fails due to spilling a register
// - arm & mips fail due to softfloat calls
// amd64:"TEXT .*, [$]0-"
// arm64:"TEXT .*, [$]0-"
// ppc64x:"TEXT .*, [$]0-"
// s390x:"TEXT .*, [$]0-"
export function array_add64(a: [float; 4], b: [float; 4]) -> [float; 4] {
    return ([float; 4]) { a[0] + b[0], a[1] + b[1], a[2] + b[2], a[3] + b[3] }
}

// 386:"TEXT .*, [$]0-"
// amd64:"TEXT .*, [$]0-"
// arm:"TEXT .*, [$]0-" (spills return address)
// arm64:"TEXT .*, [$]0-"
// mips:"TEXT .*, [$]-4-"
// ppc64x:"TEXT .*, [$]0-"
// s390x:"TEXT .*, [$]0-"
export function array_init(i: integer, j: integer) -> [integer; 4] {
    return ([integer; 4]) { i, 0, j, 0 }
}

function check_asmout(b: [integer; 2]) -> integer {
    runtime::gc()
    return b[1]
}

// Check that simple functions get promoted to nosplit, even when
// they might panic in various ways. See issue 31219.
// amd64:"TEXT .*NOSPLIT.*"
export function might_panic(a: [integer], i: integer, j: integer, k: integer, s: integer) {
    _ = a[i]
    _ = a[i..<j]
    _ = a[i..<j].with_max_capacity(k)
    _ = i << s
    _ = i / j
}

// Put a defer in a loop, so second defer is not open-coded
export function defer_val() {
    {
        let mutable i = 0
        while i < 2 {
            defer function() {
            }()
            i += 1
        }
    }
    defer function() {
    }()
}

function spill_slot_reuse() {
    getp1()[nop_int()] = 0
    getp2()[nop_int()] = 0
}

// Check that no stack frame space is needed for simple slice initialization with underlying structure.
struct MySlice {
    array: unsafe::Pointer,
    len: integer,
    cap: integer,
}

// amd64:"TEXT .*, [$]0-"
function slice_init(base: uintptr) -> [uintptr] {
    const PTR_SIZE = 8
    let size = 4096 as uintptr
    let bitmap_size = size / PTR_SIZE / 8
    let elements = (bitmap_size / PTR_SIZE) as integer
    let mutable sl = MySlice {}
    sl = MySlice { array: (base + size - bitmap_size) as unsafe::Pointer, len: elements, cap: elements }
    return *((&sl) as unsafe::Pointer as &[uintptr])
}

//x:noinline
function nop_int() -> integer {
    return 0
}

//x:noinline
function getp1() -> &[integer; 4] {
    return nil
}

//x:noinline
function getp2() -> &[integer; 4] {
    return nil
}

// Store to an argument without read can be removed.
function store_arg(mutable a: [integer; 2]) {
    a[1] = 123
}
