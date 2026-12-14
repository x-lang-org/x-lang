// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (386 || amd64 || amd64p32) && gccgo

// Translated from go1.27.5 src/vendor/golang.org/x/sys/cpu/cpu_gccgo_x86.go
module cpu

import unsafe as _

//go:linkname gccgo_get_cpuid_count golang.org/x/sys/cpu.gccgoGetCpuidCount
// extern gccgoGetCpuidCount
extern function gccgo_get_cpuid_count(eax_arg: uint32, ecx_arg: uint32, eax: &uint32, ebx: &uint32, ecx: &uint32, edx: &uint32)

function cpuid(eax_arg: uint32, ecx_arg: uint32) -> (uint32, uint32, uint32, uint32) {
    let mutable a: uint32 = 0
    let mutable b: uint32 = 0
    let mutable c: uint32 = 0
    let mutable d: uint32 = 0
    gccgo_get_cpuid_count(eax_arg, ecx_arg, &a, &b, &c, &d)
    return (a, b, c, d)
}

//go:linkname gccgo_xgetbv golang.org/x/sys/cpu.gccgoXgetbv
// extern gccgoXgetbv
extern function gccgo_xgetbv(eax: &uint32, edx: &uint32)

function xgetbv() -> (uint32, uint32) {
    let mutable a: uint32 = 0
    let mutable d: uint32 = 0
    gccgo_xgetbv(&a, &d)
    return (a, d)
}
