// Inferno utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/link/internal/amd64/obj.go
module amd64

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld

export function init() -> (&sys::Arch, ld::Arch) {
    let arch = sys::arch_amd64
    let the_arch = ld::Arch {
        funcalign: FUNC_ALIGN,
        maxalign: MAX_ALIGN,
        minalign: MIN_ALIGN,
        dwarfregsp: DWARF_REG_SP,
        dwarfreglr: DWARF_REG_LR,
        code_pad: [0xCC],
        plan9_magic: (4 * 26 * 26 + 7) as uint32,
        plan9_64_bit: true,
        adddynrel: adddynrel,
        archinit: archinit,
        archreloc: archreloc,
        archrelocvariant: archrelocvariant,
        gentext: gentext,
        machoreloc1: machoreloc1,
        machoreloc_size: 8,
        p_ereloc1: pereloc1,
        tlsi_eto_le: tls_i_eto_le,
        elf: ld::ELFArch {
            linuxdynld: "/lib64/ld-linux-x86-64.so.2",
            linuxdynld_musl: "/lib/ld-musl-x86_64.so.1",
            freebsddynld: "/libexec/ld-elf.so.1",
            openbsddynld: "/usr/libexec/ld.so",
            netbsddynld: "/libexec/ld.elf_so",
            dragonflydynld: "/usr/libexec/ld-elf.so.2",
            solarisdynld: "/lib/amd64/ld.so.1",
            reloc1: elfreloc1,
            reloc_size: 24,
            setup_plt: elfsetupplt,
        },
    }
    return (arch, the_arch)
}

function archinit(ctxt: &ld::Link) {
    when ctxt.target.head_type is {
        objabi::HPLAN9 => {
            ld::headr = 32 + 8
            if *ld::flag_round == -1 {
                *ld::flag_round = 0x200000
            }
            if *ld::flag_text_addr == -1 {
                *ld::flag_text_addr = ld::rnd(0x200000, *ld::flag_round) + (ld::headr as int64)
            }
        }
        objabi::HDARWIN => {
            ld::headr = ld::INITIAL_MACHO_HEADR
            if *ld::flag_round == -1 {
                *ld::flag_round = 4096
            }
            if *ld::flag_text_addr == -1 {
                *ld::flag_text_addr = ld::rnd(0x1000000, *ld::flag_round) + (ld::headr as int64)
            }
        }
        objabi::HLINUX | objabi::HFREEBSD | objabi::HNETBSD | objabi::HOPENBSD | objabi::HDRAGONFLY | objabi::HSOLARIS => {
            ld::elfinit(ctxt)
            ld::headr = ld::ELFRESERVE
            if *ld::flag_round == -1 {
                *ld::flag_round = 4096
            }
            if *ld::flag_text_addr == -1 {
                *ld::flag_text_addr = ld::rnd(1 << 22, *ld::flag_round) + (ld::headr as int64)
            }
        }
        objabi::HWINDOWS => {
            return
        }
        _ => {
            ld::exitf("unknown -H option: %v", ctxt.target.head_type)
        }
    }
}
