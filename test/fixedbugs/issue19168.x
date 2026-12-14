// errorcheck -0 -l -d=wb
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19168.x
module p

import reflect
import unsafe
import reflect as reflect2

extern function sink(e: any)

function a(mutable hdr: &reflect::SliceHeader, p: &byte) {
    hdr.data = p as unsafe::Pointer as uintptr
}

function b(mutable hdr: &reflect::StringHeader, p: &byte) {
    hdr.data = p as unsafe::Pointer as uintptr
}

function c(mutable hdrs: &[reflect::SliceHeader; 1], p: &byte) {
    hdrs[0].data = p as unsafe::Pointer as uintptr
}

function d(mutable hdr: &struct { s: reflect::StringHeader }, p: &byte) {
    hdr.s.data = p as unsafe::Pointer as uintptr
}

function e(p: &byte) -> (string, string) {
    let mutable res_heap: string = ""
    let mutable res_stack: string = ""
    sink(&res_heap)
    let mutable hdr = (&res_heap) as unsafe::Pointer as &reflect::StringHeader
    hdr.data = p as unsafe::Pointer as uintptr
    hdr = (&res_stack) as unsafe::Pointer as &reflect::StringHeader
    hdr.data = p as unsafe::Pointer as uintptr
    return (res_heap, res_stack)
}

function f(mutable hdr: &reflect::SliceHeader, p: &byte) {
    hdr.data = p as unsafe::Pointer as uintptr
}

export struct SliceHeader {
    export data: uintptr,
}

function g(mutable hdr: &SliceHeader, p: &byte) {
    hdr.data = p as unsafe::Pointer as uintptr
}
