// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug336.x
module main

export struct T1 {
    export next: &T2,
}

export type T2 = T1

export struct T3 {
    export next: &T4,
}

export type T4 = T5

export type T5 = T6

export type T6 = T7

export type T7 = T8

export type T8 = T9

export type T9 = T3

export struct T10 {
    x: struct { y: &&&struct { z: &struct { export next: &T11 } } },
}

export type T11 = T10

export struct T12 {
    export f1: &T15,
    export f2: &T13,
    export f3: &T16,
}

export type T13 = T14

export type T14 = T15

export type T15 = T16

export type T16 = T17

export type T17 = T12

// issue 1672
export type T18 = &[T19; 10]

export type T19 = T18

function main() {
    _ = &T1 { next: &T2 {} }
    _ = &T2 { next: &T2 {} }
    _ = &T3 { next: &T4 {} }
    _ = &T4 { next: &T4 {} }
    _ = &T5 { next: &T4 {} }
    _ = &T6 { next: &T4 {} }
    _ = &T7 { next: &T4 {} }
    _ = &T8 { next: &T4 {} }
    _ = &T9 { next: &T4 {} }
    _ = &T12 { f1: &T15 {}, f2: &T13 {}, f3: &T16 {} }
    let mutable tn = struct { export next: &T11 } {}
    let mutable tz = struct { z: &struct { export next: &T11 } } {}
    let mutable tpz: &struct { z: &struct { export next: &T11 } } = nil
    let mutable tppz: &&struct { z: &struct { export next: &T11 } } = nil
    let mutable tpppz: &&&struct { z: &struct { export next: &T11 } } = nil
    let mutable ty = struct { y: &&&struct { z: &struct { export next: &T11 } } } {}
    tn.next = &T11 {}
    tz.z = &tn
    tpz = &tz
    tppz = &tpz
    tpppz = &tppz
    ty.y = tpppz
    _ = &T10 { x: ty }
    let t19s = &([T19; 10])::zero()
    _ = t19s as T18
}
