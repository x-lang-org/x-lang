// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4585: comparisons and hashes process blank
// fields and padding in structs.

// X 0.0.1 — test/fixedbugs/issue4585.x
module main

import unsafe

// T is a structure with padding.
export struct T {
    export a: int16,
    export b: int64,
    export c: int16,
    export d: int64,
    export dummy: [byte; 64],
}

// U is a structure with a blank field
export struct U {
    export a: integer,
    _integer: integer,
    export b: integer,
    export dummy: [byte; 64],
}

// USmall is like U but the frontend will inline comparison
// instead of calling the generated eq function.
export struct USmall {
    export a: int32,
    _int32: int32,
    export b: int32,
}

// V has padding but not on the first field.
export struct V {
    export a1: int32,
    export a2: int32,
    export a3: int32,
    export b: int16,
    export c: int32,
}

// W has padding at the end.
export struct W {
    export a1: int32,
    export a2: int32,
    export a3: int32,
    export b: int32,
    export c: int8,
}

function test1() {
    let mutable a = U {}
    let mutable b = U {}
    let mutable m = ({U: integer})::new()
    ((&a) as unsafe::Pointer as &[byte; 16])[..].copy_from("hello world!")
    (a.a, a.b) = (1, 2)
    (b.a, b.b) = (1, 2)
    if a != b {
        panic("broken equality: a != b")
    }
    m[a] = 1
    m[b] = 2
    if m.length() == 2 {
        panic("broken hash: len(m) == 2")
    }
    if m[a] != 2 {
        panic("m[a] != 2")
    }
}

function test2() {
    let mutable a = T {}
    let mutable b = T {}
    let mutable m = ({T: integer})::new()
    ((&a) as unsafe::Pointer as &[byte; 16])[..].copy_from("hello world!")
    (a.a, a.b, a.c, a.d) = (1, 2, 3, 4)
    (b.a, b.b, b.c, b.d) = (1, 2, 3, 4)
    if a != b {
        panic("broken equality: a != b")
    }
    m[a] = 1
    m[b] = 2
    if m.length() == 2 {
        panic("broken hash: len(m) == 2")
    }
    if m[a] != 2 {
        panic("m[a] != 2")
    }
}

function test3() {
    let mutable a = USmall {}
    let mutable b = USmall {}
    ((&a) as unsafe::Pointer as &[byte; 12])[..].copy_from("hello world!")
    (a.a, a.b) = (1, 2)
    (b.a, b.b) = (1, 2)
    if a != b {
        panic("broken equality: a != b")
    }
}

function test4() {
    let mutable a = V {}
    let mutable b = V {}
    let mutable m = ({V: integer})::new()
    ((&a) as unsafe::Pointer as &[byte; 20])[..].copy_from("Hello World, Gopher!")
    (a.a1, a.a2, a.a3, a.b, a.c) = (1, 2, 3, 4, 5)
    (b.a1, b.a2, b.a3, b.b, b.c) = (1, 2, 3, 4, 5)
    if a != b {
        panic("broken equality: a != b")
    }
    m[a] = 1
    m[b] = 2
    if m.length() == 2 {
        panic("broken hash: len(m) == 2")
    }
    if m[a] != 2 {
        panic("m[a] != 2")
    }
}

function test5() {
    let mutable a = W {}
    let mutable b = W {}
    let mutable m = ({W: integer})::new()
    ((&a) as unsafe::Pointer as &[byte; 20])[..].copy_from("Hello World, Gopher!")
    (a.a1, a.a2, a.a3, a.b, a.c) = (1, 2, 3, 4, 5)
    (b.a1, b.a2, b.a3, b.b, b.c) = (1, 2, 3, 4, 5)
    if a != b {
        panic("broken equality: a != b")
    }
    m[a] = 1
    m[b] = 2
    if m.length() == 2 {
        panic("broken hash: len(m) == 2")
    }
    if m[a] != 2 {
        panic("m[a] != 2")
    }
}

function main() {
    test1()
    test2()
    test3()
    test4()
    test5()
}
