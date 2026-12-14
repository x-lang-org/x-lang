// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Internally a map holds elements in up to 255 bytes of key+value.
// When key or value or both are too large, it uses pointers to key+value
// instead.  Test all the combinations.

// X 0.0.1 — test/bigmap.x
module main

function seq(x: integer, y: integer) -> [byte; 1000] {
    let mutable r: [byte; 1000] = ([byte; 1000])::zero()
    {
        let mutable i = 0
        while i < r.length() {
            r[i] = (x + i * y) as byte
            i += 1
        }
    }
    return r
}

function cmp(x: [byte; 1000], y: [byte; 1000]) {
    {
        let mutable i = 0
        while i < x.length() {
            if x[i] != y[i] {
                panic("BUG mismatch")
            }
            i += 1
        }
    }
}

function main() {
    let mutable m = ({integer: [byte; 1000]})::new()
    m[1] = seq(11, 13)
    m[2] = seq(2, 9)
    m[3] = seq(3, 17)
    cmp(m[1], seq(11, 13))
    cmp(m[2], seq(2, 9))
    cmp(m[3], seq(3, 17))
    {
        type T = [byte; 1]
        type V = [byte; 1]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 100]
        type V = [byte; 1]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 1]
        type V = [byte; 100]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 1000]
        type V = [byte; 1]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 1]
        type V = [byte; 1000]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 1000]
        type V = [byte; 1000]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 200]
        type V = [byte; 1]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 1]
        type V = [byte; 200]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
    {
        type T = [byte; 200]
        type V = [byte; 200]
        let mutable m = ({T: V})::new()
        m[T::zero()] = V { 1 }
        m[T { 1 }] = V { 2 }
        {
            let x = m[T::zero()][0]
            let y = m[T { 1 }][0]
            if x != 1 or y != 2 {
                println(x, y)
                panic("bad map")
            }
        }
    }
}
