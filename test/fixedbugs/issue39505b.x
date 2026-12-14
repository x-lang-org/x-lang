// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue39505b.x
module main

function main() {
    let ff: [() -> unit] = [
        lt_f1, lt_f2, lt_f3, lt_f4, lt_f5, lt_f6, lt_f7, lt_f8, lt_f9, gt_f1, gt_f2, gt_f3, le_f1,
        le_f2, le_f3, ge_f1, ge_f2, ge_f3
    ]
    for f in ff {
        f()
    }
}

function lt_f1() {
    const C = 1
    let mutable a = 0
    let v: &integer = &a
    if *v - C < (nil as [integer]).length() {
    } else {
        panic("bad")
    }
}

function lt_f2() {
    const C = 10
    let mutable a = 0
    let v: &integer = &a
    if *v + C < (nil as [integer]).length() {
        panic("bad")
    }
}

function lt_f3() {
    const C = -10
    let mutable a = 0
    let v: &integer = &a
    if (*v | 0xff) + C < (nil as [integer]).length() {
        panic("bad")
    }
}

function lt_f4() {
    const C = 10
    let mutable a = 0
    let v: &integer = &a
    if (*v | 0x0f) + C < (nil as [integer]).length() {
        panic("bad")
    }
}

function lt_f5() {
    const C: int32 = 1
    let mutable a: int32 = 0
    let v: &int32 = &a
    if *v - C < (nil as [int32]).length() as int32 {
    } else {
        panic("bad")
    }
}

function lt_f6() {
    const C: int32 = 10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if *v + C < (nil as [int32]).length() as int32 {
        panic("bad")
    }
}

function lt_f7() {
    const C: int32 = -10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if (*v | 0xff) + C < (nil as [integer]).length() as int32 {
        panic("bad")
    }
}

function lt_f8() {
    const C: int32 = 10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if (*v | 0x0f) + C < (nil as [integer]).length() as int32 {
        panic("bad")
    }
}

function lt_f9() {
    const C: int32 = -10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if (*v | 0x0a) + C < (nil as [integer]).length() as int32 {
        panic("bad")
    }
}

function gt_f1() {
    const C = 1
    let mutable a = 0
    let v: &integer = &a
    if (nil as [integer]).length() > *v - C {
    } else {
        panic("bad")
    }
}

function gt_f2() {
    const C = 10
    let mutable a = 0
    let v: &integer = &a
    if (nil as [integer]).length() > (*v | 0x0f) + C {
        panic("bad")
    }
}

function gt_f3() {
    const C: int32 = 10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if (nil as [integer]).length() as int32 > (*v | 0x0f) + C {
        panic("bad")
    }
}

function le_f1() {
    const C = -10
    let mutable a = 0
    let v: &integer = &a
    if (*v | 0xff) + C <= (nil as [integer]).length() {
        panic("bad")
    }
}

function le_f2() {
    const C = 0xf
    let mutable a = 0
    let v: &integer = &a
    if (*v | 0xf) - C <= (nil as [integer]).length() {
    } else {
        panic("bad")
    }
}

function le_f3() {
    const C: int32 = -10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if (*v | 0xff) + C <= (nil as [integer]).length() as int32 {
        panic("bad")
    }
}

function ge_f1() {
    const C = -10
    let mutable a = 0
    let v: &integer = &a
    if (nil as [integer]).length() >= (*v | 0xff) + C {
        panic("bad")
    }
}

function ge_f2() {
    const C: int32 = 10
    let mutable a: int32 = 0
    let v: &int32 = &a
    if (nil as [integer]).length() as int32 >= (*v | 0x0f) + C {
        panic("bad")
    }
}

function ge_f3() {
    const C = -10
    let mutable a = 0
    let v: &integer = &a
    if (nil as [integer]).length() >= (*v | 0x0a) + C {
    } else {
        panic("bad")
    }
}
