// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/elf/elf_test.go
module elf

import fmt
import testing

struct NameTest {
    val: any,
    str: string,
}

let name_tests: [NameTest] = [
    NameTest { val: ELFOSABI_LINUX, str: "ELFOSABI_LINUX" },
    NameTest { val: ET_EXEC, str: "ET_EXEC" }, NameTest { val: EM_860, str: "EM_860" },
    NameTest { val: SHN_LOPROC, str: "SHN_LOPROC" },
    NameTest { val: SHT_PROGBITS, str: "SHT_PROGBITS" },
    NameTest { val: SHF_MERGE + SHF_TLS, str: "SHF_MERGE+SHF_TLS" },
    NameTest { val: PT_LOAD, str: "PT_LOAD" },
    NameTest { val: PF_W + PF_R + 0x50, str: "PF_W+PF_R+0x50" },
    NameTest { val: DT_SYMBOLIC, str: "DT_SYMBOLIC" },
    NameTest { val: DF_BIND_NOW, str: "DF_BIND_NOW" },
    NameTest { val: DF_1_PIE, str: "DF_1_PIE" },
    NameTest { val: NT_FPREGSET, str: "NT_FPREGSET" },
    NameTest { val: STB_GLOBAL, str: "STB_GLOBAL" },
    NameTest { val: STT_COMMON, str: "STT_COMMON" },
    NameTest { val: STV_HIDDEN, str: "STV_HIDDEN" },
    NameTest { val: R_X86_64_PC32, str: "R_X86_64_PC32" },
    NameTest { val: R_ALPHA_OP_PUSH, str: "R_ALPHA_OP_PUSH" },
    NameTest { val: R_ARM_THM_ABS5, str: "R_ARM_THM_ABS5" },
    NameTest { val: R_386_GOT32, str: "R_386_GOT32" },
    NameTest { val: R_LARCH_CALL36, str: "R_LARCH_CALL36" },
    NameTest { val: R_PPC_GOT16_HI, str: "R_PPC_GOT16_HI" },
    NameTest { val: R_SPARC_GOT22, str: "R_SPARC_GOT22" },
    NameTest { val: ET_LOOS + 5, str: "ET_LOOS+5" },
    NameTest { val: 0x50 as ProgFlag, str: "0x50" },
    NameTest { val: COMPRESS_ZLIB + 2, str: "COMPRESS_ZSTD+1" }
]

export function test_names(mutable t: &testing::T) {
    for (i, tt) in name_tests {
        let s = fmt::sprint(tt.val)
        if s != tt.str {
            t.common.errorf("#%d: Sprint(%d) = %q, want %q", i, tt.val, s, tt.str)
        }
    }
}
