// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure a pointer variable and a zero-sized variable
// aren't allocated to the same stack slot.
// See issue 24993.

// X 0.0.1 — test/codegen/zerosize.x
module codegen

function zero_size() {
    let c = Channel<struct {}>::new()
    let mutable s: &integer = nil
    g(&s, 1, 2, 3, 4, 5)
    c.send(noliteral(struct {}))
}

// Like zeroSize, but without hiding the zero-sized struct.
function zero_size2() {
    let c = Channel<struct {}>::new()
    let mutable s: &integer = nil
    g(&s, 1, 2, 3, 4, 5)
    c.send(struct {})
}

//x:noinline
function g(_: &&integer, _: integer, _: integer, _: integer, _: integer, _: integer) {
}

// noliteral prevents the compiler from recognizing a literal value.
//x:noinline
function noliteral<T>(t: T) -> T {
    return t
}
