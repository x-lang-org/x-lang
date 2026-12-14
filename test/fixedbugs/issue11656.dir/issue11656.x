// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue11656.dir/issue11656.x
module main

import encoding.binary
import runtime
import runtime.debug
import unsafe

function main() {
    debug::set_panic_on_fault(true)
    defer function() {
        {
            let err = recover()
            if err == nil {
                panic("not panicking")
            }
        }
        let (pc, _, _, _) = runtime::caller(10)
        let mutable f_1 = runtime::func_for_pc(pc)
        if f_1 == nil or f_1.name() != "main.f" {
            if f_1 == nil {
                println("no func for ", pc as unsafe::Pointer)
            } else {
                println("found func:", f_1.name())
            }
            panic("cannot find main.f on stack")
        }
    }()
    f(20)
}

function f(n: integer) {
    if n > 0 {
        f(n - 1)
    }
    let mutable f_1 = struct { x: uintptr } {}
    let mutable ill = ([byte])::with_length(64)
    when runtime::GOARCH is {
        "386" | "amd64" => {
            ill = ill[..<0].appending_all([0x89, 0x04, 0x25, 0x00, 0x00, 0x00, 0x00])
        }
        "arm" => {
            binary::little_endian.put_uint32(ill[0..<4], 0xe3a00000)
            binary::little_endian.put_uint32(ill[4..<8], 0xe5800000)
        }
        "arm64" => {
            binary::little_endian.put_uint32(ill, 0xf90003ff)
        }
        "ppc64" => {
            binary::big_endian.put_uint32(ill, 0xf8000000)
        }
        "ppc64le" => {
            binary::little_endian.put_uint32(ill, 0xf8000000)
        }
        "mips" | "mips64" => {
            binary::big_endian.put_uint32(ill, 0xfc000000)
        }
        "mipsle" | "mips64le" => {
            binary::little_endian.put_uint32(ill, 0xfc000000)
        }
        "s390x" => {
            ill = ill[..<0].appending_all([0xa7, 0x09, 0x00, 0x00])
            ill = ill.appending_all([0xe3, 0x00, 0x00, 0x00, 0x00, 0x24])
        }
        "riscv64" => {
            binary::little_endian.put_uint32(ill, 0x00003023)
        }
        _ => {
        }
    }
    f_1.x = (&ill[0]) as unsafe::Pointer as uintptr
    let mutable p = &f_1
    let fn = *((&p) as unsafe::Pointer as &() -> unit)
    sync_icache(f_1.x)
    fn()
}
