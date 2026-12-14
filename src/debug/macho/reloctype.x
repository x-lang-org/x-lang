// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/macho/reloctype.go
module macho

export type RelocTypeGeneric = integer

export const GENERIC_RELOC_VANILLA: RelocTypeGeneric = 0

export const GENERIC_RELOC_PAIR: RelocTypeGeneric = 1

export const GENERIC_RELOC_SECTDIFF: RelocTypeGeneric = 2

export const GENERIC_RELOC_PB_LA_PTR: RelocTypeGeneric = 3

export const GENERIC_RELOC_LOCAL_SECTDIFF: RelocTypeGeneric = 4

export const GENERIC_RELOC_TLV: RelocTypeGeneric = 5

export function (r: RelocTypeGeneric).go_string() -> string {
    return "macho." + r.string()
}

export type RelocTypeX86_64 = integer

export const X86_64_RELOC_UNSIGNED: RelocTypeX86_64 = 0

export const X86_64_RELOC_SIGNED: RelocTypeX86_64 = 1

export const X86_64_RELOC_BRANCH: RelocTypeX86_64 = 2

export const X86_64_RELOC_GOT_LOAD: RelocTypeX86_64 = 3

export const X86_64_RELOC_GOT: RelocTypeX86_64 = 4

export const X86_64_RELOC_SUBTRACTOR: RelocTypeX86_64 = 5

export const X86_64_RELOC_SIGNED_1: RelocTypeX86_64 = 6

export const X86_64_RELOC_SIGNED_2: RelocTypeX86_64 = 7

export const X86_64_RELOC_SIGNED_4: RelocTypeX86_64 = 8

export const X86_64_RELOC_TLV: RelocTypeX86_64 = 9

export function (r: RelocTypeX86_64).go_string() -> string {
    return "macho." + r.string()
}

export type RelocTypeARM = integer

export const ARM_RELOC_VANILLA: RelocTypeARM = 0

export const ARM_RELOC_PAIR: RelocTypeARM = 1

export const ARM_RELOC_SECTDIFF: RelocTypeARM = 2

export const ARM_RELOC_LOCAL_SECTDIFF: RelocTypeARM = 3

export const ARM_RELOC_PB_LA_PTR: RelocTypeARM = 4

export const ARM_RELOC_BR24: RelocTypeARM = 5

export const ARM_THUMB_RELOC_BR22: RelocTypeARM = 6

export const ARM_THUMB_32_BIT_BRANCH: RelocTypeARM = 7

export const ARM_RELOC_HALF: RelocTypeARM = 8

export const ARM_RELOC_HALF_SECTDIFF: RelocTypeARM = 9

export function (r: RelocTypeARM).go_string() -> string {
    return "macho." + r.string()
}

export type RelocTypeARM64 = integer

export const ARM64_RELOC_UNSIGNED: RelocTypeARM64 = 0

export const ARM64_RELOC_SUBTRACTOR: RelocTypeARM64 = 1

export const ARM64_RELOC_BRANCH26: RelocTypeARM64 = 2

export const ARM64_RELOC_PAGE21: RelocTypeARM64 = 3

export const ARM64_RELOC_PAGEOFF12: RelocTypeARM64 = 4

export const ARM64_RELOC_GOT_LOAD_PAGE21: RelocTypeARM64 = 5

export const ARM64_RELOC_GOT_LOAD_PAGEOFF12: RelocTypeARM64 = 6

export const ARM64_RELOC_POINTER_TO_GOT: RelocTypeARM64 = 7

export const ARM64_RELOC_TLVP_LOAD_PAGE21: RelocTypeARM64 = 8

export const ARM64_RELOC_TLVP_LOAD_PAGEOFF12: RelocTypeARM64 = 9

export const ARM64_RELOC_ADDEND: RelocTypeARM64 = 10

export function (r: RelocTypeARM64).go_string() -> string {
    return "macho." + r.string()
}
