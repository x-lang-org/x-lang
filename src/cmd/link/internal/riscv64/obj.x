// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/riscv64/obj.go
module riscv64

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld

export function init() -> (&sys::Arch, ld::Arch) {
    let arch = sys::arch_riscv64
    let the_arch = ld::Arch {
        funcalign: FUNC_ALIGN,
        maxalign: MAX_ALIGN,
        minalign: MIN_ALIGN,
        dwarfregsp: DWARF_REG_SP,
        dwarfreglr: DWARF_REG_LR,
        adddynrel: adddynrel,
        archinit: archinit,
        archreloc: archreloc,
        archrelocvariant: archrelocvariant,
        extreloc: extreloc,
        tramp_limit: 1,
        trampoline: trampoline,
        gentext: gentext,
        gen_syms_late: gen_syms_late,
        machoreloc1: machoreloc1,
        elf: ld::ELFArch {
            linuxdynld: "/lib/ld-linux-riscv64-lp64d.so.1",
            linuxdynld_musl: "/lib/ld-musl-riscv64.so.1",
            freebsddynld: "/usr/libexec/ld-elf.so.1",
            netbsddynld: "XXX",
            openbsddynld: "/usr/libexec/ld.so",
            dragonflydynld: "XXX",
            solarisdynld: "XXX",
            reloc1: elfreloc1,
            reloc_size: 24,
            setup_plt: elfsetupplt,
        },
    }
    return (arch, the_arch)
}

function archinit(ctxt: &ld::Link) {
    when ctxt.target.head_type is {
        objabi::HLINUX | objabi::HFREEBSD | objabi::HOPENBSD => {
            ld::elfinit(ctxt)
            ld::headr = ld::ELFRESERVE
            if *ld::flag_round == -1 {
                *ld::flag_round = 0x10000
            }
            if *ld::flag_text_addr == -1 {
                *ld::flag_text_addr = ld::rnd(0x10000, *ld::flag_round) + (ld::headr as int64)
            }
        }
        _ => {
            ld::exitf("unknown -H option: %v", ctxt.target.head_type)
        }
    }
}
