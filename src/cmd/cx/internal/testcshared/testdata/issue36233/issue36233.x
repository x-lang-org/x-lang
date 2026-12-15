// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

//export exportComplex64
function export_complex64(mutable v: complex32) -> complex32 {
    return v
}

//export exportComplex128
function export_complex128(mutable v: complex64) -> complex64 {
    return v
}

//export exportComplexfloat
function export_complexfloat(mutable v: C::Complexfloat) -> C::Complexfloat {
    return v
}

//export exportComplexdouble
function export_complexdouble(mutable v: C::Complexdouble) -> C::Complexdouble {
    return v
}

function main() {
}
