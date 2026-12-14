// Inferno utils/5l/asm.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/5l/asm.c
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

// Translated from go1.27.5 src/cmd/link/internal/ppc64/asm.go
module ppc64

import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import encoding.binary
import fmt
import internal.buildcfg
import log
import strconv
import strings

// The build configuration supports PC-relative instructions and relocations (limited to tested targets).
let has_p_crel = buildcfg::goppc64 >= 10 and buildcfg::goos == "linux"

// For genstub, the type of stub required by the caller.
export const STUB_TOC = 0

export const STUB_PCREL = 1

let stub_strs = ["_callstub_toc", "_callstub_pcrel"]

export const OP_TOCRESTORE = 0xe8410018

export const OP_TOCSAVE = 0xf8410018

export const OP_NOP = 0x60000000

export const OP_BL = 0x48000001

export const OP_BCTR = 0x4e800420

export const OP_BCTRL = 0x4e800421

export const OP_BCL = 0x40000001

export const OP_ADDI = 0x38000000

export const OP_ADDIS = 0x3c000000

export const OP_LD = 0xe8000000

export const OP_PLA_PFX = 0x06100000

export const OP_PLA_SFX = 0x38000000

export const OP_PLD_PFX_PCREL = 0x04100000

export const OP_PLD_SFX = 0xe4000000

export const OP_MFLR = 0x7c0802a6

export const OP_MTLR = 0x7c0803a6

export const OP_MFCTR = 0x7c0902a6

export const OP_MTCTR = 0x7c0903a6

export const OP_ADDIS_R12_R2 = OP_ADDIS | (12 << 21) | (2 << 16)

export const OP_ADDIS_R12_R12 = OP_ADDIS | (12 << 21) | (12 << 16)

export const OP_ADDI_R12_R12 = OP_ADDI | (12 << 21) | (12 << 16)

export const OP_PLD_SFX_R12 = OP_PLD_SFX | (12 << 21)

export const OP_PLA_SFX_R12 = OP_PLA_SFX | (12 << 21)

export const OP_LIS_R12 = OP_ADDIS | (12 << 21)

export const OP_LD_R12_R12 = OP_LD | (12 << 21) | (12 << 16)

export const OP_MTCTR_R12 = OP_MTCTR | (12 << 21)

export const OP_MFLR_R12 = OP_MFLR | (12 << 21)

export const OP_MFLR_R0 = OP_MFLR | (0 << 21)

export const OP_MTLR_R0 = OP_MTLR | (0 << 21)

// This is a special, preferred form of bcl to obtain the next
// instruction address (NIA, aka PC+4) in LR.
export const OP_BCL_NIA = OP_BCL | (20 << 21) | (31 << 16) | (1 << 2)

// Masks to match opcodes
export const MASK_PLD_PFX = 0xfff70000

export const MASK_PLD_SFX = 0xfc1f0000

export const MASK_PLD_RT = 0x03e00000

export const MASK_OP_LD = 0xfc000003

export const MASK_OP_ADDIS = 0xfc000000

// Generate a stub to call between TOC and NOTOC functions. See genpltstub for more details about calling stubs.
// This is almost identical to genpltstub, except the location of the target symbol is known at link time.
function genstub(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, mutable r: loader::Reloc, ri: integer, s: loader::Sym, stub_type: integer) -> (loader::Sym, boolean) {
    let mutable first_use: boolean = false
    let mutable addend_str = ""
    if r.reloc.add() != 0 {
        addend_str = fmt::sprintf("%+d", r.reloc.add())
    }
    let stub_name = fmt::sprintf("%s%s.%s", stub_strs[stub_type], addend_str, ldr.sym_name(r.sym()))
    let mutable stub = ldr.create_sym_for_update(stub_name, 0)
    first_use = stub.size() == 0
    if first_use {
        when stub_type is {
            STUB_TOC => {
                stub.add_uint32(ctxt.target.arch, OP_TOCSAVE)
                stub.add_sym_ref(ctxt.target.arch, r.sym(), r.reloc.add(), objabi::R_ADDRPOWER_TOCREL_DS, 8)
                stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_ADDIS_R12_R2)
                stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_ADDI_R12_R12)
            }
            STUB_PCREL => {
                if buildcfg::goppc64 >= 10 {
                    stub.add_sym_ref(ctxt.target.arch, r.sym(), r.reloc.add(), objabi::R_ADDRPOWER_PCREL34, 8)
                    stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_PLA_PFX)
                    stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_PLA_SFX_R12)
                } else {
                    stub.add_uint32(ctxt.target.arch, OP_MFLR_R0)
                    stub.add_uint32(ctxt.target.arch, OP_BCL_NIA)
                    stub.add_uint32(ctxt.target.arch, OP_MFLR_R12)
                    stub.add_uint32(ctxt.target.arch, OP_MTLR_R0)
                    stub.add_sym_ref(ctxt.target.arch, r.sym(), r.reloc.add() + 8, objabi::R_ADDRPOWER_PCREL, 8)
                    stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_ADDIS_R12_R12)
                    stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_ADDI_R12_R12)
                }
            }
        }
        stub.add_uint32(ctxt.target.arch, OP_MTCTR_R12)
        stub.add_uint32(ctxt.target.arch, OP_BCTR)
        stub.set_type(sym::STEXT)
    }
    let mutable su = ldr.make_symbol_updater(s)
    su.set_reloc_sym(ri, stub.sym())
    when stub_type is {
        STUB_TOC => {
            rewritetoinsn(&ctxt.target, ldr, su, (r.reloc.off() + 4) as int64, 0xFFFFFFFF, OP_NOP, OP_TOCRESTORE)
        }
    }
    return (stub.sym(), first_use)
}

function genpltstub(ctxt: &ld::Link, mutable ldr: &loader::Loader, mutable r: loader::Reloc, ri: integer, s: loader::Sym) -> (loader::Sym, boolean) {
    let mutable first_use: boolean = false
    addpltsym(ctxt, ldr, r.sym())
    let mutable stub_type = 0
    let mutable stub_type_str = ""
    if r.type() == objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24 as objabi::RelocType) or (not ldr.attr_external(s) and ldr.attr_shared(s) and not has_p_crel) {
        stub_type_str = "_tocrel"
        stub_type = 1
    } else {
        stub_type_str = "_notoc"
        stub_type = 3
    }
    let n = fmt::sprintf("_pltstub%s.%s", stub_type_str, ldr.sym_name(r.sym()))
    let mutable stub = ldr.create_sym_for_update(n, 0)
    first_use = stub.size() == 0
    if first_use {
        gencallstub(ctxt, ldr, stub_type, stub, r.sym())
    }
    let mutable su = ldr.make_symbol_updater(s)
    su.set_reloc_sym(ri, stub.sym())
    if stub_type == 1 {
        su.make_writable()
        let p = su.data()
        let mutable nop: uint32 = 0
        if p.length() >= (r.reloc.off() + 8) as integer {
            nop = ctxt.target.arch.byte_order.uint32(p[r.reloc.off() + 4..])
        }
        if nop != OP_NOP {
            ldr.errorf(s, "Symbol %s is missing toc restoration slot at offset %d", ldr.sym_name(s), r.reloc.off() + 4)
        }
        ctxt.target.arch.byte_order.put_uint32(p[r.reloc.off() + 4..], OP_TOCRESTORE)
    }
    return (stub.sym(), first_use)
}

// Scan relocs and generate PLT stubs and generate/fixup ABI defined functions created by the linker.
function genstubs(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    let mutable stubs: [loader::Sym] = nil
    let mutable abifuncs: [loader::Sym] = nil
    for s in ctxt.textp {
        let mutable relocs = ldr.relocs(s)
        {
            let mutable i = 0
            while i < relocs.count() {
                {
                    let mutable r = relocs.at(i)
                    when r.type() is {
                        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24 as objabi::RelocType) | objabi::R_CALLPOWER => {
                            {
                                let t = ldr.sym_type(r.sym())
                                when {
                                    t == sym::SDYNIMPORT => {
                                        {
                                            let (sym, first_use) = genpltstub(ctxt, ldr, r, i, s)
                                            if first_use {
                                                stubs = stubs.appending(sym)
                                            }
                                        }
                                    }
                                    t == sym::SXREF => {
                                        let targ_name = ldr.sym_name(r.sym())
                                        if strings::has_prefix(targ_name, "_save") or strings::has_prefix(targ_name, "_rest") {
                                            {
                                                let (sym, first_use) = rewrite_abi_func_reloc(ctxt, ldr, targ_name, r)
                                                if first_use {
                                                    abifuncs = abifuncs.appending(sym)
                                                }
                                            }
                                        }
                                    }
                                    t.is_text() => {
                                        let targ = r.sym()
                                        if (ldr.attr_external(targ) and ldr.sym_localentry(targ) != 1) or not ldr.attr_external(targ) {
                                        } else {
                                            {
                                                let (sym, first_use) = genstub(ctxt, ldr, r, i, s, STUB_TOC)
                                                if first_use {
                                                    stubs = stubs.appending(sym)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24_P9_NOTOC as objabi::RelocType) => {
                            {
                                let rt = ldr.sym_type(r.sym())
                                when {
                                    rt == sym::SDYNIMPORT => {
                                        {
                                            let (sym, first_use) = genpltstub(ctxt, ldr, r, i, s)
                                            if first_use {
                                                stubs = stubs.appending(sym)
                                            }
                                        }
                                    }
                                    rt == sym::SXREF => {
                                        ldr.errorf(s, "Unsupported NOTOC external reference call into %s", ldr.sym_name(r.sym()))
                                    }
                                    rt.is_text() => {
                                        let targ = r.sym()
                                        if (ldr.attr_external(targ) and ldr.sym_localentry(targ) <= 1) or (not ldr.attr_external(targ) and (not ldr.attr_shared(targ) or has_p_crel)) {
                                        } else {
                                            {
                                                let (sym, first_use) = genstub(ctxt, ldr, r, i, s, STUB_PCREL)
                                                if first_use {
                                                    stubs = stubs.appending(sym)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24_NOTOC as objabi::RelocType) => {
                            {
                                let rt = ldr.sym_type(r.sym())
                                when {
                                    rt == sym::SDYNIMPORT => {
                                        {
                                            let (sym, first_use) = genpltstub(ctxt, ldr, r, i, s)
                                            if first_use {
                                                stubs = stubs.appending(sym)
                                            }
                                        }
                                    }
                                    rt == sym::SXREF => {
                                        ldr.errorf(s, "Unsupported NOTOC external reference call into %s", ldr.sym_name(r.sym()))
                                    }
                                    rt.is_text() => {
                                        let targ = r.sym()
                                        if (ldr.attr_external(targ) and ldr.sym_localentry(targ) <= 1) or (not ldr.attr_external(targ) and (not ldr.attr_shared(targ) or has_p_crel)) {
                                        } else {
                                            {
                                                let (sym, first_use) = genstub(ctxt, ldr, r, i, s, STUB_PCREL)
                                                if first_use {
                                                    stubs = stubs.appending(sym)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_PLTSEQ as objabi::RelocType) => {
                            if ldr.sym_type(r.sym()).is_text() {
                                let su = ldr.make_symbol_updater(s)
                                const MASK_OP_MTCTR = (63 << 26) | (0x3FF << 11) | (0x1FF << 1)
                                rewritetonop(&ctxt.target, ldr, su, r.reloc.off() as int64, MASK_OP_MTCTR, OP_MTCTR)
                            }
                        }
                        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_PLTCALL as objabi::RelocType) => {
                            if ldr.sym_type(r.sym()).is_text() {
                                let mutable su = ldr.make_symbol_updater(s)
                                rewritetoinsn(&ctxt.target, ldr, su, r.reloc.off() as int64, 0xFFFFFFFF, OP_BCTRL, OP_BL)
                                su.set_reloc_type(i, objabi::R_CALLPOWER)
                                let local_eoffset = ldr.sym_localentry(r.sym()) as int64
                                if local_eoffset == 1 {
                                    ldr.errorf(s, "Unsupported NOTOC call to %s", ldr.sym_name(r.sym()))
                                }
                                su.set_reloc_add(i, r.reloc.add() + local_eoffset)
                                r.reloc.set_siz(4)
                                rewritetonop(&ctxt.target, ldr, su, (r.reloc.off() + 4) as int64, 0xFFFFFFFF, OP_TOCRESTORE)
                            }
                        }
                    }
                }
                i += 1
            }
        }
    }
    stubs = stubs.extend(abifuncs)
    ctxt.textp = stubs.extend(ctxt.textp)
}

function genaddmoduledata(ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    let (mutable initfunc, addmoduledata) = ld::prepare_addmoduledata(ctxt)
    if initfunc == nil {
        return
    }
    let o = function(op: uint32) {
        initfunc.add_uint32(ctxt.target.arch, op)
    }
    if not has_p_crel {
        let sz = initfunc.add_sym_ref(ctxt.target.arch, ctxt.arch_syms.dot_toc[0], 0, objabi::R_ADDRPOWER_PCREL, 8)
        initfunc.set_uint32(ctxt.target.arch, sz - 8, 0x3c4c0000)
        initfunc.set_uint32(ctxt.target.arch, sz - 4, 0x38420000)
    }
    o(OP_MFLR_R0)
    o(0xf801ffe1)
    let mutable tgt: loader::Sym = 0
    {
        let s = ldr.lookup("local.moduledata", 0)
        if s != 0 {
            tgt = s
        } else {
            {
                let s = ldr.lookup("local.pluginmoduledata", 0)
                if s != 0 {
                    tgt = s
                } else {
                    tgt = ldr.lookup_or_create_sym("runtime.firstmoduledata", 0)
                }
            }
        }
    }
    if not has_p_crel {
        let sz = initfunc.add_sym_ref(ctxt.target.arch, tgt, 0, objabi::R_ADDRPOWER_GOT, 8)
        initfunc.set_uint32(ctxt.target.arch, sz - 8, 0x3c620000)
        initfunc.set_uint32(ctxt.target.arch, sz - 4, 0xe8630000)
    } else {
        let sz = initfunc.add_sym_ref(ctxt.target.arch, tgt, 0, objabi::R_ADDRPOWER_GOT_PCREL34, 8)
        initfunc.set_uint32(ctxt.target.arch, sz - 8, OP_PLD_PFX_PCREL)
        initfunc.set_uint32(ctxt.target.arch, sz - 4, OP_PLD_SFX | (3 << 21))
    }
    let sz = initfunc.add_sym_ref(ctxt.target.arch, addmoduledata, 0, objabi::R_CALLPOWER, 4)
    initfunc.set_uint32(ctxt.target.arch, sz - 4, OP_BL)
    o(OP_NOP)
    o(0xe8010000)
    o(OP_MTLR_R0)
    o(0x38210020)
    o(0x4e800020)
}

// Rewrite ELF (v1 or v2) calls to _savegpr0_n, _savegpr1_n, _savefpr_n, _restfpr_n, _savevr_m, or
// _restvr_m (14<=n<=31, 20<=m<=31). Redirect them to runtime.elf_restgpr0+(n-14)*4,
// runtime.elf_restvr+(m-20)*8, and similar.
// These functions are defined in the ELFv2 ABI (generated when using gcc -Os option) to save and
// restore callee-saved registers (as defined in the PPC64 ELF ABIs) from registers n or m to 31 of
// the named type. R12 and R0 are sometimes used in exceptional ways described in the ABI.
// Final note, this is only needed when linking internally. The external linker will generate these
// functions if they are used.
function rewrite_abi_func_reloc(ctxt: &ld::Link, mutable ldr: &loader::Loader, tname: string, mutable r: loader::Reloc) -> (loader::Sym, boolean) {
    let mutable first_use: boolean = false
    let s = strings::split(tname, "_")
    if s.length() != 3 {
        return (0, false)
    }
    let mutable min_reg = 14
    let mutable off_mul = 4
    when s[1] is {
        "savegpr0" | "savegpr1" | "savefpr" => {
        }
        "restgpr0" | "restgpr1" | "restfpr" => {
        }
        "savevr" | "restvr" => {
            min_reg = 20
            off_mul = 8
        }
        _ => {
            return (0, false)
        }
    }
    let (n, e) = strconv::atoi(s[2])
    if e != nil or n < min_reg or n > 31 or r.reloc.add() != 0 {
        return (0, false)
    }
    let ts = ldr.lookup_or_create_sym("runtime.elf_" + s[1], 0)
    r.set_sym(ts)
    r.reloc.set_add(((n - min_reg) * off_mul) as int64)
    first_use = not ldr.attr_reachable(ts)
    if first_use {
        ldr.set_attr_reachable(ts, true)
    }
    return (ts, first_use)
}

function gentext(mutable ctxt: &ld::Link, ldr: &loader::Loader) {
    if ctxt.dynlinking_go() {
        genaddmoduledata(ctxt, ldr)
    }
    if ctxt.target.link_mode == ld::LINK_INTERNAL {
        genstubs(ctxt, ldr)
    }
}

// Create a calling stub. The stubType maps directly to the properties listed in the ELFv2 1.5
// section 4.2.5.3.
// There are 3 cases today (as paraphrased from the ELFv2 document):
// 1. R2 holds the TOC pointer on entry. The call stub must save R2 into the ELFv2 TOC stack save slot.
// 2. R2 holds the TOC pointer on entry. The caller has already saved R2 to the TOC stack save slot.
// 3. R2 does not hold the TOC pointer on entry. The caller has no expectations of R2.
// Go only needs case 1 and 3 today. Go symbols which have AttrShare set could use case 2, but case 1 always
// works in those cases too.
function gencallstub(ctxt: &ld::Link, mutable ldr: &loader::Loader, stub_type: integer, mutable stub: &loader::SymbolBuilder, targ: loader::Sym) {
    let plt = ctxt.arch_syms.plt
    stub.set_type(sym::STEXT)
    when stub_type is {
        1 => {
            stub.add_uint32(ctxt.target.arch, OP_TOCSAVE)
            stub.add_sym_ref(ctxt.target.arch, plt, ldr.sym_plt(targ) as int64, objabi::R_ADDRPOWER_TOCREL_DS, 8)
            stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_ADDIS_R12_R2)
            stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_LD_R12_R12)
        }
        3 => {
            if buildcfg::goppc64 >= 10 {
                stub.add_sym_ref(ctxt.target.arch, plt, ldr.sym_plt(targ) as int64, objabi::R_ADDRPOWER_PCREL34, 8)
                stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_PLD_PFX_PCREL)
                stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_PLD_SFX_R12)
            } else if not is_linking_pic(ctxt) {
                stub.add_sym_ref(ctxt.target.arch, plt, ldr.sym_plt(targ) as int64, objabi::R_ADDRPOWER_DS, 8)
                stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_LIS_R12)
                stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_LD_R12_R12)
            } else {
                stub.add_uint32(ctxt.target.arch, OP_MFLR_R0)
                stub.add_uint32(ctxt.target.arch, OP_BCL_NIA)
                stub.add_uint32(ctxt.target.arch, OP_MFLR_R12)
                stub.add_uint32(ctxt.target.arch, OP_MTLR_R0)
                stub.add_sym_ref(ctxt.target.arch, plt, (ldr.sym_plt(targ) as int64) + 8, objabi::R_ADDRPOWER_PCREL, 8)
                stub.set_uint32(ctxt.target.arch, stub.size() - 8, OP_ADDIS_R12_R12)
                stub.set_uint32(ctxt.target.arch, stub.size() - 4, OP_ADDI_R12_R12)
                stub.add_uint32(ctxt.target.arch, OP_LD_R12_R12)
            }
        }
        _ => {
            log::fatalf("gencallstub does not support ELFv2 ABI property %d", stub_type)
        }
    }
    stub.add_uint32(ctxt.target.arch, OP_MTCTR_R12)
    stub.add_uint32(ctxt.target.arch, OP_BCTR)
}

// Rewrite the instruction at offset into newinsn. Also, verify the
// existing instruction under mask matches the check value.
function rewritetoinsn(target: &ld::Target, mutable ldr: &loader::Loader, mutable su: &loader::SymbolBuilder, offset: int64, mask: uint32, check: uint32, newinsn: uint32) {
    su.make_writable()
    let op = target.arch.byte_order.uint32(su.data()[offset..])
    if op & mask != check {
        ldr.errorf(su.sym(), "Rewrite offset 0x%x to 0x%08X failed check (0x%08X&0x%08X != 0x%08X)", offset, newinsn, op, mask, check)
    }
    su.set_uint32(target.arch, offset, newinsn)
}

// Rewrite the instruction at offset into a hardware nop instruction. Also, verify the
// existing instruction under mask matches the check value.
function rewritetonop(target: &ld::Target, ldr: &loader::Loader, su: &loader::SymbolBuilder, offset: int64, mask: uint32, check: uint32) {
    rewritetoinsn(target, ldr, su, offset, mask, check, OP_NOP)
}

function adddynrel(mutable target: &ld::Target, ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, r: loader::Reloc, r_idx: integer) -> boolean {
    if target.is_elf_inner() {
        return addelfdynrel(target, ldr, syms, s, r, r_idx)
    } else if target.is_aix() {
        return ld::xcoffadddynrel(target, ldr, syms, s, r, r_idx)
    }
    return false
}

function addelfdynrel(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24_NOTOC as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24_P9_NOTOC as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLPOWER)
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_PPC64_REL24_NOTOC/R_PPC64_REL24_P9NOTOC for dyn import")
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL24 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_CALLPOWER)
            let local_eoffset = ldr.sym_localentry(targ) as int64
            if local_eoffset == 1 {
                ldr.errorf(s, "Unsupported NOTOC call to %s", targ)
            }
            su.set_reloc_add(r_idx, r.reloc.add() + local_eoffset)
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_PPC64_REL24 for dyn import")
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_PCREL34 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDRPOWER_PCREL34)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_GOT_PCREL34 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDRPOWER_PCREL34)
            if not targ_type.is_text() {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_PPC64_GLOB_DAT as uint32)
                su.set_reloc_sym(r_idx, syms.got)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            } else {
                rewritetoinsn(target, ldr, su, r.reloc.off() as int64, MASK_PLD_PFX, OP_PLD_PFX_PCREL, OP_PLA_PFX)
                let pla_sfx = (target.arch.byte_order.uint32(su.data()[r.reloc.off() + 4..]) & MASK_PLD_RT) | OP_PLA_SFX
                rewritetoinsn(target, ldr, su, (r.reloc.off() + 4) as int64, MASK_PLD_SFX, OP_PLD_SFX, pla_sfx)
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC_REL32 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            su.set_reloc_add(r_idx, r.reloc.add() + 4)
            if targ_type == sym::SDYNIMPORT {
                ldr.errorf(s, "unexpected R_PPC_REL32 for dyn import")
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_ADDR64 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_ADDR)
            if targ_type == sym::SDYNIMPORT {
                ld::adddynsym(ldr, target, syms, targ)
                let mutable rela = ldr.make_symbol_updater(syms.rela)
                rela.add_addr_plus(target.arch, s, r.reloc.off() as int64)
                rela.add_uint64(target.arch, elf::r_info(ldr.sym_dynid(targ) as uint32, elf::R_PPC64_ADDR64 as uint32))
                rela.add_uint64(target.arch, r.reloc.add() as uint64)
                su.set_reloc_type(r_idx, objabi::ELF_RELOC_OFFSET)
            } else if target.is_pie() and target.is_internal() {
                break
            }
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_TOC16 as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_LO | sym::RV_CHECK_OVERFLOW)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_TOC16_LO as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_LO)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_TOC16_HA as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_HA | sym::RV_CHECK_OVERFLOW)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_TOC16_HI as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_HI | sym::RV_CHECK_OVERFLOW)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_TOC16_DS as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_DS | sym::RV_CHECK_OVERFLOW)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_TOC16_LO_DS as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_DS)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL16_LO as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_LO)
            su.set_reloc_add(r_idx, r.reloc.add() + 2)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL16_HI as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_HI | sym::RV_CHECK_OVERFLOW)
            su.set_reloc_add(r_idx, r.reloc.add() + 2)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_REL16_HA as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            su.set_reloc_type(r_idx, objabi::R_PCREL)
            ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_HA | sym::RV_CHECK_OVERFLOW)
            su.set_reloc_add(r_idx, r.reloc.add() + 2)
            return true
        }
        objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_PLT16_HA as objabi::RelocType) | objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_PLT16_LO_DS as objabi::RelocType) => {
            let mutable su = ldr.make_symbol_updater(s)
            let is_plt16_lo_ds = r.type() == objabi::ELF_RELOC_OFFSET + (elf::R_PPC64_PLT16_LO_DS as objabi::RelocType)
            if is_plt16_lo_ds {
                ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_DS)
            } else {
                ldr.set_reloc_variant(s, r_idx, sym::RV_POWER_HA | sym::RV_CHECK_OVERFLOW)
            }
            su.set_reloc_type(r_idx, objabi::R_POWER_TOC)
            if targ_type == sym::SDYNIMPORT {
                ld::add_got_sym(target, ldr, syms, targ, elf::R_PPC64_GLOB_DAT as uint32)
                su.set_reloc_sym(r_idx, syms.got)
                su.set_reloc_add(r_idx, r.reloc.add() + (ldr.sym_got(targ) as int64))
            } else if targ_type.is_text() {
                if is_plt16_lo_ds {
                    rewritetonop(target, ldr, su, r.reloc.off() as int64, MASK_OP_LD, OP_LD)
                } else {
                    rewritetonop(target, ldr, su, r.reloc.off() as int64, MASK_OP_ADDIS, OP_ADDIS)
                }
                su.set_reloc_type(r_idx, objabi::ELF_RELOC_OFFSET)
            } else {
                ldr.errorf(s, "unexpected PLT relocation target symbol type %s", targ_type.string())
            }
            return true
        }
        _ => {
            if r.type() >= objabi::ELF_RELOC_OFFSET {
                ldr.errorf(s, "unexpected relocation type %d (%s)", r.type(), sym::reloc_name(target.arch, r.type()))
                return false
            }
        }
    }
    let mutable relocs = ldr.relocs(s)
    r = relocs.at(r_idx)
    when r.type() is {
        objabi::R_ADDR => {
            if ldr.sym_type(s).is_text() {
                log::fatalf("R_ADDR relocation in text symbol %s is unsupported\n", ldr.sym_name(s))
            }
            if target.is_pie() and target.is_internal() {
                when ldr.sym_name(s) is {
                    ".dynsym" | ".rela" | ".rela.plt" | ".got.plt" | ".dynamic" => {
                        return false
                    }
                }
            } else {
                {
                    let t = ldr.sym_type(s)
                    if not t.is_data() and not t.is_rodata() {
                        break
                    }
                }
            }
            let mutable rela = ldr.make_symbol_updater(syms.rela)
            rela.add_addr_plus(target.arch, s, r.reloc.off() as int64)
            if r.reloc.siz() == 8 {
                rela.add_uint64(target.arch, elf::r_info(0, elf::R_PPC64_RELATIVE as uint32))
            } else {
                ldr.errorf(s, "unexpected relocation for dynamic symbol %s", ldr.sym_name(targ))
            }
            rela.add_addr_plus(target.arch, targ, r.reloc.add())
            return true
        }
    }
    return false
}

function xcoffreloc1(arch: &sys::Arch, mutable out: &ld::OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, sectoff: int64) -> boolean {
    let rs = r.xsym
    let emit_reloc = function(v: uint16, off: uint64) {
        out.write64((sectoff as uint64) + off)
        out.write32(ldr.sym_dynid(rs) as uint32)
        out.write16(v)
    }
    let mutable v: uint16 = 0
    when r.type is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            v = ld::XCOFF_R_POS
            if r.size == 4 {
                v |= 0x1F << 8
            } else {
                v |= 0x3F << 8
            }
            emit_reloc(v, 0)
        }
        objabi::R_ADDRPOWER_TOCREL => {
        }
        objabi::R_ADDRPOWER_TOCREL_DS => {
            emit_reloc(ld::XCOFF_R_TOCU | (0x0F << 8), 2)
            emit_reloc(ld::XCOFF_R_TOCL | (0x0F << 8), 6)
        }
        objabi::R_POWER_TLS_LE => {
            emit_reloc(ld::XCOFF_R_TLS_LE | (0x0F << 8), 2)
        }
        objabi::R_CALLPOWER => {
            if r.size != 4 {
                return false
            }
            emit_reloc(ld::XCOFF_R_RBR | (0x19 << 8), 0)
        }
        objabi::R_XCOFFREF => {
            emit_reloc(ld::XCOFF_R_REF | (0x3F << 8), 0)
        }
        _ => {
            return false
        }
    }
    return true
}

function elfreloc1(ctxt: &ld::Link, mutable out: &ld::OutBuf, ldr: &loader::Loader, s: loader::Sym, r: loader::ExtReloc, ri: integer, mutable sectoff: int64) -> boolean {
    let rt = r.type
    let mutable fixup_be = 0 as int64
    if ctxt.target.arch.byte_order == binary::big_endian {
        fixup_be = 2
    }
    let write_elf_reloc = function(rtyp: elf::R_PPC64, offset: int64, sym: int32, addend: int64) {
        out.write64(offset as uint64)
        out.write64((rtyp as uint64) | ((sym as uint64) << 32))
        out.write64(addend as uint64)
    }
    let elfsym = ld::elf_sym_for_reloc(ctxt, r.xsym)
    when rt is {
        objabi::R_ADDR | objabi::R_DWARFSECREF => {
            when r.size is {
                4 => {
                    write_elf_reloc(elf::R_PPC64_ADDR32, sectoff, elfsym, r.xadd)
                }
                8 => {
                    write_elf_reloc(elf::R_PPC64_ADDR64, sectoff, elfsym, r.xadd)
                }
                _ => {
                    return false
                }
            }
        }
        objabi::R_ADDRPOWER_D34 => {
            write_elf_reloc(elf::R_PPC64_D34, sectoff, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER_PCREL34 => {
            write_elf_reloc(elf::R_PPC64_PCREL34, sectoff, elfsym, r.xadd)
        }
        objabi::R_POWER_TLS => {
            write_elf_reloc(elf::R_PPC64_TLS, sectoff, elfsym, r.xadd)
        }
        objabi::R_POWER_TLS_LE => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_TPREL16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_TPREL16_LO, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_POWER_TLS_LE_TPREL34 => {
            write_elf_reloc(elf::R_PPC64_TPREL34, sectoff, elfsym, r.xadd)
        }
        objabi::R_POWER_TLS_IE_PCREL34 => {
            write_elf_reloc(elf::R_PPC64_GOT_TPREL_PCREL34, sectoff, elfsym, r.xadd)
        }
        objabi::R_POWER_TLS_IE => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_GOT_TPREL16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_GOT_TPREL16_LO_DS, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_ADDR16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_ADDR16_LO, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER_DS => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_ADDR16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_ADDR16_LO_DS, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER_GOT => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_GOT16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_GOT16_LO_DS, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER_GOT_PCREL34 => {
            write_elf_reloc(elf::R_PPC64_GOT_PCREL34, sectoff, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER_PCREL => {
            sectoff += fixup_be
            let addend = r.xadd + fixup_be
            write_elf_reloc(elf::R_PPC64_REL16_HA, sectoff, elfsym, addend)
            write_elf_reloc(elf::R_PPC64_REL16_LO, sectoff + 4, elfsym, addend + 4)
        }
        objabi::R_ADDRPOWER_TOCREL => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_TOC16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_TOC16_LO, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_ADDRPOWER_TOCREL_DS => {
            sectoff += fixup_be
            write_elf_reloc(elf::R_PPC64_TOC16_HA, sectoff, elfsym, r.xadd)
            write_elf_reloc(elf::R_PPC64_TOC16_LO_DS, sectoff + 4, elfsym, r.xadd)
        }
        objabi::R_CALLPOWER => {
            if r.size != 4 {
                return false
            }
            if not has_p_crel {
                write_elf_reloc(elf::R_PPC64_REL24, sectoff, elfsym, r.xadd)
            } else {
                write_elf_reloc(elf::R_PPC64_REL24_NOTOC, sectoff, elfsym, r.xadd)
            }
        }
        _ => {
            return false
        }
    }
    return true
}

function elfsetupplt(ctxt: &ld::Link, ldr: &loader::Loader, mutable plt: &loader::SymbolBuilder, got: &loader::SymbolBuilder, dynamic: loader::Sym) {
    if plt.size() == 0 {
        plt.set_size(16)
    }
}

function machoreloc1(_: &sys::Arch, _: &ld::OutBuf, _: &loader::Loader, _: loader::Sym, _: loader::ExtReloc, _: int64) -> boolean {
    return false
}

// Return the value of .TOC. for symbol s
function symtoc(mutable ldr: &loader::Loader, syms: &ld::ArchSyms, s: loader::Sym) -> int64 {
    let mutable v = ldr.sym_version(s)
    {
        let out = ldr.outer_sym(s)
        if out != 0 {
            v = ldr.sym_version(out)
        }
    }
    let toc = syms.dot_toc[v]
    if toc == 0 {
        ldr.errorf(s, "TOC-relative relocation in object without .TOC.")
        return 0
    }
    return ldr.sym_value(toc)
}

// archreloctoc relocates a TOC relative symbol.
function archreloctoc(mutable ldr: &loader::Loader, mutable target: &ld::Target, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, val: int64) -> int64 {
    let rs = r.sym()
    let mutable o1: uint32 = 0
    let mutable o2: uint32 = 0
    let mutable t: int64 = 0
    let mutable use_addi = false
    if target.is_big_endian() {
        o1 = (val >> 32) as uint32
        o2 = val as uint32
    } else {
        o1 = val as uint32
        o2 = (val >> 32) as uint32
    }
    if target.is_aix() {
        if not strings::has_prefix(ldr.sym_name(rs), "TOC.") {
            ldr.errorf(s, "archreloctoc called for a symbol without TOC anchor")
        }
        let mutable relocs = ldr.relocs(rs)
        let tar_sym = relocs.at(0).sym()
        if target.is_internal() and tar_sym != 0 and ldr.attr_reachable(tar_sym) and ldr.sym_sect(tar_sym).seg == &ld::segdata {
            t = ldr.sym_value(tar_sym) + r.reloc.add() - ldr.sym_value(syms.toc)
            o2 = (o2 & 0x03FF0000) | (0xE << 26)
            use_addi = true
        } else {
            t = ldr.sym_value(rs) + r.reloc.add() - ldr.sym_value(syms.toc)
        }
    } else {
        t = ldr.sym_value(rs) + r.reloc.add() - symtoc(ldr, syms, s)
    }
    if t != t as int32 as int64 {
        ldr.errorf(s, "TOC relocation for %s is too big to relocate %s: 0x%x", ldr.sym_name(s), rs, t)
    }
    if t & 0x8000 != 0 {
        t += 0x10000
    }
    o1 |= ((t >> 16) & 0xFFFF) as uint32
    when r.type() is {
        objabi::R_ADDRPOWER_TOCREL_DS => {
            if use_addi {
                o2 |= (t as uint32) & 0xFFFF
            } else {
                if t & 3 != 0 {
                    ldr.errorf(s, "bad DS reloc for %s: %d", ldr.sym_name(s), ldr.sym_value(rs))
                }
                o2 |= (t as uint32) & 0xFFFC
            }
        }
        objabi::R_ADDRPOWER_TOCREL => {
            o2 |= (t as uint32) & 0xffff
        }
        _ => {
            return -1
        }
    }
    if target.is_big_endian() {
        return ((o1 as int64) << 32) | (o2 as int64)
    }
    return ((o2 as int64) << 32) | (o1 as int64)
}

// archrelocaddr relocates a symbol address.
// This code is for linux only.
function archrelocaddr(mutable ldr: &loader::Loader, mutable target: &ld::Target, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, val: int64) -> int64 {
    let rs = r.sym()
    if target.is_aix() {
        ldr.errorf(s, "archrelocaddr called for %s relocation\n", ldr.sym_name(rs))
    }
    let (mutable o1, mutable o2) = unpack_inst_pair(target, val)
    let mutable t = ldr.sym_addr(rs) + r.reloc.add()
    if t < 0 or t >= 1 << 31 {
        ldr.errorf(s, "relocation for %s is too big (>=2G): 0x%x", ldr.sym_name(s), ldr.sym_value(rs))
    }
    when r.type() is {
        objabi::R_ADDRPOWER_PCREL34 => {
            t -= ldr.sym_value(s) + (r.reloc.off() as int64)
            o1 &= ~(0x3ffff as uint32)
            o2 &= ~(0x0ffff as uint32)
            o1 |= compute_prefix34_hi(t)
            o2 |= compute_lo(t as int32)
        }
        objabi::R_ADDRPOWER_D34 => {
            o1 &= ~(0x3ffff as uint32)
            o2 &= ~(0x0ffff as uint32)
            o1 |= compute_prefix34_hi(t)
            o2 |= compute_lo(t as int32)
        }
        objabi::R_ADDRPOWER => {
            o1 &= ~(0xffff as uint32)
            o2 &= ~(0xffff as uint32)
            o1 |= compute_ha(t as int32)
            o2 |= compute_lo(t as int32)
        }
        objabi::R_ADDRPOWER_DS => {
            o1 &= ~(0xffff as uint32)
            o2 &= ~(0xfffc as uint32)
            o1 |= compute_ha(t as int32)
            o2 |= compute_lo(t as int32)
            if t & 3 != 0 {
                ldr.errorf(s, "bad DS reloc for %s: %d", ldr.sym_name(s), ldr.sym_value(rs))
            }
        }
        _ => {
            return -1
        }
    }
    return pack_inst_pair(target, o1, o2)
}

// Determine if the code was compiled so that the TOC register R2 is initialized and maintained.
function r2_valid(ctxt: &ld::Link) -> boolean {
    return is_linking_pic(ctxt)
}

// Determine if this is linking a position-independent binary.
function is_linking_pic(mutable ctxt: &ld::Link) -> boolean {
    when ctxt.target.build_mode is {
        ld::BUILD_MODE_C_ARCHIVE | ld::BUILD_MODE_C_SHARED | ld::BUILD_MODE_PIE | ld::BUILD_MODE_SHARED | ld::BUILD_MODE_PLUGIN => {
            return true
        }
    }
    return ctxt.target.is_shared_go_link()
}

// resolve direct jump relocation r in s, and add trampoline if necessary.
function trampoline(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, ri: integer, rs: loader::Sym, s: loader::Sym) {
    if ctxt.target.is_external() and r2_valid(ctxt) {
        return
    }
    let mutable relocs = ldr.relocs(s)
    let mutable r = relocs.at(ri)
    let mutable t: int64 = 0
    if ldr.sym_value(rs) != 0 {
        t = ldr.sym_value(rs) + r.reloc.add() - (ldr.sym_value(s) + (r.reloc.off() as int64))
    }
    when r.type() is {
        objabi::R_CALLPOWER => {
            if (ctxt.target.is_external() and ldr.sym_sect(s) != ldr.sym_sect(rs)) or (ctxt.target.is_internal() and (((t << 6) as int32) >> 6) as int64 != t) or ldr.sym_value(rs) == 0 or (*ld::flag_debug_tramp > 1 and ldr.sym_pkg(s) != ldr.sym_pkg(rs)) {
                let mutable tramp: loader::Sym = 0
                {
                    let mutable i = 0
                    loop {
                        let o_name = ldr.sym_name(rs)
                        let mutable name = o_name
                        if r.reloc.add() == 0 {
                            name += fmt::sprintf("-tramp%d", i)
                        } else {
                            name += fmt::sprintf("%+x-tramp%d", r.reloc.add(), i)
                        }
                        tramp = ldr.lookup_or_create_sym(name, ldr.sym_version(rs))
                        if o_name == "runtime.deferreturn" {
                            ldr.set_is_defer_return_tramp(tramp, true)
                        }
                        if ldr.sym_value(tramp) == 0 {
                            break
                        }
                        t = ldr.sym_value(tramp) - (ldr.sym_value(s) + (r.reloc.off() as int64))
                        if (ctxt.target.is_internal() and (((t << 6) as int32) >> 6) as int64 == t) or (ctxt.target.is_external() and ldr.sym_sect(s) == ldr.sym_sect(tramp)) {
                            break
                        }
                        i += 1
                    }
                }
                if ldr.sym_type(tramp) == 0 {
                    let trampb = ldr.make_symbol_updater(tramp)
                    ctxt.add_tramp(trampb, ldr.sym_type(s))
                    gentramp(ctxt, ldr, trampb, rs, r.reloc.add())
                }
                let mutable sb = ldr.make_symbol_updater(s)
                let mutable relocs = sb.relocs()
                let mutable r = relocs.at(ri)
                r.set_sym(tramp)
                r.reloc.set_add(0)
            }
        }
        _ => {
            ctxt.errorf(s, "trampoline called with non-jump reloc: %d (%s)", r.type(), sym::reloc_name(ctxt.target.arch, r.type()))
        }
    }
}

function gentramp(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, mutable tramp: &loader::SymbolBuilder, target: loader::Sym, offset: int64) {
    tramp.set_size(16)
    let p = ([byte])::with_length(tramp.size())
    let mutable o1: uint32 = 0
    let mutable o2: uint32 = 0
    if strings::has_prefix(ldr.sym_name(target), "runtime.elf_") {
        log::fatalf("Internal linker does not support trampolines to ELFv2 ABI" + " register save/restore function %s", ldr.sym_name(target))
    }
    if ctxt.target.is_aix() {
        o1 = OP_ADDIS_R12_R2 as uint32
        o2 = OP_LD_R12_R12 as uint32
        let mutable toctramp = ldr.create_sym_for_update("TOC." + ldr.sym_name(tramp.sym()), 0)
        toctramp.set_type(sym::SXCOFFTOC)
        toctramp.add_addr_plus(ctxt.target.arch, target, offset)
        let (mutable r, _) = tramp.add_rel(objabi::R_ADDRPOWER_TOCREL_DS)
        r.reloc.set_off(0)
        r.reloc.set_siz(8)
        r.set_sym(toctramp.sym())
    } else if has_p_crel {
        o1 = OP_PLA_PFX as uint32
        o2 = OP_PLA_SFX_R12 as uint32
        let (mutable r, _) = tramp.add_rel(objabi::R_ADDRPOWER_PCREL34)
        r.reloc.set_off(0)
        r.reloc.set_siz(8)
        r.set_sym(target)
        r.reloc.set_add(offset)
    } else {
        o1 = OP_LIS_R12 as uint32
        o2 = OP_ADDI_R12_R12 as uint32
        let mutable t = ldr.sym_value(target)
        if t == 0 or r2_valid(ctxt) or ctxt.target.is_external() {
            let (mutable r, _) = tramp.add_rel(objabi::R_ADDRPOWER)
            if r2_valid(ctxt) {
                o1 |= (2 << 16) as uint32
                r.set_type(objabi::R_ADDRPOWER_TOCREL)
            }
            r.reloc.set_off(0)
            r.reloc.set_siz(8)
            r.set_sym(target)
            r.reloc.set_add(offset)
        } else {
            t += offset
            o1 |= ((t as uint32) + 0x8000) >> 16
            o2 |= (t as uint32) & 0xFFFF
        }
    }
    let o3 = OP_MTCTR_R12 as uint32
    let o4 = OP_BCTR as uint32
    ctxt.target.arch.byte_order.put_uint32(p, o1)
    ctxt.target.arch.byte_order.put_uint32(p[4..], o2)
    ctxt.target.arch.byte_order.put_uint32(p[8..], o3)
    ctxt.target.arch.byte_order.put_uint32(p[12..], o4)
    tramp.set_data(p)
}

// Unpack a pair of 32 bit instruction words from
// a 64 bit relocation into instN and instN+1 in endian order.
function unpack_inst_pair(mutable target: &ld::Target, r: int64) -> (uint32, uint32) {
    if target.is_big_endian() {
        return ((r >> 32) as uint32, r as uint32)
    }
    return (r as uint32, (r >> 32) as uint32)
}

// Pack a pair of 32 bit instruction words o1, o2 into 64 bit relocation
// in endian order.
function pack_inst_pair(mutable target: &ld::Target, o1: uint32, o2: uint32) -> int64 {
    if target.is_big_endian() {
        return ((o1 as int64) << 32) | (o2 as int64)
    }
    return (o1 as int64) | ((o2 as int64) << 32)
}

// Compute the high-adjusted value (always a signed 32b value) per the ELF ABI.
// The returned value is always 0 <= x <= 0xFFFF.
function compute_ha(val: int32) -> uint32 {
    return ((val + 0x8000) >> 16) as uint16 as uint32
}

// Compute the low value (the lower 16 bits of any 32b value) per the ELF ABI.
// The returned value is always 0 <= x <= 0xFFFF.
function compute_lo(val: int32) -> uint32 {
    return val as uint16 as uint32
}

// Compute the high 18 bits of a signed 34b constant. Used to pack the high 18 bits
// of a prefix34 relocation field. This assumes the input is already restricted to
// 34 bits.
function compute_prefix34_hi(val: int64) -> uint32 {
    return ((val >> 16) & 0x3FFFF) as uint32
}

function compute_tlsle_reloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, rs: loader::Sym, s: loader::Sym) -> int64 {
    let mutable v = ldr.sym_value(rs) - 0x7000
    if target.is_aix() {
        v -= 0x800
    }
    if v as int32 as int64 != v {
        ldr.errorf(s, "TLS offset out of range %d", v)
    }
    return v
}

function archreloc(mutable target: &ld::Target, mutable ldr: &loader::Loader, syms: &ld::ArchSyms, mutable r: loader::Reloc, s: loader::Sym, mutable val: int64) -> (int64, integer, boolean) {
    let mutable n_ext_reloc: integer = 0
    let rs = r.sym()
    if target.is_external() {
        {
            let rt = r.type()
            when rt is {
                objabi::R_POWER_TLS | objabi::R_POWER_TLS_IE_PCREL34 | objabi::R_POWER_TLS_LE_TPREL34 | objabi::R_ADDRPOWER_GOT_PCREL34 => {
                    n_ext_reloc = 1
                    return (val, n_ext_reloc, true)
                }
                objabi::R_POWER_TLS_LE | objabi::R_POWER_TLS_IE => {
                    if target.is_aix() and rt == objabi::R_POWER_TLS_LE {
                        // Fixup val, an addis/addi pair of instructions, which generate a 32b displacement
                        // from the threadpointer (R13), into a 16b relocation. XCOFF only supports 16b
                        // TLS LE relocations. Likewise, verify this is an addis/addi sequence.
                        const EXPECTED_OPCODES = 0x3C00000038000000
                        const EXPECTED_OPMASKS = 0xFC000000FC000000
                        if (val as uint64) & EXPECTED_OPMASKS != EXPECTED_OPCODES {
                            ldr.errorf(s, "relocation for %s+%d is not an addis/addi pair: %16x", ldr.sym_name(rs), r.reloc.off(), val as uint64)
                        }
                        let mutable nval = ((0x380d0000 as uint32 as int64) | (val & 0x03e00000)) << 32
                        nval |= OP_NOP as int64
                        val = nval
                        n_ext_reloc = 1
                    } else {
                        n_ext_reloc = 2
                    }
                    return (val, n_ext_reloc, true)
                }
                objabi::R_ADDRPOWER | objabi::R_ADDRPOWER_DS | objabi::R_ADDRPOWER_TOCREL | objabi::R_ADDRPOWER_TOCREL_DS | objabi::R_ADDRPOWER_GOT | objabi::R_ADDRPOWER_PCREL => {
                    n_ext_reloc = 2
                    if not target.is_aix() {
                        return (val, n_ext_reloc, true)
                    }
                }
                objabi::R_CALLPOWER | objabi::R_ADDRPOWER_D34 | objabi::R_ADDRPOWER_PCREL34 => {
                    n_ext_reloc = 1
                    if not target.is_aix() {
                        return (val, n_ext_reloc, true)
                    }
                }
                _ => {
                    if not target.is_aix() {
                        return (val, n_ext_reloc, false)
                    }
                }
            }
        }
    }
    when r.type() is {
        objabi::R_ADDRPOWER_TOCREL | objabi::R_ADDRPOWER_TOCREL_DS => {
            return (archreloctoc(ldr, target, syms, r, s, val), n_ext_reloc, true)
        }
        objabi::R_ADDRPOWER | objabi::R_ADDRPOWER_DS | objabi::R_ADDRPOWER_D34 | objabi::R_ADDRPOWER_PCREL34 => {
            return (archrelocaddr(ldr, target, syms, r, s, val), n_ext_reloc, true)
        }
        objabi::R_CALLPOWER => {
            let mutable t = ldr.sym_value(rs) + r.reloc.add() - (ldr.sym_value(s) + (r.reloc.off() as int64))
            let tgt_name = ldr.sym_name(rs)
            if not has_p_crel and not ldr.attr_external(rs) and ldr.attr_shared(rs) and tgt_name != "runtime.duffzero" and tgt_name != "runtime.duffcopy" {
                if r.reloc.add() == 0 and ldr.sym_type(rs).is_text() {
                    t += 8
                }
            }
            if t & 3 != 0 {
                ldr.errorf(s, "relocation for %s+%d is not aligned: %d", ldr.sym_name(rs), r.reloc.off(), t)
            }
            if (((t << 6) as int32) >> 6) as int64 != t {
                ldr.errorf(s, "direct call too far: %s %x", ldr.sym_name(rs), t)
            }
            return (val | (((t as uint32) & ~(0xfc000003 as uint32)) as int64), n_ext_reloc, true)
        }
        objabi::R_POWER_TOC => {
            return (ldr.sym_value(rs) + r.reloc.add() - symtoc(ldr, syms, s), n_ext_reloc, true)
        }
        objabi::R_ADDRPOWER_PCREL => {
            let t = ldr.sym_value(rs) + r.reloc.add() - (ldr.sym_value(s) + (r.reloc.off() as int64))
            let (mutable ha, mutable l) = unpack_inst_pair(target, val)
            l |= compute_lo(t as int32)
            ha |= compute_ha(t as int32)
            return (pack_inst_pair(target, ha, l), n_ext_reloc, true)
        }
        objabi::R_POWER_TLS => {
            const OP_ADD = (31 << 26) | (266 << 1)
            const MASK_OP_ADD = (0x3F << 26) | (0x1FF << 1)
            if val & MASK_OP_ADD != OP_ADD {
                ldr.errorf(s, "R_POWER_TLS reloc only supports XO form ADD, not %08X", val)
            }
            if (val >> 11) & 0x1F != 13 {
                ldr.errorf(s, "R_POWER_TLS reloc requires R13 in RB (%08X).", val as uint32)
            }
            return (val, n_ext_reloc, true)
        }
        objabi::R_POWER_TLS_IE => {
            if not (target.is_pie() and target.is_elf_inner()) {
                log::fatalf("cannot handle R_POWER_TLS_IE (sym %s) when linking non-PIE, non-ELF binaries internally", ldr.sym_name(s))
            }
            const OP_MASK = 0x3F << 26
            const OP_RA_MASK = 0x1F << 16
            let mask = pack_inst_pair(target, OP_RA_MASK, OP_MASK)
            let addi_op = pack_inst_pair(target, 0, OP_ADDI)
            val &= ~mask
            val |= addi_op
            {
                let v = compute_tlsle_reloc(target, ldr, rs, s)
                let (mutable o1, mutable o2) = unpack_inst_pair(target, val)
                o1 |= compute_ha(v as int32)
                o2 |= compute_lo(v as int32)
                return (pack_inst_pair(target, o1, o2), n_ext_reloc, true)
            }
        }
        objabi::R_POWER_TLS_LE => {
            let v = compute_tlsle_reloc(target, ldr, rs, s)
            let (mutable o1, mutable o2) = unpack_inst_pair(target, val)
            o1 |= compute_ha(v as int32)
            o2 |= compute_lo(v as int32)
            return (pack_inst_pair(target, o1, o2), n_ext_reloc, true)
        }
        objabi::R_POWER_TLS_IE_PCREL34 => {
            if not (target.is_pie() and target.is_elf_inner()) {
                log::fatalf("cannot handle R_POWER_TLS_IE (sym %s) when linking non-PIE, non-ELF binaries internally", ldr.sym_name(s))
            }
            const OP_MASK_PFX = 0xFFFFFFFF
            const OP_MASK = (0x3F << 26) | 0xFFFF
            const OP_PFX = (1 << 26) | (2 << 24)
            const OP_PLA = 14 << 26
            let mask = pack_inst_pair(target, OP_MASK_PFX, OP_MASK)
            let pla_op = pack_inst_pair(target, OP_PFX, OP_PLA)
            val &= ~mask
            val |= pla_op
            {
                let v = compute_tlsle_reloc(target, ldr, rs, s)
                let (mutable o1, mutable o2) = unpack_inst_pair(target, val)
                o1 |= compute_prefix34_hi(v)
                o2 |= compute_lo(v as int32)
                return (pack_inst_pair(target, o1, o2), n_ext_reloc, true)
            }
        }
        objabi::R_POWER_TLS_LE_TPREL34 => {
            let v = compute_tlsle_reloc(target, ldr, rs, s)
            let (mutable o1, mutable o2) = unpack_inst_pair(target, val)
            o1 |= compute_prefix34_hi(v)
            o2 |= compute_lo(v as int32)
            return (pack_inst_pair(target, o1, o2), n_ext_reloc, true)
        }
    }
    return (val, n_ext_reloc, false)
}

function archrelocvariant(mutable target: &ld::Target, mutable ldr: &loader::Loader, mutable r: loader::Reloc, rv: sym::RelocVariant, s: loader::Sym, mutable t: int64, p: [byte]) -> int64 {
    let rs = r.sym()
    when rv & sym::RV_TYPE_MASK is {
        sym::RV_NONE => {
            return t
        }
        sym::RV_POWER_LO => {
            if rv & sym::RV_CHECK_OVERFLOW != 0 {
                let mutable o1: uint32 = 0
                if target.is_big_endian() {
                    o1 = binary::big_endian.uint32(p[r.reloc.off() - 2..])
                } else {
                    o1 = binary::little_endian.uint32(p[r.reloc.off()..])
                }
                when o1 >> 26 is {
                    24 | 26 | 28 => {
                        if t >> 16 != 0 {
                            jump 'overflow
                        }
                    }
                    _ => {
                        if t as int16 as int64 != t {
                            jump 'overflow
                        }
                    }
                }
            }
            return t as int16 as int64
        }
        sym::RV_POWER_HA => {
            t += 0x8000
            {
                t >>= 16
                if rv & sym::RV_CHECK_OVERFLOW != 0 {
                    let mutable o1: uint32 = 0
                    if target.is_big_endian() {
                        o1 = binary::big_endian.uint32(p[r.reloc.off() - 2..])
                    } else {
                        o1 = binary::little_endian.uint32(p[r.reloc.off()..])
                    }
                    when o1 >> 26 is {
                        25 | 27 | 29 => {
                            if t >> 16 != 0 {
                                jump 'overflow
                            }
                        }
                        _ => {
                            if t as int16 as int64 != t {
                                jump 'overflow
                            }
                        }
                    }
                }
                return t as int16 as int64
            }
        }
        sym::RV_POWER_HI => {
            t >>= 16
            if rv & sym::RV_CHECK_OVERFLOW != 0 {
                let mutable o1: uint32 = 0
                if target.is_big_endian() {
                    o1 = binary::big_endian.uint32(p[r.reloc.off() - 2..])
                } else {
                    o1 = binary::little_endian.uint32(p[r.reloc.off()..])
                }
                when o1 >> 26 is {
                    25 | 27 | 29 => {
                        if t >> 16 != 0 {
                            jump 'overflow
                        }
                    }
                    _ => {
                        if t as int16 as int64 != t {
                            jump 'overflow
                        }
                    }
                }
            }
            return t as int16 as int64
        }
        sym::RV_POWER_DS => {
            let mutable o1: uint32 = 0
            if target.is_big_endian() {
                o1 = binary::big_endian.uint16(p[r.reloc.off()..]) as uint32
            } else {
                o1 = binary::little_endian.uint16(p[r.reloc.off()..]) as uint32
            }
            if t & 3 != 0 {
                ldr.errorf(s, "relocation for %s+%d is not aligned: %d", ldr.sym_name(rs), r.reloc.off(), t)
            }
            if rv & sym::RV_CHECK_OVERFLOW != 0 and t as int16 as int64 != t {
                jump 'overflow
            }
            return ((o1 as int64) & 0x3) | (t as int16 as int64)
        }
        _ => {
            ldr.errorf(s, "unexpected relocation variant %d", rv)
            {
                return t
            }
        }
    }
    label 'overflow:
    ldr.errorf(s, "relocation for %s+%d is too big: %d", ldr.sym_name(rs), r.reloc.off(), t)
    return t
}

function extreloc(target: &ld::Target, ldr: &loader::Loader, r: loader::Reloc, s: loader::Sym) -> (loader::ExtReloc, boolean) {
    when r.type() is {
        objabi::R_POWER_TLS | objabi::R_POWER_TLS_LE | objabi::R_POWER_TLS_IE | objabi::R_POWER_TLS_IE_PCREL34 | objabi::R_POWER_TLS_LE_TPREL34 | objabi::R_CALLPOWER => {
            return (ld::extreloc_simple(ldr, r), true)
        }
        objabi::R_ADDRPOWER | objabi::R_ADDRPOWER_DS | objabi::R_ADDRPOWER_TOCREL | objabi::R_ADDRPOWER_TOCREL_DS | objabi::R_ADDRPOWER_GOT | objabi::R_ADDRPOWER_GOT_PCREL34 | objabi::R_ADDRPOWER_PCREL | objabi::R_ADDRPOWER_D34 | objabi::R_ADDRPOWER_PCREL34 => {
            return (ld::extreloc_via_outer_sym(ldr, r, s), true)
        }
    }
    return (loader::ExtReloc {}, false)
}

function addpltsym(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, s: loader::Sym) {
    if ldr.sym_plt(s) >= 0 {
        return
    }
    ld::adddynsym(ldr, &ctxt.target, &ctxt.arch_syms, s)
    if ctxt.target.is_elf {
        let mutable plt = ldr.make_symbol_updater(ctxt.arch_syms.plt)
        let mutable rela = ldr.make_symbol_updater(ctxt.arch_syms.rela_plt)
        if plt.size() == 0 {
            panic("plt is not set up")
        }
        let mutable glink = ensureglinkresolver(ctxt, ldr)
        let (mutable rel, _) = glink.add_rel(objabi::R_CALLPOWER)
        rel.reloc.set_off(glink.size() as int32)
        rel.reloc.set_siz(4)
        rel.set_sym(glink.sym())
        glink.add_uint32(ctxt.target.arch, 0x48000000)
        ldr.set_plt(s, plt.size() as int32)
        plt.grow(plt.size() + 8)
        plt.set_size(plt.size() + 8)
        rela.add_addr_plus(ctxt.target.arch, plt.sym(), ldr.sym_plt(s) as int64)
        rela.add_uint64(ctxt.target.arch, elf::r_info(ldr.sym_dynid(s) as uint32, elf::R_PPC64_JMP_SLOT as uint32))
        rela.add_uint64(ctxt.target.arch, 0)
    } else {
        ctxt.errorf(s, "addpltsym: unsupported binary format")
    }
}

// Generate the glink resolver stub if necessary and return the .glink section.
function ensureglinkresolver(ctxt: &ld::Link, mutable ldr: &loader::Loader) -> &loader::SymbolBuilder {
    let mutable glink = ldr.create_sym_for_update(".glink", 0)
    if glink.size() != 0 {
        return glink
    }
    glink.add_uint32(ctxt.target.arch, OP_MFLR_R0)
    glink.add_uint32(ctxt.target.arch, OP_BCL_NIA)
    glink.add_uint32(ctxt.target.arch, 0x7d6802a6)
    glink.add_uint32(ctxt.target.arch, OP_MTLR_R0)
    glink.add_uint32(ctxt.target.arch, 0x38000000)
    glink.add_uint32(ctxt.target.arch, 0x7c006214)
    glink.add_uint32(ctxt.target.arch, 0x7c0b0050)
    glink.add_uint32(ctxt.target.arch, 0x7800f082)
    glink.add_uint32(ctxt.target.arch, 0xe98b0000)
    glink.add_uint32(ctxt.target.arch, 0x7d6b6214)
    glink.add_uint32(ctxt.target.arch, 0xe98b0000)
    glink.add_uint32(ctxt.target.arch, 0xe96b0008)
    glink.add_uint32(ctxt.target.arch, OP_MTCTR_R12)
    glink.add_uint32(ctxt.target.arch, OP_BCTR)
    let (mutable r, _) = glink.add_rel(objabi::R_PCREL)
    r.set_sym(ctxt.arch_syms.plt)
    r.reloc.set_siz(8)
    r.reloc.set_off(glink.size() as int32)
    r.reloc.set_add(glink.size())
    glink.add_uint64(ctxt.target.arch, 0)
    let res0m1b = glink.size() - 8
    glink.set_uint32(ctxt.target.arch, 16, 0x38000000 | ((-res0m1b) as uint16 as uint32))
    glink.set_uint32(ctxt.target.arch, 32, 0xe98b0000 | ((res0m1b - 8) as uint16 as uint32))
    let du = ldr.make_symbol_updater(ctxt.arch_syms.dynamic)
    ld::elfwritedynentsymplus(ctxt, du, elf::DT_PPC64_GLINK, glink.sym(), glink.size() - 32)
    return glink
}
