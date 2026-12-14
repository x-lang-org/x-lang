// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test various valid and invalid struct assignments and conversions.
// Does not compile.

// X 0.0.1 — test/convert2.x
module main

export interface I {
    private function m()
}

function _() {
    struct S {}
    struct T {}
    let mutable s = S {}
    let mutable t = T {}
    let u = struct {}
    s = s
    s = t
    s = u
    s = s as S
    s = t as S
    s = u as S
    t = u
    t = u as T
}

function _() {
    struct S {
        x: integer,
    }
    struct T {
        x: integer,
    }
    let mutable s = S {}
    let mutable t = T {}
    let u = struct { x: integer } {}
    s = s
    s = t
    s = u
    s = s as S
    s = t as S
    s = u as S
    t = u
    t = u as T
}

function _() {
    struct E {
        x: integer,
    }
    struct S {
        x: E,
    }
    struct T {
        x: E,
    }
    let mutable s = S {}
    let mutable t = T {}
    let u = struct { x: E } {}
    s = s
    s = t
    s = u
    s = s as S
    s = t as S
    s = u as S
    t = u
    t = u as T
}

function _() {
    struct S {
        x: struct { x: integer },
    }
    struct T {
        x: struct { x: integer },
    }
    let mutable s = S {}
    let mutable t = T {}
    let u = struct { x: struct { x: integer } } {}
    s = s
    s = t
    s = u
    s = s as S
    s = t as S
    s = u as S
    t = u
    t = u as T
}

function _() {
    struct E1 {
        x: integer,
    }
    struct E2 {
        x: integer,
    }
    struct S {
        x: E1,
    }
    struct T {
        x: E2,
    }
    let mutable s = S {}
    let mutable t = T {}
    let u = struct { x: E2 } {}
    s = s
    s = t
    s = u
    s = s as S
    s = t as S
    s = u as S
    t = u
    t = u as T
}

function _() {
    struct E {
        x: integer,
    }
    struct S {
        f: (struct { x: integer }) -> unit,
    }
    struct T {
        f: (struct { x: integer }) -> unit,
    }
    let mutable s = S {}
    let mutable t = T {}
    let u = struct { f: (E) -> unit } {}
    s = s
    s = t
    s = u
    s = s as S
    s = t as S
    s = u as S
    t = u
    t = u as T
}

function _() {
    struct S {}
    struct T {}
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct {} = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    struct S {
        x: integer,
    }
    struct T {
        x: integer,
    }
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct { x: integer } = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    struct E {
        x: integer,
    }
    struct S {
        x: E,
    }
    struct T {
        x: E,
    }
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct { x: E } = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    struct S {
        x: struct { x: integer },
    }
    struct T {
        x: struct { x: integer },
    }
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct { x: struct { x: integer } } = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    struct E1 {
        x: integer,
    }
    struct E2 {
        x: integer,
    }
    struct S {
        x: E1,
    }
    struct T {
        x: E2,
    }
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct { x: E2 } = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    struct E {
        x: integer,
    }
    struct S {
        f: (struct { x: integer }) -> unit,
    }
    struct T {
        f: (struct { x: integer }) -> unit,
    }
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct { f: (E) -> unit } = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    struct E {
        x: integer,
    }
    struct S {
        f: (&struct { x: integer }) -> unit,
    }
    struct T {
        f: (&struct { x: integer }) -> unit,
    }
    let mutable s: &S = nil
    let mutable t: &T = nil
    let u: &struct { f: (E) -> unit } = nil
    s = s
    s = t
    s = u
    s = s as &S
    s = t as &S
    s = u as &S
    t = u
    t = u as &T
}

function _() {
    let s: [byte] = nil
    _ = s as [byte; 4]
    _ = s as &[byte; 4]
    type A = [byte; 4]
    _ = s as A
    _ = s as &A
    type P = &[byte; 4]
    _ = s as P
    _ = s as &P
}
