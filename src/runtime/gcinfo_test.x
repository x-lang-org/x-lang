// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/gcinfo_test.go
module runtime_test

import bytes
import runtime
import testing

const TYPE_SCALAR = 0

const TYPE_POINTER = 1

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

function verify_gc_info(mutable t: &testing::T, name: string, p: any, mask0: [byte]) {
    let mask = runtime::pointer_mask(p)
    if bytes::has_prefix(mask, mask0) {
        return
    }
    t.common.errorf("bad GC program for %v:\nwant %+v\ngot  %+v", name, mask0, mask)
}

function trim_dead(mutable mask: [byte]) -> [byte] {
    while mask.length() > 0 and mask[mask.length() - 1] == TYPE_SCALAR {
        mask = mask[..<mask.length() - 1]
    }
    return mask
}

let info_ptr: [byte] = [TYPE_POINTER]

export struct Ptr {
    byte: &byte,
}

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

let info_scalar_ptr: [byte] = [TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR, TYPE_POINTER, TYPE_SCALAR, TYPE_POINTER]

let info_scalar_ptr4 = (nil as [byte]).extend(info_scalar_ptr).extend(info_scalar_ptr).extend(info_scalar_ptr).extend(info_scalar_ptr)

export struct PtrScalar {
    q: &integer,
    w: integer,
    e: &integer,
    r: integer,
    t: &integer,
    y: integer,
}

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
    function f()
}

export type IfaceImpl = integer

function (IfaceImpl).f() {
}

// BSS
let mutable bss_ptr = Ptr {}

let mutable bss_scalar_ptr = ScalarPtr {}

let mutable bss_ptr_scalar = PtrScalar {}

let mutable bss_big_struct = BigStruct {}

let mutable bss_string: string = ""

let mutable bss_slice: [string] = nil

let mutable bss_eface: any = nil

let mutable bss_iface: Iface = nil

// DATA
let mutable data_ptr = Ptr { byte: &byte::zero() }

let mutable data_scalar_ptr = ScalarPtr { q: 1 }

let mutable data_ptr_scalar = PtrScalar { w: 1 }

let mutable data_big_struct = BigStruct { w: 1 }

let mutable data_string = "foo"

let mutable data_slice = ["foo"]

let mutable data_eface: any = 42

let mutable data_iface: Iface = 42 as IfaceImpl

let info_string: [byte] = [TYPE_POINTER, TYPE_SCALAR]

let info_slice: [byte] = [TYPE_POINTER, TYPE_SCALAR, TYPE_SCALAR]

let info_eface: [byte] = [TYPE_SCALAR, TYPE_POINTER]

let info_iface: [byte] = [TYPE_SCALAR, TYPE_POINTER]
