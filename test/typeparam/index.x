// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/index.x
module main

import fmt

// index returns the index of x in s, or -1 if not found.
export function index<T: Comparable>(s: [T], x: T) -> integer {
    for (i, v) in s {
        if v == x {
            return i
        }
    }
    return -1
}

struct Obj {
    x: integer,
}

struct Obj2 {
    x: int8,
    y: float,
}

struct Obj3 {
    x: int64,
    y: int8,
}

struct Inner {
    y: int64,
    z: int32,
}

struct Obj4 {
    x: int32,
    s: Inner,
}

function main() {
    let want = 2
    let vec1 = ["ab", "cd", "ef"]
    {
        let got = index(vec1, "ef")
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let vec2: [byte] = ['c', '6', '@']
    {
        let got = index(vec2, '@')
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let vec3: [&Obj] = [&Obj { x: 2 }, &Obj { x: 42 }, &Obj { x: 1 }]
    {
        let got = index(vec3, vec3[2])
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let vec4: [Obj2] = [Obj2 { x: 2, y: 3.0 }, Obj2 { x: 3, y: 4.0 }, Obj2 { x: 4, y: 5.0 }]
    {
        let got = index(vec4, vec4[2])
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let vec5: [Obj3] = [Obj3 { x: 2, y: 3 }, Obj3 { x: 3, y: 4 }, Obj3 { x: 4, y: 5 }]
    {
        let got = index(vec5, vec5[2])
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let vec6: [Obj4] = [Obj4 { x: 2, s: Inner { y: 3, z: 4 } }, Obj4 { x: 3, s: Inner { y: 4, z: 5 } }, Obj4 { x: 4, s: Inner { y: 5, z: 6 } }]
    {
        let got = index(vec6, vec6[2])
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
}
