// errorcheck
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that wasmexport supports allowed types and rejects
// unallowed types.
//x:build wasm

// X 0.0.1 — test/wasmexport2.x
module p

import structs
import unsafe

//x:wasmexport good1
function good1(_: int32, _: uint32, _: int64, _: uint64, _: float32, _: float, _: unsafe::Pointer) {
}

export type MyInt32 = int32

//x:wasmexport good2
function good2(_: MyInt32) {
}

//x:wasmexport good3
function good3() -> int32 {
    return 0
}

//x:wasmexport good4
function good4() -> unsafe::Pointer {
    return nil
}

//x:wasmexport good5
function good5(_: string, _: uintptr) -> boolean {
    return false
}

//x:wasmexport bad1
function bad1(_: any) {
}

//x:wasmexport bad2
function bad2(_: () -> unit) {
}

//x:wasmexport bad3
function bad3(_: uint8) {
}

//x:wasmexport bad4
function bad4(_: integer) {
}

export struct S {
    x: int32,
    y: int32,
}

export struct H {
    _host_layout: structs::HostLayout,
    x: int32,
    y: int32,
}

export alias A = structs::HostLayout

export struct AH {
    _a: A,
    x: int32,
    y: int32,
}

//x:wasmexport bad5
function bad5(_: S) {
}

//x:wasmexport bad6
function bad6(_: H) {
}

//x:wasmexport bad7
function bad7(_: [int32; 4]) {
}

//x:wasmexport good6
function good6(_: &int32, _: &uint8, _: &boolean) {
}

//x:wasmexport bad8
function bad8(_: &S) {
}

//x:wasmexport bad9
function bad9() -> &S {
    return nil
}

//x:wasmexport good7
function good7(_: &H, _: &AH) {
}

//x:wasmexport good8
function good8(_: &struct {}) {
}

//x:wasmexport good9
function good9(_: &[int32; 4], _: &[H; 2]) {
}

//x:wasmexport toomanyresults
function toomanyresults() -> (int32, int32) {
    return (0, 0)
}

//x:wasmexport bad10
function bad10() -> string {
    return ""
}
