// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure that we statically load a type from an itab, instead
// of doing a indirect load from thet itab.

// X 0.0.1 — test/codegen/load_type_from_itab.x
module codegen

export interface M {
    function m()
}

export interface A {
    function a()
}

export struct Impl {}

export function (&Impl).m() {
}

export function (&Impl).a() {
}

function main() {
    let a: M = &Impl {}
    (assert_as<A>(a)).a()
}
