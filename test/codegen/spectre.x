// asmcheck -gcflags=-spectre=index
//x:build amd64
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/spectre.x
module codegen

export function index_array(x: &[integer; 10], i: integer) -> integer {
    return x[i]
}

export function index_string(x: string, i: integer) -> byte {
    return x[i]
}

export function index_slice(x: [float], i: integer) -> float {
    return x[i]
}

export function slice_array(x: &[integer; 10], i: integer, j: integer) -> [integer] {
    return x[i..<j]
}

export function slice_string(x: string, i: integer, j: integer) -> string {
    return x[i..<j]
}

export function slice_slice(x: [float], i: integer, j: integer) -> [float] {
    return x[i..<j]
}
