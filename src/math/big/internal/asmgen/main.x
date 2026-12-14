// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Asmgen generates math/big assembly.
//
// Usage:
//
//	cd go/src/math/big
//	go test ./internal/asmgen -generate
//
// Or:
//
//	go generate math/big

// Translated from go1.27.5 src/math/big/internal/asmgen/main.go
module asmgen

let arches: [&Arch] = [
    arch386, arch_amd64, arch_arm, arch_arm64, arch_loong64, arch_mips, arch_mips64x,
    arch_ppc64x, arch_riscv64, arch_s390_x
]

// generate returns the file name and content of the generated assembly for the given architecture.
function generate(arch: &Arch) -> (string, [byte]) {
    let mutable file: string = ""
    file = "arith_" + arch.name + ".s"
    let mutable a = new_asm(arch)
    add_or_sub_vv(a, "addVV")
    add_or_sub_vv(a, "subVV")
    shift_vu(a, "lshVU")
    shift_vu(a, "rshVU")
    mul_add_vww(a)
    add_mul_vvww(a)
    return (file, a.out.bytes())
}
