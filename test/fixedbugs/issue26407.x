// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 26407: ensure that stack variables which have
// had their address taken and then used in a comparison,
// but are otherwise unused, are cleared.

// X 0.0.1 — test/fixedbugs/issue26407.x
module main

function main() {
    poison()
    test()
}

//x:noinline
function poison() {
    let mutable large: [uintptr; 256] = ([uintptr; 256])::zero()
    for i in 0..<large.length() {
        large[i] = 1
    }
    use(large[..])
}

//x:noinline
function test() {
    let mutable a = 2
    let mutable x = &a
    if x != compare(&x) {
        panic("not possible")
    }
}

//x:noinline
function compare(x: &&integer) -> &integer {
    let mutable y: &integer = nil
    if x == &y {
        panic("not possible")
    }
    grow()
    if x == &y {
        panic("not possible")
    }
    return *x
}

//x:noinline
function grow() {
    let large: [uintptr; 1 << 16] = ([uintptr; 65536])::zero()
    use(large[..])
}

//x:noinline
function use(_: [uintptr]) {
}
