// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30606b.x
module main

import reflect

function main() {
}

function typ(x: any) -> reflect::Type {
    return reflect::value_of(x).type()
}

let byte_type = typ(0 as byte)

let ptr_type = typ(nil as &byte)

// Arrays of pointers. There are two size thresholds.
// Bit masks are chunked in groups of 120 pointers.
// Array types with >16384 pointers have a GC program instead of a bitmask.
let small_ptr_type = reflect::array_of(100, ptr_type)

let medium_ptr_type = reflect::array_of(1000, ptr_type)

let big_ptr_type = reflect::array_of(16385, ptr_type)

let x0 = reflect::new(reflect::struct_of([reflect::StructField { name: "F1", type: byte_type }, reflect::StructField { name: "F2", type: big_ptr_type }]))

let x1 = reflect::new(reflect::struct_of([reflect::StructField { name: "F1", type: small_ptr_type }, reflect::StructField { name: "F2", type: big_ptr_type }]))

let x2 = reflect::new(reflect::struct_of([reflect::StructField { name: "F1", type: medium_ptr_type }, reflect::StructField { name: "F2", type: big_ptr_type }]))

let x3 = reflect::new(reflect::struct_of([reflect::StructField { name: "F1", type: ptr_type }, reflect::StructField { name: "F2", type: byte_type }, reflect::StructField { name: "F3", type: big_ptr_type }]))

let x4 = reflect::new(reflect::struct_of([reflect::StructField { name: "F1", type: ptr_type }, reflect::StructField { name: "F2", type: small_ptr_type }, reflect::StructField { name: "F3", type: big_ptr_type }]))

let x5 = reflect::new(reflect::struct_of([reflect::StructField { name: "F1", type: ptr_type }, reflect::StructField { name: "F2", type: medium_ptr_type }, reflect::StructField { name: "F3", type: big_ptr_type }]))
