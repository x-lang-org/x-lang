// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/sym/reloc.go
module sym

import cmd.internal.objabi
import cmd.internal.sys
import debug.elf
import debug.macho

// RelocVariant is a linker-internal variation on a relocation.
export type RelocVariant = uint8

export const RV_NONE: RelocVariant = 0

export const RV_POWER_LO: RelocVariant = 1

export const RV_POWER_HI: RelocVariant = 2

export const RV_POWER_HA: RelocVariant = 3

export const RV_POWER_DS: RelocVariant = 4

// RV_390_DBL is a s390x-specific relocation variant that indicates that
// the value to be placed into the relocatable field should first be
// divided by 2.
export const RV_390_DBL: RelocVariant = 5

export const RV_CHECK_OVERFLOW: RelocVariant = 1 << 7

export const RV_TYPE_MASK: RelocVariant = RV_CHECK_OVERFLOW - 1

export function reloc_name(arch: &sys::Arch, r: objabi::RelocType) -> string {
    when {
        r >= objabi::MACHO_RELOC_OFFSET => {
            let nr = (r - objabi::MACHO_RELOC_OFFSET) >> 1
            when arch.family is {
                sys::AMD64 => {
                    return (nr as macho::RelocTypeX86_64).string()
                }
                sys::ARM64 => {
                    return (nr as macho::RelocTypeARM64).string()
                }
                _ => {
                    panic("unreachable")
                }
            }
        }
        r >= objabi::ELF_RELOC_OFFSET => {
            let nr = r - objabi::ELF_RELOC_OFFSET
            when arch.family is {
                sys::AMD64 => {
                    return (nr as elf::R_X86_64).string()
                }
                sys::ARM => {
                    return (nr as elf::R_ARM).string()
                }
                sys::ARM64 => {
                    return (nr as elf::R_AARCH64).string()
                }
                sys::I386 => {
                    return (nr as elf::R_386).string()
                }
                sys::LOONG64 => {
                    return (nr as elf::R_LARCH).string()
                }
                sys::MIPS | sys::MIPS64 => {
                    return (nr as elf::R_MIPS).string()
                }
                sys::PPC64 => {
                    return (nr as elf::R_PPC64).string()
                }
                sys::S390_X => {
                    return (nr as elf::R_390).string()
                }
                sys::RISCV64 => {
                    return (nr as elf::R_RISCV).string()
                }
                _ => {
                    panic("unreachable")
                }
            }
        }
    }
    return r.string()
}
