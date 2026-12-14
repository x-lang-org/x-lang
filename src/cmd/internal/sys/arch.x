// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/sys/arch.go
module sys

import encoding.binary
import internal.goarch

// TODO: just use goarch.ArchFamilyType directly
export alias ArchFamily = goarch::ArchFamilyType

export const AMD64 = goarch::AMD64

export const ARM = goarch::ARM

export const ARM64 = goarch::ARM64

export const I386 = goarch::I386

export const LOONG64 = goarch::LOONG64

export const MIPS = goarch::MIPS

export const MIPS64 = goarch::MIPS64

export const PPC64 = goarch::PPC64

export const RISCV64 = goarch::RISCV64

export const S390_X = goarch::S390_X

export const WASM = goarch::WASM

// Arch represents an individual architecture.
export struct Arch {
    export name: string,
    export family: ArchFamily,
    export byte_order: binary::ByteOrder,
    export ptr_size: integer,
    export reg_size: integer,
    export min_lc: integer,
    export alignment: int8,
    export can_merge_loads: boolean,
    export can_jump_table: boolean,
    export has_lr: boolean,
    export fixed_frame_size: int64,
}

// Arch.in_family reports whether a is a member of any of the specified
// architecture families.
export function (a: &Arch).in_family(xs: [ArchFamily]...) -> boolean {
    for x in xs {
        if a.family == x {
            return true
        }
    }
    return false
}

export let arch386 = &Arch {
    name: "386",
    family: I386,
    byte_order: binary::little_endian,
    ptr_size: 4,
    reg_size: 4,
    min_lc: 1,
    alignment: 1,
    can_merge_loads: true,
    has_lr: false,
    fixed_frame_size: 0,
}

export let arch_amd64 = &Arch {
    name: "amd64",
    family: AMD64,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 1,
    alignment: 1,
    can_merge_loads: true,
    can_jump_table: true,
    has_lr: false,
    fixed_frame_size: 0,
}

export let arch_arm = &Arch {
    name: "arm",
    family: ARM,
    byte_order: binary::little_endian,
    ptr_size: 4,
    reg_size: 4,
    min_lc: 4,
    alignment: 4,
    can_merge_loads: false,
    has_lr: true,
    fixed_frame_size: 4,
}

export let arch_arm64 = &Arch {
    name: "arm64",
    family: ARM64,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 4,
    alignment: 1,
    can_merge_loads: true,
    can_jump_table: true,
    has_lr: true,
    fixed_frame_size: 8,
}

export let arch_loong64 = &Arch {
    name: "loong64",
    family: LOONG64,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 4,
    alignment: 1,
    can_merge_loads: true,
    can_jump_table: true,
    has_lr: true,
    fixed_frame_size: 8,
}

export let arch_mips = &Arch {
    name: "mips",
    family: MIPS,
    byte_order: binary::big_endian,
    ptr_size: 4,
    reg_size: 4,
    min_lc: 4,
    alignment: 4,
    can_merge_loads: false,
    has_lr: true,
    fixed_frame_size: 4,
}

export let arch_mipsle = &Arch {
    name: "mipsle",
    family: MIPS,
    byte_order: binary::little_endian,
    ptr_size: 4,
    reg_size: 4,
    min_lc: 4,
    alignment: 4,
    can_merge_loads: false,
    has_lr: true,
    fixed_frame_size: 4,
}

export let arch_mips64 = &Arch {
    name: "mips64",
    family: MIPS64,
    byte_order: binary::big_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 4,
    alignment: 8,
    can_merge_loads: false,
    has_lr: true,
    fixed_frame_size: 8,
}

export let arch_mips64_le = &Arch {
    name: "mips64le",
    family: MIPS64,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 4,
    alignment: 8,
    can_merge_loads: false,
    has_lr: true,
    fixed_frame_size: 8,
}

export let arch_ppc64 = &Arch {
    name: "ppc64",
    family: PPC64,
    byte_order: binary::big_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 4,
    alignment: 1,
    can_merge_loads: true,
    has_lr: true,
    fixed_frame_size: 4 * 8,
}

export let arch_ppc64_le = &Arch {
    name: "ppc64le",
    family: PPC64,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 4,
    alignment: 1,
    can_merge_loads: true,
    has_lr: true,
    fixed_frame_size: 4 * 8,
}

export let arch_riscv64 = &Arch {
    name: "riscv64",
    family: RISCV64,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 2,
    alignment: 8,
    can_merge_loads: false,
    has_lr: true,
    fixed_frame_size: 8,
}

export let arch_s390_x = &Arch {
    name: "s390x",
    family: S390_X,
    byte_order: binary::big_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 2,
    alignment: 1,
    can_merge_loads: true,
    has_lr: true,
    fixed_frame_size: 8,
}

export let arch_wasm = &Arch {
    name: "wasm",
    family: WASM,
    byte_order: binary::little_endian,
    ptr_size: 8,
    reg_size: 8,
    min_lc: 1,
    alignment: 1,
    can_merge_loads: false,
    has_lr: false,
    fixed_frame_size: 0,
}

export let archs: [&Arch; 14] = [
    arch386, arch_amd64, arch_arm, arch_arm64, arch_loong64, arch_mips, arch_mipsle,
    arch_mips64, arch_mips64_le, arch_ppc64, arch_ppc64_le, arch_riscv64, arch_s390_x, arch_wasm
]
