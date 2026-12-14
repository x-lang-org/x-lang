// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/append.x
module main

export type Recv = Channel<integer>

interface SliceOf<E> = [E]

function append<S: SliceOf<T>, T>(s: S, t: [T]...) -> S {
    return s.extend(t)
}

function main() {
    let recv = Recv::new()
    let a = append([recv], recv)
    if a.length() != 2 or a[0] != recv or a[1] != recv {
        panic(a)
    }
    let recv2 = Channel<integer>::new()
    let a2 = append([recv2], recv2)
    if a2.length() != 2 or a2[0] != recv2 or a2[1] != recv2 {
        panic(a)
    }
}
