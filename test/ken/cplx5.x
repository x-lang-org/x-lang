// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test compound types made of complex numbers.

// X 0.0.1 — test/ken/cplx5.x
module main

let mutable a: [complex64; 12]

let mutable s: [complex64]

let mutable c: Channel<complex64>

let mutable f: struct { c: complex64 }

let mutable m: {complex64: complex64}

function main() {
    {
        let mutable i = 0
        while i < a.length() {
            a[i] = complex(i as float, (-i) as float)
            i += 1
        }
    }
    if a[5] != 5 - 5i {
        panic(a[5])
    }
    s = ([complex64])::with_length(a.length())
    {
        let mutable i = 0
        while i < s.length() {
            s[i] = a[i]
            i += 1
        }
    }
    if s[5] != 5 - 5i {
        panic(s[5])
    }
    c = Channel<complex64>::new()
    concurrently { chantest(c) }
    let vc = c.receive()
    if vc != 5 - 5i {
        panic(vc)
    }
    let mutable v = a[5]
    let pv = &v
    if *pv != 5 - 5i {
        panic(*pv)
    }
    f.c = a[5]
    if f.c != 5 - 5i {
        panic(f.c)
    }
    m = ({complex64: complex64})::new()
    {
        let mutable i = 0
        while i < s.length() {
            m[-a[i]] = a[i]
            i += 1
        }
    }
    if m[5i - 5] != 5 - 5i {
        panic(m[5i - 5])
    }
    let vm = m[complex(-5, 5)]
    if vm != 5 - 5i {
        panic(vm)
    }
}

function chantest(c: Channel<complex64>) {
    c.send(a[5])
}
