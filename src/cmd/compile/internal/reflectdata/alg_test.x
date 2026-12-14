// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/reflectdata/alg_test.go
module reflectdata_test

import testing

export function benchmark_eq_array_of_strings5(b: &testing::B) {
    let mutable a: [string; 5] = ([string; 5])::zero()
    let mutable c: [string; 5] = ([string; 5])::zero()
    {
        let mutable i = 0
        while i < 5 {
            a[i] = "aaaa"
            c[i] = "cccc"
            i += 1
        }
    }
    {
        let mutable j = 0
        while j < b.n {
            _ = a == c
            j += 1
        }
    }
}

export function benchmark_eq_array_of_strings64(b: &testing::B) {
    let mutable a: [string; 64] = ([string; 64])::zero()
    let mutable c: [string; 64] = ([string; 64])::zero()
    {
        let mutable i = 0
        while i < 64 {
            a[i] = "aaaa"
            c[i] = "cccc"
            i += 1
        }
    }
    {
        let mutable j = 0
        while j < b.n {
            _ = a == c
            j += 1
        }
    }
}

export function benchmark_eq_array_of_strings1024(b: &testing::B) {
    let mutable a: [string; 1024] = ([string; 1024])::zero()
    let mutable c: [string; 1024] = ([string; 1024])::zero()
    {
        let mutable i = 0
        while i < 1024 {
            a[i] = "aaaa"
            c[i] = "cccc"
            i += 1
        }
    }
    {
        let mutable j = 0
        while j < b.n {
            _ = a == c
            j += 1
        }
    }
}

export function benchmark_eq_array_of_floats5(b: &testing::B) {
    let a: [float32; 5] = ([float32; 5])::zero()
    let c: [float32; 5] = ([float32; 5])::zero()
    {
        let mutable i = 0
        while i < b.n {
            _ = a == c
            i += 1
        }
    }
}

export function benchmark_eq_array_of_floats64(b: &testing::B) {
    let a: [float32; 64] = ([float32; 64])::zero()
    let c: [float32; 64] = ([float32; 64])::zero()
    {
        let mutable i = 0
        while i < b.n {
            _ = a == c
            i += 1
        }
    }
}

export function benchmark_eq_array_of_floats1024(b: &testing::B) {
    let a: [float32; 1024] = ([float32; 1024])::zero()
    let c: [float32; 1024] = ([float32; 1024])::zero()
    {
        let mutable i = 0
        while i < b.n {
            _ = a == c
            i += 1
        }
    }
}

export function benchmark_eq_array_of_structs_eq(mutable b: &testing::B) {
    struct T2 {
        a: string,
        b: integer,
    }
    const SIZE = 1024
    let str1 = "foobar"
    let mutable a: [T2; SIZE] = ([T2; 1024])::zero()
    let mutable c: [T2; SIZE] = ([T2; 1024])::zero()
    {
        let mutable i = 0
        while i < SIZE {
            a[i].a = str1
            c[i].a = str1
            i += 1
        }
    }
    b.reset_timer()
    {
        let mutable j = 0
        while j < b.n {
            _ = a == c
            j += 1
        }
    }
}

export function benchmark_eq_array_of_structs_not_eq(mutable b: &testing::B) {
    struct T2 {
        a: string,
        b: integer,
    }
    const SIZE = 1024
    let str1 = "foobar"
    let str2 = "foobarz"
    let mutable a: [T2; SIZE] = ([T2; 1024])::zero()
    let mutable c: [T2; SIZE] = ([T2; 1024])::zero()
    {
        let mutable i = 0
        while i < SIZE {
            a[i].a = str1
            c[i].a = str1
            i += 1
        }
    }
    c[c.length() - 1].a = str2
    b.reset_timer()
    {
        let mutable j = 0
        while j < b.n {
            _ = a == c
            j += 1
        }
    }
}

const SIZE = 16

export struct T1 {
    a: [byte; SIZE],
}

export function benchmark_eq_struct(b: &testing::B) {
    let mutable x = T1 {}
    let mutable y = T1 {}
    x.a = ([byte; SIZE]) { 1, 2, 3, 4, 5, 6, 7, 8 }
    y.a = ([byte; SIZE]) { 2, 3, 4, 5, 6, 7, 8, 9 }
    {
        let mutable i = 0
        while i < b.n {
            let f = x == y
            if f {
                println("hello")
            }
            i += 1
        }
    }
}
