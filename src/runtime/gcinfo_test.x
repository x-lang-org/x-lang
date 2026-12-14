// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/gcinfo_test.go
module runtime_test

import bytes
import runtime
import testing
import unsafe as _

const TYPE_SCALAR = 0

const TYPE_POINTER = 1

//go:linkname test_gc_info runtime.TestGCInfo
// test_gc_info tests that various objects in heap, data and bss receive correct GC pointer type info.
export function test_gc_info(t: &testing::T) {
    verify_gc_info(t, "bss Ptr", &bss_ptr, info_ptr)
    verify_gc_info(t, "bss ScalarPtr", &bss_scalar_ptr, info_scalar_ptr)
    verify_gc_info(t, "bss PtrScalar", &bss_ptr_scalar, info_ptr_scalar)
    verify_gc_info(t, "bss BigStruct", &bss_big_struct, info_big_struct())
    verify_gc_info(t, "bss string", &bss_string, info_string)
    verify_gc_info(t, "bss slice", &bss_slice, info_slice)
    verify_gc_info(t, "bss eface", &bss_eface, info_eface)
    verify_gc_info(t, "bss iface", &bss_iface, info_iface)
    verify_gc_info(t, "data Ptr", &data_ptr, info_ptr)
    verify_gc_info(t, "data ScalarPtr", &data_scalar_ptr, info_scalar_ptr)
    verify_gc_info(t, "data PtrScalar", &data_ptr_scalar, info_ptr_scalar)
    verify_gc_info(t, "data BigStruct", &data_big_struct, info_big_struct())
    verify_gc_info(t, "data string", &data_string, info_string)
    verify_gc_info(t, "data slice", &data_slice, info_slice)
    verify_gc_info(t, "data eface", &data_eface, info_eface)
    verify_gc_info(t, "data iface", &data_iface, info_iface)
    {
        let mutable x = Ptr {}
        verify_gc_info(t, "stack Ptr", &x, info_ptr)
        runtime::keep_alive(x)
    }
    {
        let mutable x = ScalarPtr {}
        verify_gc_info(t, "stack ScalarPtr", &x, info_scalar_ptr)
        runtime::keep_alive(x)
    }
    {
        let mutable x = PtrScalar {}
        verify_gc_info(t, "stack PtrScalar", &x, info_ptr_scalar)
        runtime::keep_alive(x)
    }
    {
        let mutable x = BigStruct {}
        verify_gc_info(t, "stack BigStruct", &x, info_big_struct())
        runtime::keep_alive(x)
    }
    {
        let mutable x: string = ""
        verify_gc_info(t, "stack string", &x, info_string)
        runtime::keep_alive(x)
    }
    {
        let mutable x: [string] = nil
        verify_gc_info(t, "stack slice", &x, info_slice)
        runtime::keep_alive(x)
    }
    {
        let mutable x: any = nil
        verify_gc_info(t, "stack eface", &x, info_eface)
        runtime::keep_alive(x)
    }
    {
        let mutable x: Iface = nil
        verify_gc_info(t, "stack iface", &x, info_iface)
        runtime::keep_alive(x)
    }
    {
        let mutable i = 0
        while i < 10 {
            verify_gc_info(t, "heap Ptr", runtime::escape(&Ptr {}), trim_dead(info_ptr))
            verify_gc_info(t, "heap PtrSlice", runtime::escape(&([&byte])::with_length(10)[0]), trim_dead(info_ptr10))
            verify_gc_info(t, "heap ScalarPtr", runtime::escape(&ScalarPtr {}), trim_dead(info_scalar_ptr))
            verify_gc_info(t, "heap ScalarPtrSlice", runtime::escape(&([ScalarPtr])::with_length(4)[0]), trim_dead(info_scalar_ptr4))
            verify_gc_info(t, "heap PtrScalar", runtime::escape(&PtrScalar {}), trim_dead(info_ptr_scalar))
            verify_gc_info(t, "heap BigStruct", runtime::escape(&BigStruct {}), trim_dead(info_big_struct()))
            verify_gc_info(t, "heap string", runtime::escape(&string::zero()), trim_dead(info_string))
            verify_gc_info(t, "heap eface", runtime::escape(&any::zero()), trim_dead(info_eface))
            verify_gc_info(t, "heap iface", runtime::escape(&Iface::zero()), trim_dead(info_iface))
            i += 1
        }
    }
}

//go:linkname verify_gc_info runtime.verifyGCInfo
function verify_gc_info(mutable t: &testing::T, name: string, p: any, mask0: [byte]) {
    let mask = runtime::pointer_mask(p)
    if bytes::has_prefix(mask, mask0) {
        return
    }
    t.errorf("bad GC program for %v:\nwant %+v\ngot  %+v", name, mask0, mask)
}

//go:linkname trim_dead runtime.trimDead
function trim_dead(mutable mask: [byte]) -> [byte] {
    while mask.length() > 0 and mask[mask.length() - 1] == TYPE_SCALAR {
        mask = mask[..<mask.length() - 1]
    }
    return mask
}

//go:linkname info_ptr runtime.infoPtr
let info_ptr: [byte] = [TYPE_POINTER]

export struct Ptr {
    byte: &byte,
}

//go:linkname info_ptr10 runtime.infoPtr10
let info_ptr10: [byte] = [
    TYPE_POINTER, TYPE_POINTER, TYPE_POINTER, TYPE_POINTER, TYPE_POINTER, TYPE_POINTER,
    TYPE_POINTER, TYPE_POINTER, TYPE_POINTER, TYPE_POINTER
]

export struct ScalarPtr {
    q: integer,
    w: &integer,
    e: integer,
    r: &integer,
    t: integer,
    y: &integer,
}

//go:linkname info_scalar_ptr runtime.infoScalarPtr
let info_scalar_ptr: [byte] = [TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR, TYPE_POINTER]

//go:linkname info_scalar_ptr4 runtime.infoScalarPtr4
let info_scalar_ptr4 = (nil as [byte]).extend(info_scalar_ptr).extend(info_scalar_ptr).extend(info_scalar_ptr).extend(info_scalar_ptr)

export struct PtrScalar {
    q: &integer,
    w: integer,
    e: &integer,
    r: integer,
    t: &integer,
    y: integer,
}

//go:linkname info_ptr_scalar runtime.infoPtrScalar
let info_ptr_scalar: [byte] = [TYPE_POINTER, TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR]

export struct BigStruct {
    q: &integer,
    w: byte,
    e: [byte; 17],
    r: [byte],
    t: integer,
    y: uint16,
    u: uint64,
    i: string,
}

//go:linkname info_big_struct runtime.infoBigStruct
function info_big_struct() -> [byte] {
    when runtime::GOARCH is {
        "386" | "arm" | "mips" | "mipsle" => {
            return [
                TYPE_POINTER, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR,
                TYPE_POINTER, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR,
                TYPE_POINTER, TYPE_SCALAR
            ]
        }
        "arm64" | "amd64" | "loong64" | "mips64" | "mips64le" | "ppc64" | "ppc64le" | "riscv64" | "s390x" | "wasm" => {
            return [
                TYPE_POINTER, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR,
                TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR
            ]
        }
        _ => {
            panic("unknown arch")
        }
    }
}

export interface Iface {
    private function f()
}

export type IfaceImpl = integer

function (IfaceImpl).f() {
}

//go:linkname bss_ptr runtime.bssPtr
// BSS
let mutable bss_ptr: Ptr

//go:linkname bss_scalar_ptr runtime.bssScalarPtr
let mutable bss_scalar_ptr: ScalarPtr

//go:linkname bss_ptr_scalar runtime.bssPtrScalar
let mutable bss_ptr_scalar: PtrScalar

//go:linkname bss_big_struct runtime.bssBigStruct
let mutable bss_big_struct: BigStruct

//go:linkname bss_string runtime.bssString
let mutable bss_string: string

//go:linkname bss_slice runtime.bssSlice
let mutable bss_slice: [string]

//go:linkname bss_eface runtime.bssEface
let mutable bss_eface: any

//go:linkname bss_iface runtime.bssIface
let mutable bss_iface: Iface

//go:linkname data_ptr runtime.dataPtr
// DATA
let mutable data_ptr = Ptr { byte: &byte::zero() }

//go:linkname data_scalar_ptr runtime.dataScalarPtr
let mutable data_scalar_ptr = ScalarPtr { q: 1 }

//go:linkname data_ptr_scalar runtime.dataPtrScalar
let mutable data_ptr_scalar = PtrScalar { w: 1 }

//go:linkname data_big_struct runtime.dataBigStruct
let mutable data_big_struct = BigStruct { w: 1 }

//go:linkname data_string runtime.dataString
let mutable data_string = "foo"

//go:linkname data_slice runtime.dataSlice
let mutable data_slice = ["foo"]

//go:linkname data_eface runtime.dataEface
let mutable data_eface: any = 42

//go:linkname data_iface runtime.dataIface
let mutable data_iface: Iface = 42 as IfaceImpl

//go:linkname info_string runtime.infoString
let info_string: [byte] = [TYPE_POINTER, TYPE_SCALAR]

//go:linkname info_slice runtime.infoSlice
let info_slice: [byte] = [TYPE_POINTER, TYPE_SCALAR, TYPE_SCALAR]

//go:linkname info_eface runtime.infoEface
let info_eface: [byte] = [TYPE_SCALAR, TYPE_POINTER]

//go:linkname info_iface runtime.infoIface
let info_iface: [byte] = [TYPE_SCALAR, TYPE_POINTER]
