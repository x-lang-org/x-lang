// Derived from Inferno utils/6l/obj.c and utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/obj.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/span.c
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

// X 0.0.2 — src/cmd/link/internal/ld/data.x
module ld

import bytes
import cmd.internal.gcprog
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.loadpe
import cmd.link.internal.sym
import compress.zlib
import debug.elf
import encoding.binary
import fmt
import internal.abi
import log
import math.rand
import os
import sort
import strconv
import strings
import sync
import sync.atomic

// is_runtime_dep_pkg reports whether pkg is the runtime package or its dependency.
function is_runtime_dep_pkg(pkg: string) -> boolean {
    return objabi::lookup_pkg_special(pkg).runtime
}

// Estimate the max size needed to hold any new trampolines created for this function. This
// is used to determine when the section can be split if it becomes too large, to ensure that
// the trampolines are in the same section as the function that uses them.
function max_size_trampolines(mutable ctxt: &Link, mutable ldr: &loader::Loader, s: loader::Sym, is_tramp: boolean) -> uint64 {
    if thearch.trampoline == nil or is_tramp {
        return 0
    }
    let mutable n = 0 as uint64
    let mutable relocs = ldr.relocs(s)
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let r = relocs.at(ri)
            if r.type().is_direct_call_or_jump() {
                n += 1
            }
            ri += 1
        }
    }
    when {
        ctxt.target.is_arm() => {
            return n * 20
        }
        ctxt.target.is_arm64() => {
            return n * 12
        }
        ctxt.target.is_loong64() => {
            return n * 12
        }
        ctxt.target.is_ppc64() => {
            return n * 16
        }
        ctxt.target.is_riscv64() => {
            return n * 8
        }
    }
    panic("unreachable")
}

// Detect too-far jumps in function s, and add trampolines if necessary.
// ARM, LOONG64, PPC64, PPC64LE and RISCV64 support trampoline insertion for internal
// and external linking. On PPC64 and PPC64LE the text sections might be split
// but will still insert trampolines where necessary.
function trampoline(mutable ctxt: &Link, s: loader::Sym) {
    if thearch.trampoline == nil {
        return
    }
    let mutable ldr = ctxt.loader
    let mutable relocs = ldr.relocs(s)
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let r = relocs.at(ri)
            let rt = r.type()
            if not rt.is_direct_call_or_jump() and not is_plt_call(ctxt.target.arch, rt) {
                ri += 1
                continue
            }
            let rs = r.sym()
            if not ldr.attr_reachable(rs) or ldr.sym_type(rs) == sym::SXXX {
                ri += 1
                continue
            }
            if ldr.sym_value(rs) == 0 and ldr.sym_type(rs) != sym::SDYNIMPORT and ldr.sym_type(rs) != sym::SUNDEFEXT {
                if ldr.sym_pkg(s) != "" and ldr.sym_pkg(rs) == ldr.sym_pkg(s) and ldr.sym_type(rs) == ldr.sym_type(s) and *flag_rand_layout == 0 {
                    if not ctxt.target.is_riscv64() {
                        ri += 1
                        continue
                    }
                }
                if is_runtime_dep_pkg(ldr.sym_pkg(s)) and is_runtime_dep_pkg(ldr.sym_pkg(rs)) and *flag_rand_layout == 0 {
                    ri += 1
                    continue
                }
            }
            thearch.trampoline(ctxt, ldr, ri, rs, s)
            ri += 1
        }
    }
}

// whether rt is a (host object) relocation that will be turned into
// a call to PLT.
function is_plt_call(arch: &sys::Arch, rt: objabi::RelocType) -> boolean {
    const PCREL = 1
    when (arch.family as uint32) | ((rt as uint32) << 8) is {
        ((sys::ARM64 as uint32) | (((objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_CALL26 as objabi::RelocType)) as uint32) << 8)) | ((sys::ARM64 as uint32) | (((objabi::ELF_RELOC_OFFSET + (elf::R_AARCH64_JUMP26 as objabi::RelocType)) as uint32) << 8)) | ((sys::ARM64 as uint32) | (((objabi::MACHO_RELOC_OFFSET + MACHO_ARM64_RELOC_BRANCH26 * 2 + PCREL) as uint32) << 8)) => {
            return true
        }
        ((sys::ARM as uint32) | (((objabi::ELF_RELOC_OFFSET + (elf::R_ARM_CALL as objabi::RelocType)) as uint32) << 8)) | ((sys::ARM as uint32) | (((objabi::ELF_RELOC_OFFSET + (elf::R_ARM_PC24 as objabi::RelocType)) as uint32) << 8)) | ((sys::ARM as uint32) | (((objabi::ELF_RELOC_OFFSET + (elf::R_ARM_JUMP24 as objabi::RelocType)) as uint32) << 8)) => {
            return true
        }
        ((sys::LOONG64 as uint32) | (((objabi::ELF_RELOC_OFFSET + (elf::R_LARCH_B26 as objabi::RelocType)) as uint32) << 8)) => {
            return true
        }
    }
    return false
}

// fold_sub_symbol_offset computes the offset of symbol s to its top-level outer
// symbol. Returns the top-level symbol and the offset.
// This is used in generating external relocations.
export function fold_sub_symbol_offset(mutable ldr: &loader::Loader, mutable s: loader::Sym) -> (loader::Sym, int64) {
    let outer = ldr.outer_sym(s)
    let mutable off = 0 as int64
    if outer != 0 {
        off += ldr.sym_value(s) - ldr.sym_value(outer)
        s = outer
    }
    return (s, off)
}

// RelocSymState.relocsym resolve relocations in "s", updating the symbol's content
// in "P".
// The main loop walks through the list of relocations attached to "s"
// and resolves them where applicable. Relocations are often
// architecture-specific, requiring calls into the 'archreloc' and/or
// 'archrelocvariant' functions for the architecture. When external
// linking is in effect, it may not be  possible to completely resolve
// the address/offset for a symbol, in which case the goal is to lay
// the groundwork for turning a given relocation into an external reloc
// (to be applied by the external linker). For more on how relocations
// work in general, see
// "Linkers and Loaders", by John R. Levine (Morgan Kaufmann, 1999), ch. 7
// This is a performance-critical function for the linker; be careful
// to avoid introducing unnecessary allocations in the main loop.
function (mutable st: &RelocSymState).relocsym(s: loader::Sym, mutable p: [byte]) {
    let mutable ldr = st.ldr
    let mutable relocs = ldr.relocs(s)
    if relocs.count() == 0 {
        return
    }
    let mutable target = st.target
    let syms = st.syms
    let mutable n_ext_reloc = 0
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let mutable r = relocs.at(ri)
            let off = r.reloc.off()
            let siz = r.reloc.siz() as int32
            let mutable rs = r.sym()
            let mutable rt = r.type()
            let weak = r.weak()
            if off < 0 or off + siz > p.length() as int32 {
                let mutable rname = ""
                if rs != 0 {
                    rname = ldr.sym_name(rs)
                }
                st.err.error_reporter.errorf(s, "invalid relocation %s: %d+%d not in [%d,%d)", rname, off, siz, 0, p.length())
                ri += 1
                continue
            }
            if siz == 0 {
                ri += 1
                continue
            }
            let mutable rst: sym::SymKind = 0
            if rs != 0 {
                rst = ldr.sym_type(rs)
            }
            if rs != 0 and (rst == sym::SXXX or rst == sym::SXREF) {
                if target.is_shared() or target.is_plugin() {
                    if ldr.sym_name(rs) == "main.main" or (not target.is_plugin() and ldr.sym_name(rs) == "main..inittask") {
                        let mutable sb = ldr.make_symbol_updater(rs)
                        sb.set_type(sym::SDYNIMPORT)
                    } else if strings::has_prefix(ldr.sym_name(rs), "go:info.") {
                        ri += 1
                        continue
                    }
                } else if target.is_ppc64() and ldr.sym_name(rs) == ".TOC." {
                } else {
                    st.err.error_unresolved(ldr, s, rs)
                    ri += 1
                    continue
                }
            }
            if rt >= objabi::ELF_RELOC_OFFSET {
                ri += 1
                continue
            }
            if not target.is_aix() and not target.is_darwin() and not target.is_solaris() and not target.is_openbsd() and rs != 0 and rst == sym::SDYNIMPORT and not target.is_dynlinking_go() and not ldr.attr_sub_symbol(rs) {
                if not (target.is_ppc64() and target.is_external() and ldr.sym_name(rs) == ".TOC.") {
                    st.err.error_reporter.errorf(s, "unhandled relocation for %s (type %d (%s) rtype %d (%s))", ldr.sym_name(rs), rst, rst, rt, sym::reloc_name(target.arch, rt))
                }
            }
            if rs != 0 and rst != sym::STLSBSS and not weak and rt != objabi::R_METHODOFF and not ldr.attr_reachable(rs) {
                st.err.error_reporter.errorf(s, "unreachable sym in relocation: %s", ldr.sym_name(rs))
            }
            let mutable rv: sym::RelocVariant = 0
            if target.is_ppc64() or target.is_s390_x() {
                rv = ldr.reloc_variant(s, ri)
            }
            if target.is_s390_x() {
                when rt is {
                    objabi::R_PCRELDBL => {
                        rt = objabi::R_PCREL
                        rv = sym::RV_390_DBL
                    }
                    objabi::R_CALL => {
                        rv = sym::RV_390_DBL
                    }
                }
            }
            let mutable o: int64 = 0
            when rt is {
                objabi::R_TLS_LE => {
                    if target.is_external() and target.is_elf_inner() {
                        n_ext_reloc += 1
                        o = 0
                        if not target.is_amd64() {
                            o = r.reloc.add()
                        }
                        break
                    }
                    if target.is_elf_inner() and target.is_arm() {
                        o = 8 + ldr.sym_value(rs)
                    } else if target.is_elf_inner() or target.is_plan9() or target.is_darwin() {
                        o = (syms.tlsoffset as int64) + r.reloc.add()
                    } else if target.is_windows() {
                        o = r.reloc.add()
                    } else {
                        log::fatalf("unexpected R_TLS_LE relocation for %v", target.head_type)
                    }
                }
                objabi::R_TLS_IE => {
                    if target.is_external() and target.is_elf_inner() {
                        n_ext_reloc += 1
                        o = 0
                        if not target.is_amd64() {
                            o = r.reloc.add()
                        }
                        if target.is386() {
                            n_ext_reloc += 1
                        }
                        break
                    }
                    if target.is_pie() and target.is_elf_inner() {
                        if thearch.tlsi_eto_le == nil {
                            log::fatalf("internal linking of TLS IE not supported on %v", target.arch.family)
                        }
                        thearch.tlsi_eto_le(p, off as integer, siz as integer)
                        o = syms.tlsoffset as int64
                    } else {
                        log::fatalf("cannot handle R_TLS_IE (sym %s) when linking internally", ldr.sym_name(s))
                    }
                }
                objabi::R_ADDR | objabi::R_PEIMAGEOFF => {
                    if weak and not ldr.attr_reachable(rs) {
                        rs = syms.unreachable_method
                    }
                    if target.is_external() {
                        n_ext_reloc += 1
                        let mutable rs = rs
                        let (_re_0_0, off) = fold_sub_symbol_offset(ldr, rs)
                        rs = _re_0_0
                        let xadd = r.reloc.add() + off
                        let rst = ldr.sym_type(rs)
                        if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and rst != sym::SUNDEFEXT and ldr.sym_sect(rs) == nil {
                            st.err.error_reporter.errorf(s, "missing section for relocation target %s", ldr.sym_name(rs))
                        }
                        o = xadd
                        if target.is_elf_inner() {
                            if target.is_amd64() {
                                o = 0
                            }
                        } else if target.is_darwin() {
                            if ldr.sym_type(s).is_dwarf() {
                                o += ldr.sym_value(rs)
                            }
                        } else if target.is_windows() {
                        } else if target.is_aix() {
                            o = ldr.sym_value(rs) + xadd
                        } else {
                            st.err.error_reporter.errorf(s, "unhandled pcrel relocation to %s on %v", ldr.sym_name(rs), target.head_type)
                        }
                        break
                    }
                    if target.is_aix() and rst != sym::SDYNIMPORT {
                        if ldr.sym_sect(s).seg == &segdata {
                            xcoffadddynrel(target, ldr, syms, s, r, ri)
                        }
                    }
                    o = ldr.sym_value(rs) + r.reloc.add()
                    if rt == objabi::R_PEIMAGEOFF {
                        o -= pebase
                    }
                    if o as int32 < 0 and target.arch.ptr_size > 4 and siz == 4 {
                        st.err.error_reporter.errorf(s, "non-pc-relative relocation address for %s is too big: %#x (%#x + %#x)", ldr.sym_name(rs), o as uint64, ldr.sym_value(rs), r.reloc.add())
                        errorexit()
                    }
                }
                objabi::R_DWTXTADDR_U1 | objabi::R_DWTXTADDR_U2 | objabi::R_DWTXTADDR_U3 | objabi::R_DWTXTADDR_U4 => {
                    let unit_val = ldr.sym_unit(rs)
                    {
                        let (idx, ok) = unit_val.addrs[rs]
                        if ok {
                            o = idx as int64
                        } else {
                            st.err.error_reporter.errorf(s, "missing .debug_addr index relocation target %s", ldr.sym_name(rs))
                        }
                    }
                    let (_, leb128len) = rt.dw_txt_addr_reloc_params()
                    {
                        let err = write_uleb128_fixed_length(p[off..], o as uint64, leb128len)
                        if err != nil {
                            st.err.error_reporter.errorf(s, "internal error: %v applying %s to DWARF sym with reloc target %s", err, rt.string(), ldr.sym_name(rs))
                        }
                    }
                    ri += 1
                    continue
                }
                objabi::R_DWARFSECREF => {
                    if ldr.sym_sect(rs) == nil {
                        st.err.error_reporter.errorf(s, "missing DWARF section for relocation target %s", ldr.sym_name(rs))
                    }
                    if target.is_external() {
                        if not target.is_darwin() {
                            n_ext_reloc += 1
                        }
                        let xadd = r.reloc.add() + ldr.sym_value(rs) - (ldr.sym_sect(rs).vaddr as int64)
                        o = xadd
                        if target.is_elf_inner() and target.is_amd64() {
                            o = 0
                        }
                        break
                    }
                    o = ldr.sym_value(rs) + r.reloc.add() - (ldr.sym_sect(rs).vaddr as int64)
                }
                objabi::R_METHODOFF => {
                    if not ldr.attr_reachable(rs) {
                        o = -1
                        break
                    }
                    {
                        if weak and not ldr.attr_reachable(rs) {
                            ri += 1
                            continue
                        }
                        let sect = ldr.sym_sect(rs)
                        if sect == nil {
                            if rst == sym::SDYNIMPORT {
                                st.err.error_reporter.errorf(s, "cannot target DYNIMPORT sym in section-relative reloc: %s", ldr.sym_name(rs))
                            } else if rst == sym::SUNDEFEXT {
                                st.err.error_reporter.errorf(s, "undefined symbol in relocation: %s", ldr.sym_name(rs))
                            } else {
                                st.err.error_reporter.errorf(s, "missing section for relocation target %s", ldr.sym_name(rs))
                            }
                            ri += 1
                            continue
                        }
                        if sect.name == ".text" {
                            o = ldr.sym_value(rs) - (segtext.sections[0].vaddr as int64) + r.reloc.add()
                            if target.is_wasm() {
                                if o & ((1 << 16) - 1) != 0 {
                                    st.err.error_reporter.errorf(s, "textoff relocation %s does not target function entry: %s %#x", rt, ldr.sym_name(rs), o)
                                }
                                o >>= 16
                            }
                        } else {
                            o = ldr.sym_value(rs) - (ldr.sym_sect(rs).vaddr as int64) + r.reloc.add()
                        }
                    }
                }
                objabi::R_ADDROFF => {
                    if weak and not ldr.attr_reachable(rs) {
                        ri += 1
                        continue
                    }
                    let sect = ldr.sym_sect(rs)
                    if sect == nil {
                        if rst == sym::SDYNIMPORT {
                            st.err.error_reporter.errorf(s, "cannot target DYNIMPORT sym in section-relative reloc: %s", ldr.sym_name(rs))
                        } else if rst == sym::SUNDEFEXT {
                            st.err.error_reporter.errorf(s, "undefined symbol in relocation: %s", ldr.sym_name(rs))
                        } else {
                            st.err.error_reporter.errorf(s, "missing section for relocation target %s", ldr.sym_name(rs))
                        }
                        ri += 1
                        continue
                    }
                    if sect.name == ".text" {
                        o = ldr.sym_value(rs) - (segtext.sections[0].vaddr as int64) + r.reloc.add()
                        if target.is_wasm() {
                            if o & ((1 << 16) - 1) != 0 {
                                st.err.error_reporter.errorf(s, "textoff relocation %s does not target function entry: %s %#x", rt, ldr.sym_name(rs), o)
                            }
                            o >>= 16
                        }
                    } else {
                        o = ldr.sym_value(rs) - (ldr.sym_sect(rs).vaddr as int64) + r.reloc.add()
                    }
                }
                objabi::R_ADDRCUOFF => {
                    o = ldr.sym_value(rs) + r.reloc.add() - ldr.sym_value(ldr.sym_unit(rs).textp[0])
                }
                objabi::R_GOTPCREL => {
                    if target.is_dynlinking_go() and target.is_darwin() and rs != 0 {
                        n_ext_reloc += 1
                        o = r.reloc.add()
                        break
                    }
                    if target.is386() and target.is_external() and target.is_elf {
                        n_ext_reloc += 1
                    }
                    {
                        if target.is_external() and rs != 0 and rst == sym::SUNDEFEXT {
                            n_ext_reloc += 1
                            o = 0
                            break
                        }
                        if target.is_external() and rs != 0 and (ldr.sym_sect(rs) != ldr.sym_sect(s) or rt == objabi::R_GOTPCREL) {
                            n_ext_reloc += 1
                            let mutable rs = rs
                            let (_re_1_0, off) = fold_sub_symbol_offset(ldr, rs)
                            rs = _re_1_0
                            let xadd = r.reloc.add() + off - (siz as int64)
                            let rst = ldr.sym_type(rs)
                            if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and ldr.sym_sect(rs) == nil {
                                st.err.error_reporter.errorf(s, "missing section for relocation target %s", ldr.sym_name(rs))
                            }
                            o = xadd
                            if target.is_elf_inner() {
                                if target.is_amd64() {
                                    o = 0
                                }
                            } else if target.is_darwin() {
                                if rt == objabi::R_CALL {
                                    if target.is_external() and rst == sym::SDYNIMPORT {
                                        if target.is_amd64() {
                                            o += siz as int64
                                        }
                                    } else {
                                        if rst != sym::SHOSTOBJ {
                                            o += ((ldr.sym_value(rs) as uint64) - ldr.sym_sect(rs).vaddr) as int64
                                        }
                                        o -= off
                                    }
                                } else {
                                    o += siz as int64
                                }
                            } else if target.is_windows() and target.is_amd64() {
                                o += siz as int64
                            } else {
                                st.err.error_reporter.errorf(s, "unhandled pcrel relocation to %s on %v", ldr.sym_name(rs), target.head_type)
                            }
                            break
                        }
                        o = 0
                        if rs != 0 {
                            o = ldr.sym_value(rs)
                        }
                        o += r.reloc.add() - (ldr.sym_value(s) + (off as int64) + (siz as int64))
                    }
                }
                objabi::R_CALL | objabi::R_PCREL => {
                    if target.is_external() and rs != 0 and rst == sym::SUNDEFEXT {
                        n_ext_reloc += 1
                        o = 0
                        break
                    }
                    if target.is_external() and rs != 0 and (ldr.sym_sect(rs) != ldr.sym_sect(s) or rt == objabi::R_GOTPCREL) {
                        n_ext_reloc += 1
                        let mutable rs = rs
                        let (_re_2_0, off) = fold_sub_symbol_offset(ldr, rs)
                        rs = _re_2_0
                        let xadd = r.reloc.add() + off - (siz as int64)
                        let rst = ldr.sym_type(rs)
                        if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and ldr.sym_sect(rs) == nil {
                            st.err.error_reporter.errorf(s, "missing section for relocation target %s", ldr.sym_name(rs))
                        }
                        o = xadd
                        if target.is_elf_inner() {
                            if target.is_amd64() {
                                o = 0
                            }
                        } else if target.is_darwin() {
                            if rt == objabi::R_CALL {
                                if target.is_external() and rst == sym::SDYNIMPORT {
                                    if target.is_amd64() {
                                        o += siz as int64
                                    }
                                } else {
                                    if rst != sym::SHOSTOBJ {
                                        o += ((ldr.sym_value(rs) as uint64) - ldr.sym_sect(rs).vaddr) as int64
                                    }
                                    o -= off
                                }
                            } else {
                                o += siz as int64
                            }
                        } else if target.is_windows() and target.is_amd64() {
                            o += siz as int64
                        } else {
                            st.err.error_reporter.errorf(s, "unhandled pcrel relocation to %s on %v", ldr.sym_name(rs), target.head_type)
                        }
                        break
                    }
                    o = 0
                    if rs != 0 {
                        o = ldr.sym_value(rs)
                    }
                    o += r.reloc.add() - (ldr.sym_value(s) + (off as int64) + (siz as int64))
                }
                objabi::R_SIZE => {
                    o = ldr.sym_size(rs) + r.reloc.add()
                }
                objabi::R_XCOFFREF => {
                    if not target.is_aix() {
                        st.err.error_reporter.errorf(s, "find XCOFF R_REF on non-XCOFF files")
                    }
                    if not target.is_external() {
                        st.err.error_reporter.errorf(s, "find XCOFF R_REF with internal linking")
                    }
                    n_ext_reloc += 1
                    ri += 1
                    continue
                }
                objabi::R_CONST => {
                    o = r.reloc.add()
                }
                objabi::R_GOTOFF => {
                    o = ldr.sym_value(rs) + r.reloc.add() - ldr.sym_value(syms.got)
                }
                _ => {
                    when siz is {
                        1 => {
                            o = p[off] as int64
                        }
                        2 => {
                            o = target.arch.byte_order.uint16(p[off..]) as int64
                        }
                        4 => {
                            o = target.arch.byte_order.uint32(p[off..]) as int64
                        }
                        8 => {
                            o = target.arch.byte_order.uint64(p[off..]) as int64
                        }
                        _ => {
                            st.err.error_reporter.errorf(s, "bad reloc size %#x for %s", siz as uint32, ldr.sym_name(rs))
                        }
                    }
                    let (out, n, ok) = thearch.archreloc(target, ldr, syms, r, s, o)
                    if target.is_external() {
                        n_ext_reloc += n
                    }
                    if ok {
                        o = out
                    } else {
                        st.err.error_reporter.errorf(s, "unknown reloc to %v: %d (%s)", ldr.sym_name(rs), rt, sym::reloc_name(target.arch, rt))
                    }
                }
            }
            if target.is_ppc64() or target.is_s390_x() {
                if rv != sym::RV_NONE {
                    o = thearch.archrelocvariant(target, ldr, r, rv, s, o, p)
                }
            }
            when siz is {
                1 => {
                    p[off] = o as int8 as byte
                }
                2 => {
                    if (rt == objabi::R_PCREL or rt == objabi::R_CALL) and o != o as int16 as int64 {
                        st.err.error_reporter.errorf(s, "pc-relative relocation %s address for %s is too big: %#x", rt, ldr.sym_name(rs), o)
                    } else if o != o as int16 as int64 and o != o as uint16 as int64 {
                        st.err.error_reporter.errorf(s, "non-pc-relative relocation %s address for %s is too big: %#x", rt, ldr.sym_name(rs), o as uint64)
                    }
                    target.arch.byte_order.put_uint16(p[off..], o as uint16)
                }
                4 => {
                    if (rt == objabi::R_PCREL or rt == objabi::R_CALL) and o != o as int32 as int64 {
                        st.err.error_reporter.errorf(s, "pc-relative relocation %s address for %s is too big: %#x", rt, ldr.sym_name(rs), o)
                    } else if o != o as int32 as int64 and o != o as uint32 as int64 {
                        st.err.error_reporter.errorf(s, "non-pc-relative relocation %s address for %s is too big: %#x", rt, ldr.sym_name(rs), o as uint64)
                    }
                    target.arch.byte_order.put_uint32(p[off..], o as uint32)
                }
                8 => {
                    target.arch.byte_order.put_uint64(p[off..], o as uint64)
                }
                _ => {
                    st.err.error_reporter.errorf(s, "bad reloc size %#x for %s", siz as uint32, ldr.sym_name(rs))
                }
            }
            ri += 1
        }
    }
    if target.is_external() {
        atomic::add_uint32(&ldr.sym_sect(s).relcount, n_ext_reloc as uint32)
    }
}

// Convert a Go relocation to an external relocation.
function extreloc(mutable ctxt: &Link, mutable ldr: &loader::Loader, s: loader::Sym, mutable r: loader::Reloc) -> (loader::ExtReloc, boolean) {
    let mutable rr = loader::ExtReloc {}
    let mutable target = &ctxt.target
    let siz = r.reloc.siz() as int32
    if siz == 0 {
        return (rr, false)
    }
    let mutable rt = r.type()
    if rt >= objabi::ELF_RELOC_OFFSET {
        return (rr, false)
    }
    rr.type = rt
    rr.size = siz as uint8
    if target.is_s390_x() {
        when rt is {
            objabi::R_PCRELDBL => {
                rt = objabi::R_PCREL
            }
        }
    }
    when rt is {
        objabi::R_TLS_LE | objabi::R_TLS_IE => {
            if target.is_elf_inner() {
                let rs = r.sym()
                rr.xsym = rs
                if rr.xsym == 0 {
                    rr.xsym = ctxt.arch_syms.tlsg
                }
                rr.xadd = r.reloc.add()
                break
            }
            return (rr, false)
        }
        objabi::R_ADDR | objabi::R_PEIMAGEOFF => {
            let mutable rs = r.sym()
            if r.weak() and not ldr.attr_reachable(rs) {
                rs = ctxt.arch_syms.unreachable_method
            }
            let (_re_3_0, off) = fold_sub_symbol_offset(ldr, rs)
            rs = _re_3_0
            rr.xadd = r.reloc.add() + off
            rr.xsym = rs
        }
        objabi::R_DWARFSECREF => {
            if target.is_darwin() {
                return (rr, false)
            }
            let rs = r.sym()
            rr.xsym = ldr.sym_sect(rs).sym
            rr.xadd = r.reloc.add() + ldr.sym_value(rs) - (ldr.sym_sect(rs).vaddr as int64)
        }
        objabi::R_GOTPCREL | objabi::R_CALL | objabi::R_PCREL => {
            let rs = r.sym()
            if rt == objabi::R_GOTPCREL and target.is_dynlinking_go() and target.is_darwin() and rs != 0 {
                rr.xadd = r.reloc.add()
                rr.xadd -= siz as int64
                rr.xsym = rs
                break
            }
            if rs != 0 and ldr.sym_type(rs) == sym::SUNDEFEXT {
                rr.xadd = 0
                if target.is_elf_inner() {
                    rr.xadd -= siz as int64
                }
                rr.xsym = rs
                break
            }
            if rs != 0 and (ldr.sym_sect(rs) != ldr.sym_sect(s) or rt == objabi::R_GOTPCREL) {
                let mutable rs = rs
                let (_re_4_0, off) = fold_sub_symbol_offset(ldr, rs)
                rs = _re_4_0
                rr.xadd = r.reloc.add() + off
                rr.xadd -= siz as int64
                rr.xsym = rs
                break
            }
            return (rr, false)
        }
        objabi::R_XCOFFREF => {
            return (extreloc_simple(ldr, r), true)
        }
        objabi::R_ADDROFF | objabi::R_METHODOFF | objabi::R_ADDRCUOFF | objabi::R_SIZE | objabi::R_CONST | objabi::R_GOTOFF | objabi::R_DWTXTADDR_U1 | objabi::R_DWTXTADDR_U2 | objabi::R_DWTXTADDR_U3 | objabi::R_DWTXTADDR_U4 => {
            return (rr, false)
        }
        _ => {
            return thearch.extreloc(target, ldr, r, s)
        }
    }
    return (rr, true)
}

// extreloc_simple creates a simple external relocation from r, with the same
// symbol and addend.
export function extreloc_simple(ldr: &loader::Loader, mutable r: loader::Reloc) -> loader::ExtReloc {
    let mutable rr = loader::ExtReloc {}
    let rs = r.sym()
    rr.xsym = rs
    rr.xadd = r.reloc.add()
    rr.type = r.type()
    rr.size = r.reloc.siz()
    return rr
}

// extreloc_via_outer_sym creates an external relocation from r targeting the
// outer symbol and folding the subsymbol's offset into the addend.
export function extreloc_via_outer_sym(mutable ldr: &loader::Loader, mutable r: loader::Reloc, s: loader::Sym) -> loader::ExtReloc {
    let mutable rr = loader::ExtReloc {}
    let mutable rs = r.sym()
    let (_re_5_0, off) = fold_sub_symbol_offset(ldr, rs)
    rs = _re_5_0
    rr.xadd = r.reloc.add() + off
    let rst = ldr.sym_type(rs)
    if rst != sym::SHOSTOBJ and rst != sym::SDYNIMPORT and rst != sym::SUNDEFEXT and ldr.sym_sect(rs) == nil {
        ldr.errorf(s, "missing section for %s", ldr.sym_name(rs))
    }
    rr.xsym = rs
    rr.type = r.type()
    rr.size = r.reloc.siz()
    return rr
}

// RelocSymState hold state information needed when making a series of
// successive calls to relocsym(). The items here are invariant
// (meaning that they are set up once initially and then don't change
// during the execution of relocsym), with the exception of a slice
// used to facilitate batch allocation of external relocations. Calls
// to relocsym happen in parallel; the assumption is that each
// parallel thread will have its own state object.
struct RelocSymState {
    target: &Target,
    ldr: &loader::Loader,
    err: &ErrorReporter,
    syms: &ArchSyms,
}

// Link.make_reloc_sym_state creates a relocSymState container object to
// pass to relocsym(). If relocsym() calls happen in parallel,
// each parallel thread should have its own state object.
function (mutable ctxt: &Link).make_reloc_sym_state() -> &RelocSymState {
    return &RelocSymState { target: &ctxt.target, ldr: ctxt.loader, err: &ctxt.error_reporter, syms: &ctxt.arch_syms }
}

// windynrelocsym examines a text symbol 's' and looks for relocations
// from it that correspond to references to symbols defined in DLLs,
// then fixes up those relocations as needed. A reference to a symbol
// XYZ from some DLL will fall into one of two categories: an indirect
// ref via "__imp_XYZ", or a direct ref to "XYZ". Here's an example of
// an indirect ref (this is an excerpt from objdump -ldr):
// 1c1: 48 89 c6                     	movq	%rax, %rsi
// 1c4: ff 15 00 00 00 00            	callq	*(%rip)
// 00000000000001c6:  IMAGE_REL_AMD64_REL32	__imp__errno
// In the assembly above, the code loads up the value of __imp_errno
// and then does an indirect call to that value.
// Here is what a direct reference might look like:
// 137: e9 20 06 00 00               	jmp	0x75c <pow+0x75c>
// 13c: e8 00 00 00 00               	callq	0x141 <pow+0x141>
// 000000000000013d:  IMAGE_REL_AMD64_REL32	_errno
// The assembly below dispenses with the import symbol and just makes
// a direct call to _errno.
// The code below handles indirect refs by redirecting the target of
// the relocation from "__imp_XYZ" to "XYZ" (since the latter symbol
// is what the Windows loader is expected to resolve). For direct refs
// the call is redirected to a stub, where the stub first loads the
// symbol and then direct an indirect call to that value.
// Note that for a given symbol (as above) it is perfectly legal to
// have both direct and indirect references.
function windynrelocsym(mutable ctxt: &Link, mutable rel: &loader::SymbolBuilder, s: loader::Sym) -> Error {
    let mutable su: &loader::SymbolBuilder = nil
    let mutable relocs = ctxt.loader.relocs(s)
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let mutable r = relocs.at(ri)
            if r.is_marker() {
                ri += 1
                continue
            }
            let targ = r.sym()
            if targ == 0 {
                ri += 1
                continue
            }
            if not ctxt.loader.attr_reachable(targ) {
                if r.weak() {
                    ri += 1
                    continue
                }
                return fmt::errorf("dynamic relocation to unreachable symbol %s", ctxt.loader.sym_name(targ))
            }
            let tgot = ctxt.loader.sym_got(targ)
            if tgot == loadpe::REDIRECT_TO_DYN_IMPORT_GOT_TOKEN {
                let sname = ctxt.loader.sym_name(targ)
                if not strings::has_prefix(sname, "__imp_") {
                    return fmt::errorf("internal error in windynrelocsym: redirect GOT token applied to non-import symbol %s", sname)
                }
                let (ds, err) = loadpe::lookup_base_from_import(targ, ctxt.loader, ctxt.target.arch)
                if err != nil {
                    return err
                }
                let dstyp = ctxt.loader.sym_type(ds)
                if dstyp != sym::SWINDOWS {
                    return fmt::errorf("internal error in windynrelocsym: underlying sym for %q has wrong type %s", sname, dstyp.string())
                }
                r.set_sym(ds)
                ri += 1
                continue
            }
            let tplt = ctxt.loader.sym_plt(targ)
            if tplt == loadpe::CREATE_IMPORT_STUB_PLT_TOKEN {
                if tgot != -1 {
                    return fmt::errorf("internal error in windynrelocsym: invalid GOT setting %d for reloc to %s", tgot, ctxt.loader.sym_name(targ))
                }
                let tplt = rel.size() as int32
                ctxt.loader.set_plt(targ, tplt)
                if su == nil {
                    su = ctxt.loader.make_symbol_updater(s)
                }
                r.set_sym(rel.sym())
                r.reloc.set_add(tplt as int64)
                when ctxt.target.arch.family is {
                    sys::I386 => {
                        rel.add_uint8(0xff)
                        rel.add_uint8(0x25)
                        rel.add_addr_plus(ctxt.target.arch, targ, 0)
                        rel.add_uint8(0x90)
                        rel.add_uint8(0x90)
                    }
                    sys::AMD64 => {
                        rel.add_uint8(0xff)
                        rel.add_uint8(0x25)
                        rel.add_pc_rel_plus(ctxt.target.arch, targ, 0)
                        rel.add_uint8(0x90)
                        rel.add_uint8(0x90)
                    }
                    sys::ARM64 => {
                        rel.add_uint32(ctxt.target.arch, 0x90000010)
                        let (mutable r, _) = rel.add_rel(objabi::R_ARM64_PCREL)
                        r.reloc.set_off((rel.size() - 4) as int32)
                        r.reloc.set_siz(4)
                        r.set_sym(targ)
                        rel.add_uint32(ctxt.target.arch, 0xf9400211)
                        (r, _) = rel.add_rel(objabi::R_ARM64_PCREL)
                        r.reloc.set_off((rel.size() - 4) as int32)
                        r.reloc.set_siz(4)
                        r.set_sym(targ)
                        rel.add_uint32(ctxt.target.arch, 0xd61f0220)
                    }
                    _ => {
                        return fmt::errorf("internal error in windynrelocsym: unsupported arch %v", ctxt.target.arch.family)
                    }
                }
            } else if tplt >= 0 {
                if su == nil {
                    su = ctxt.loader.make_symbol_updater(s)
                }
                r.set_sym(rel.sym())
                r.reloc.set_add(tplt as int64)
            }
            ri += 1
        }
    }
    return nil
}

// Link.windynrelocsyms generates jump table to C library functions that will be
// added later. windynrelocsyms writes the table into .rel symbol.
function (mutable ctxt: &Link).windynrelocsyms() {
    if not (ctxt.target.is_windows() and iscgo and ctxt.target.is_internal()) {
        return
    }
    let mutable rel = ctxt.loader.create_sym_for_update(".rel", 0)
    rel.set_type(sym::STEXT)
    for s in ctxt.textp {
        {
            let err = windynrelocsym(ctxt, rel, s)
            if err != nil {
                ctxt.errorf(s, "%v", err)
            }
        }
    }
    ctxt.textp = ctxt.textp.appending(rel.sym())
}

function dynrelocsym(mutable ctxt: &Link, s: loader::Sym) {
    let target = &ctxt.target
    let mutable ldr = ctxt.loader
    let syms = &ctxt.arch_syms
    let mutable relocs = ldr.relocs(s)
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let r = relocs.at(ri)
            if r.is_marker() {
                ri += 1
                continue
            }
            let r_sym = r.sym()
            if r.weak() and not ldr.attr_reachable(r_sym) {
                ri += 1
                continue
            }
            if ctxt.target.build_mode == BUILD_MODE_PIE and ctxt.target.link_mode == LINK_INTERNAL {
                thearch.adddynrel(target, ldr, syms, s, r, ri)
                ri += 1
                continue
            }
            if (r_sym != 0 and ldr.sym_type(r_sym) == sym::SDYNIMPORT) or r.type() >= objabi::ELF_RELOC_OFFSET {
                if r_sym != 0 and not ldr.attr_reachable(r_sym) {
                    ctxt.errorf(s, "dynamic relocation to unreachable symbol %s", ldr.sym_name(r_sym))
                }
                if not thearch.adddynrel(target, ldr, syms, s, r, ri) {
                    ctxt.errorf(s, "unsupported dynamic relocation for symbol %s (type=%d (%s) stype=%d (%s))", ldr.sym_name(r_sym), r.type(), sym::reloc_name(ctxt.target.arch, r.type()), ldr.sym_type(r_sym), ldr.sym_type(r_sym))
                }
            }
            ri += 1
        }
    }
}

function (state: &DodataState).dynreloc(ctxt: &Link) {
    if ctxt.target.head_type == objabi::HWINDOWS {
        return
    }
    if *flag_d {
        return
    }
    for s in ctxt.textp {
        dynrelocsym(ctxt, s)
    }
    for syms in state.data {
        for s in syms {
            dynrelocsym(ctxt, s)
        }
    }
    if ctxt.target.is_elf {
        elfdynhash(ctxt)
    }
}

export function codeblk_pad(ctxt: &Link, out: &OutBuf, addr: int64, size: int64, pad: [byte]) {
    write_blocks(ctxt, out, ctxt.out_sem, ctxt.loader, ctxt.textp, addr, size, pad)
}

const BLOCK_SIZE = 1 << 20

// write_blocks writes a specified chunk of symbols to the output buffer. It
// breaks the write up into ≥blockSize chunks to write them out, and schedules
// as many tasks as necessary to accomplish this task. This call then
// blocks, waiting on the writes to complete. Note that we use the sem parameter
// to limit the number of concurrent writes taking place.
function write_blocks(mutable ctxt: &Link, mutable out: &OutBuf, sem: Channel<integer>, mutable ldr: &loader::Loader, mutable syms: [loader::Sym], mutable addr: int64, size: int64, pad: [byte]) {
    for (i, s) in syms {
        if ldr.sym_value(s) >= addr and not ldr.attr_sub_symbol(s) {
            syms = syms[i..]
            break
        }
    }
    let mutable wg = sync::WaitGroup {}
    let max = BLOCK_SIZE as int64
    let last_addr = addr + size
    let mutable written = 0 as int64
    while addr < last_addr {
        let mutable idx = -1
        for (i, s) in syms {
            if ldr.attr_sub_symbol(s) {
                continue
            }
            let end = ldr.sym_value(s) + ldr.sym_size(s)
            if end > last_addr {
                break
            }
            idx = i
            if end > addr + max {
                break
            }
        }
        if idx < 0 {
            break
        }
        let mutable length = 0 as int64
        if idx + 1 < syms.length() {
            let mutable next = syms[idx + 1]
            while ldr.attr_sub_symbol(next) {
                idx += 1
                next = syms[idx + 1]
            }
            length = ldr.sym_value(next) - addr
        }
        if length == 0 or length > last_addr - addr {
            length = last_addr - addr
        }
        if ctxt.out.is_mmapped() {
            let o = out.view((out.offset() + written) as uint64)
            sem.send(1)
            wg.add(1)
            concurrently { function(o: &OutBuf, ldr: &loader::Loader, syms: [loader::Sym], addr: int64, size: int64, pad: [byte]) {
                write_block(ctxt, o, ldr, syms, addr, size, pad)
                wg.done()
                sem.receive()
            }(o, ldr, syms, addr, length, pad) }
        } else {
            write_block(ctxt, out, ldr, syms, addr, length, pad)
        }
        if idx != -1 {
            syms = syms[idx + 1..]
        }
        written += length
        addr += length
    }
    wg.wait()
}

function write_block(mutable ctxt: &Link, mutable out: &OutBuf, mutable ldr: &loader::Loader, syms: [loader::Sym], mutable addr: int64, size: int64, pad: [byte]) {
    let mutable st = ctxt.make_reloc_sym_state()
    let eaddr = addr + size
    let mutable prev: loader::Sym = 0
    for s in syms {
        if ldr.attr_sub_symbol(s) {
            continue
        }
        let val = ldr.sym_value(s)
        if val >= eaddr {
            break
        }
        if val < addr {
            ldr.errorf(s, "phase error: addr=%#x but val=%#x sym=%s type=%v sect=%v sect.addr=%#x prev=%s", addr, val, ldr.sym_name(s), ldr.sym_type(s), ldr.sym_sect(s).name, ldr.sym_sect(s).vaddr, ldr.sym_name(prev))
            errorexit()
        }
        prev = s
        if addr < val {
            out.write_string_pad("", (val - addr) as integer, pad)
            addr = val
        }
        let p = out.write_sym(ldr, s)
        st.relocsym(s, p)
        if ldr.is_generated_sym(s) {
            let f = ctxt.generator_syms[s]
            f(ctxt, s)
        }
        addr += p.length() as int64
        let siz = ldr.sym_size(s)
        if addr < val + siz {
            out.write_string_pad("", (val + siz - addr) as integer, pad)
            addr = val + siz
        }
        if addr != val + siz {
            ldr.errorf(s, "phase error: addr=%#x value+size=%#x", addr, val + siz)
            errorexit()
        }
        if val + siz >= eaddr {
            break
        }
    }
    if addr < eaddr {
        out.write_string_pad("", (eaddr - addr) as integer, pad)
    }
}

type WriteFn = (&Link, &OutBuf, int64, int64) -> unit

// write_parallel handles scheduling parallel execution of data write functions.
function write_parallel(mutable wg: &sync::WaitGroup, fn: WriteFn, mutable ctxt: &Link, seek: uint64, vaddr: uint64, length: uint64) {
    if ctxt.out.is_mmapped() {
        let out = ctxt.out.view(seek)
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            fn(ctxt, out, vaddr as int64, length as int64)
        }() }
    } else {
        ctxt.out.seek_set(seek as int64)
        fn(ctxt, ctxt.out, vaddr as int64, length as int64)
    }
}

function datblk(ctxt: &Link, out: &OutBuf, addr: int64, size: int64) {
    write_datblk_to_out_buf(ctxt, out, addr, size)
}

// Used only on Wasm for now.
export function datblk_bytes(ctxt: &Link, addr: int64, size: int64) -> [byte] {
    let buf = ([byte])::with_length(size)
    let out = &OutBuf { heap: buf }
    write_datblk_to_out_buf(ctxt, out, addr, size)
    return buf
}

function write_datblk_to_out_buf(ctxt: &Link, out: &OutBuf, addr: int64, size: int64) {
    write_blocks(ctxt, out, ctxt.out_sem, ctxt.loader, ctxt.datap, addr, size, zeros[..])
}

function dwarfblk(ctxt: &Link, out: &OutBuf, addr: int64, size: int64) {
    let mutable n = 0
    for i in 0..<dwarfp.length() {
        n += dwarfp[i].syms.length()
    }
    let mutable syms = ([loader::Sym])::with_capacity(n)
    for i in 0..<dwarfp.length() {
        syms = syms.extend(dwarfp[i].syms)
    }
    write_blocks(ctxt, out, ctxt.out_sem, ctxt.loader, syms, addr, size, zeros[..])
}

function pdatablk(ctxt: &Link, out: &OutBuf, addr: int64, size: int64) {
    write_blocks(ctxt, out, ctxt.out_sem, ctxt.loader, sehp.pdata, addr, size, zeros[..])
}

function xdatablk(ctxt: &Link, out: &OutBuf, addr: int64, size: int64) {
    write_blocks(ctxt, out, ctxt.out_sem, ctxt.loader, sehp.xdata, addr, size, zeros[..])
}

let mutable cov_counter_data_start_off: uint64

let mutable cov_counter_data_len: uint64

let mutable zeros: [byte; 512]

let mutable strdata = ({string: string})::new()

let mutable strnames: [string]

function addstrdata1(ctxt: &Link, arg: string) {
    let eq = strings::index(arg, "=")
    let dot = strings::last_index(arg[..<eq + 1], ".")
    if eq < 0 or dot < 0 {
        exitf("-X flag requires argument of the form importpath.name=value")
    }
    let mutable pkg = arg[..<dot]
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN and pkg == "main" {
        pkg = *flag_plugin_path
    }
    pkg = objabi::path_to_prefix(pkg)
    let name = pkg + arg[dot..<eq]
    let value = arg[eq + 1..]
    {
        let (_, ok) = strdata[name]
        if not ok {
            strnames = strnames.appending(name)
        }
    }
    strdata[name] = value
}

// addstrdata sets the initial value of the string variable name to value.
function addstrdata(arch: &sys::Arch, mutable l: &loader::Loader, name: string, value: string) {
    let s = l.lookup(name, 0)
    if s == 0 {
        return
    }
    {
        let go_type = l.sym_go_type(s)
        if go_type == 0 {
            return
        } else {
            {
                let type_name = l.sym_name(go_type)
                if type_name != "type:string" {
                    errorf("%s: cannot set with -X: not a var of type string (%s)", name, type_name)
                    return
                }
            }
        }
    }
    if not l.attr_reachable(s) {
        return
    }
    let mutable bld = l.make_symbol_updater(s)
    if bld.type() == sym::SBSS {
        bld.set_type(sym::SDATA)
    }
    let p = fmt::sprintf("%s.str", name)
    let mutable sbld = l.create_sym_for_update(p, 0)
    sbld.addstring(value)
    sbld.set_type(sym::SRODATA)
    bld.set_data(([byte])::with_length(arch.ptr_size * 2))
    bld.set_read_only(false)
    bld.reset_relocs()
    bld.set_addr_plus(arch, 0, sbld.sym(), 0)
    bld.set_uint(arch, arch.ptr_size as int64, value.length() as uint64)
}

function (ctxt: &Link).dostrdata() {
    for name in strnames {
        addstrdata(ctxt.target.arch, ctxt.loader, name, strdata[name])
    }
}

// addgostring adds str, as a Go string value, to s. symname is the name of the
// symbol used to define the string data and must be unique per linked object.
function addgostring(mutable ctxt: &Link, mutable ldr: &loader::Loader, mutable s: &loader::SymbolBuilder, symname: string, str: string) {
    let mutable sdata = ldr.create_sym_for_update(symname, 0)
    if sdata.type() != sym::SXXX {
        ctxt.errorf(s.sym(), "duplicate symname in addgostring: %s", symname)
    }
    sdata.set_local(true)
    sdata.set_type(sym::SRODATA)
    sdata.set_size(str.length() as int64)
    sdata.set_data(str as [byte])
    s.add_addr(ctxt.target.arch, sdata.sym())
    s.add_uint(ctxt.target.arch, str.length() as uint64)
}

function addinitarrdata(ctxt: &Link, mutable ldr: &loader::Loader, s: loader::Sym) {
    let p = ldr.sym_name(s) + ".ptr"
    let mutable sp = ldr.create_sym_for_update(p, 0)
    sp.set_type(sym::SINITARR)
    sp.set_size(0)
    sp.set_duplicate_ok(true)
    sp.add_addr(ctxt.target.arch, s)
}

// symalign returns the required alignment for the given symbol s.
function symalign(mutable ldr: &loader::Loader, s: loader::Sym) -> int32 {
    let min = thearch.minalign as int32
    let mutable align = ldr.sym_align(s)
    if align >= min {
        return align
    } else if align != 0 {
        return min
    }
    align = thearch.maxalign as int32
    let ssz = ldr.sym_size(s)
    while align as int64 > ssz and align > min {
        align >>= 1
    }
    ldr.set_sym_align(s, align)
    return align
}

function aligndatsize(state: &DodataState, datsize: int64, s: loader::Sym) -> int64 {
    return rnd(datsize, symalign(state.ctxt.loader, s) as int64)
}

const DEBUG_GC_PROG = false

export struct GCProg {
    ctxt: &Link,
    sym: &loader::SymbolBuilder,
    w: gcprog::Writer,
}

export function (mutable p: &GCProg).init(mutable ctxt: &Link, name: string) {
    p.ctxt = ctxt
    p.sym = ctxt.loader.create_sym_for_update(name, 0)
    p.w.init(p.write_byte())
    if DEBUG_GC_PROG {
        fmt::fprintf(os::stderr, "ld: start GCProg %s\n", name)
        p.w.debug(os::stderr)
    }
}

function (mutable p: &GCProg).write_byte() -> (byte) -> unit {
    return function(x: byte) {
        p.sym.add_uint8(x)
    }
}

export function (mutable p: &GCProg).end(size: int64) {
    p.w.zero_until(size / (p.ctxt.target.arch.ptr_size as int64))
    p.w.end()
    if DEBUG_GC_PROG {
        fmt::fprintf(os::stderr, "ld: end GCProg\n")
    }
}

export function (mutable p: &GCProg).add_sym(s: loader::Sym) {
    let mutable ldr = p.ctxt.loader
    let typ = ldr.sym_go_type(s)
    if typ == 0 {
        when ldr.sym_name(s) is {
            "runtime.data" | "runtime.edata" | "runtime.bss" | "runtime.ebss" | "runtime.gcdata" | "runtime.gcbss" => {
                return
            }
        }
        p.ctxt.errorf(p.sym.sym(), "missing Go type information for global symbol %s: size %d", ldr.sym_name(s), ldr.sym_size(s))
        return
    }
    if DEBUG_GC_PROG {
        fmt::fprintf(os::stderr, "gcprog sym: %s at %d (ptr=%d)\n", ldr.sym_name(s), ldr.sym_value(s), ldr.sym_value(s) / (p.ctxt.target.arch.ptr_size as int64))
    }
    let sval = ldr.sym_value(s)
    p.add_type(sval, typ)
}

// Add to the gc program the ptr bits for the type typ at
// byte offset off in the region being described.
// The type must have a pointer in it.
export function (mutable p: &GCProg).add_type(off: int64, typ: loader::Sym) {
    let mutable ldr = p.ctxt.loader
    let typ_data = ldr.data(typ)
    let ptrdata = decodetype_ptrdata(p.ctxt.target.arch, typ_data)
    if ptrdata == 0 {
        p.ctxt.errorf(p.sym.sym(), "has no pointers but in data section")
    }
    when decodetype_kind(p.ctxt.target.arch, typ_data) is {
        abi::ARRAY => {
            let elem = decodetype_array_elem(p.ctxt, p.ctxt.target.arch, typ)
            let n = decodetype_array_len(ldr, p.ctxt.target.arch, typ)
            p.add_type(off, elem)
            if n > 1 {
                let elem_size = decodetype_size(p.ctxt.target.arch, ldr.data(elem))
                let ptrsize = p.ctxt.target.arch.ptr_size as int64
                p.w.zero_until((off + elem_size) / ptrsize)
                p.w.repeat(elem_size / ptrsize, n - 1)
            }
        }
        abi::STRUCT => {
            let n_field = decodetype_struct_field_count(ldr, p.ctxt.target.arch, typ)
            {
                let mutable i = 0
                while i < n_field {
                    let f_typ = decodetype_struct_field_type(p.ctxt, p.ctxt.target.arch, typ, i)
                    if decodetype_ptrdata(p.ctxt.target.arch, ldr.data(f_typ)) == 0 {
                        i += 1
                        continue
                    }
                    let f_off = decodetype_struct_field_offset(ldr, p.ctxt.target.arch, typ, i)
                    p.add_type(off + f_off, f_typ)
                    i += 1
                }
            }
        }
        _ => {
            if decodetype_gc_mask_on_demand(p.ctxt.target.arch, typ_data) {
                p.ctxt.errorf(p.sym.sym(), "GC mask not available")
            }
            let ptrsize = p.ctxt.target.arch.ptr_size as int64
            let mask = decodetype_gcmask(p.ctxt, typ)
            {
                let mutable i = 0 as int64
                while i < ptrdata / ptrsize {
                    if (mask[i / 8] >> ((i % 8) as uint)) & 1 != 0 {
                        p.w.ptr(off / ptrsize + i)
                    }
                    i += 1
                }
            }
        }
    }
}

// CUTOFF is the maximum data section size permitted by the linker
// (see issue #9862).
const CUTOFF = 2e9

// check accumulated size of data sections
function (state: &DodataState).checkdatsize(symn: sym::SymKind) {
    if state.datsize > CUTOFF {
        errorf("too much data, last section %v (%d, over %v bytes)", symn, state.datsize, CUTOFF)
    }
}

function check_sect_size(sect: &sym::Section) {
    if sect.length > CUTOFF {
        errorf("too much data in section %s (%d, over %v bytes)", sect.name, sect.length, CUTOFF)
    }
}

// fix_zero_sized_symbols gives a few special symbols with zero size some space.
function fix_zero_sized_symbols(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let define_runtime_types = function() {
        let mutable types = ldr.create_sym_for_update("runtime.types", 0)
        types.set_type(sym::STYPE)
        types.set_size(ctxt.target.arch.ptr_size as int64)
        types.set_align(ctxt.target.arch.ptr_size as int32)
        ldr.set_attr_special(types.sym(), false)
    }
    if not (ctxt.dynlinking_go() and ctxt.target.head_type == objabi::HDARWIN) and not (ctxt.target.head_type == objabi::HAIX and ctxt.target.link_mode == LINK_EXTERNAL) {
        if ctxt.target.head_type == objabi::HAIX {
            define_runtime_types()
        }
        return
    }
    let mutable bss = ldr.create_sym_for_update("runtime.bss", 0)
    bss.set_size(8)
    ldr.set_attr_special(bss.sym(), false)
    let mutable ebss = ldr.create_sym_for_update("runtime.ebss", 0)
    ldr.set_attr_special(ebss.sym(), false)
    let mutable data = ldr.create_sym_for_update("runtime.data", 0)
    data.set_size(8)
    ldr.set_attr_special(data.sym(), false)
    let mutable edata = ldr.create_sym_for_update("runtime.edata", 0)
    ldr.set_attr_special(edata.sym(), false)
    if ctxt.target.head_type == objabi::HAIX {
        edata.set_type(sym::SXCOFFTOC)
    }
    let mutable noptrbss = ldr.create_sym_for_update("runtime.noptrbss", 0)
    noptrbss.set_size(8)
    ldr.set_attr_special(noptrbss.sym(), false)
    let mutable enoptrbss = ldr.create_sym_for_update("runtime.enoptrbss", 0)
    ldr.set_attr_special(enoptrbss.sym(), false)
    let mutable noptrdata = ldr.create_sym_for_update("runtime.noptrdata", 0)
    noptrdata.set_size(8)
    ldr.set_attr_special(noptrdata.sym(), false)
    let mutable enoptrdata = ldr.create_sym_for_update("runtime.enoptrdata", 0)
    ldr.set_attr_special(enoptrdata.sym(), false)
    define_runtime_types()
    let mutable etypes = ldr.create_sym_for_update("runtime.etypes", 0)
    etypes.set_type(sym::STYPE)
    ldr.set_attr_special(etypes.sym(), false)
    if ctxt.target.head_type == objabi::HAIX {
        let mutable rodata = ldr.create_sym_for_update("runtime.rodata", 0)
        rodata.set_type(sym::SSTRING)
        rodata.set_size(8)
        ldr.set_attr_special(rodata.sym(), false)
        let mutable erodata = ldr.create_sym_for_update("runtime.erodata", 0)
        ldr.set_attr_special(erodata.sym(), false)
    }
}

// DodataState.make_relro_for_shared_lib creates a section of readonly data if necessary.
function (mutable state: &DodataState).make_relro_for_shared_lib(mutable target: &Link) {
    if not target.target.use_relro() {
        return
    }
    let mutable ldr = target.loader
    let mutable ro = ([loader::Sym])::with_length(0)
    let mutable relro = state.data[sym::SRODATARELRO]
    for s in state.data[sym::SRODATA] {
        let mutable relocs = ldr.relocs(s)
        if relocs.count() == 0 {
            ro = ro.appending(s)
        } else {
            state.set_sym_type(s, sym::SRODATARELRO)
            {
                let outer = ldr.outer_sym(s)
                if outer != 0 {
                    state.set_sym_type(outer, sym::SRODATARELRO)
                }
            }
            relro = relro.appending(s)
        }
    }
    for s in relro {
        {
            let outer = ldr.outer_sym(s)
            if outer != 0 {
                let st = state.sym_type(s)
                let ost = state.sym_type(outer)
                if st != ost {
                    state.ctxt.errorf(s, "inconsistent types for symbol and its Outer %s (%v != %v)", ldr.sym_name(outer), st, ost)
                }
            }
        }
    }
    state.data[sym::SRODATA] = ro
    state.data[sym::SRODATARELRO] = relro
}

// DodataState holds bits of state information needed by dodata() and the
// various helpers it calls. The lifetime of these items should not extend
// past the end of dodata().
struct DodataState {
    ctxt: &Link,
    data: [[loader::Sym]; sym::S_FIRST_UNALLOCATED],
    data_max_align: [int32; sym::S_FIRST_UNALLOCATED],
    sym_group_type: [sym::SymKind],
    datsize: int64,
}

// DodataState.sym_type returns the (possibly overridden) type of 's'.
function (mutable state: &DodataState).sym_type(s: loader::Sym) -> sym::SymKind {
    if s as integer < state.sym_group_type.length() {
        {
            let override = state.sym_group_type[s]
            if override != 0 {
                return override
            }
        }
    }
    return state.ctxt.loader.sym_type(s)
}

// DodataState.set_sym_type sets a new override type for 's'.
function (mutable state: &DodataState).set_sym_type(s: loader::Sym, kind: sym::SymKind) {
    if s == 0 {
        panic("bad")
    }
    if s as integer < state.sym_group_type.length() {
        state.sym_group_type[s] = kind
    } else {
        let mutable su = state.ctxt.loader.make_symbol_updater(s)
        su.set_type(kind)
    }
}

function (ctxt: &Link).dodata(sym_group_type: [sym::SymKind]) {
    fix_zero_sized_symbols(ctxt)
    let mutable state = DodataState { ctxt: ctxt, sym_group_type: sym_group_type }
    let mutable ldr = ctxt.loader
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) or ldr.attr_special(s) or ldr.attr_sub_symbol(s) or not ldr.top_level_sym(s) {
                s += 1
                continue
            }
            let st = state.sym_type(s)
            if st <= sym::STEXTEND or st >= sym::S_FIRST_UNALLOCATED {
                s += 1
                continue
            }
            state.data[st] = state.data[st].appending(s)
            if ldr.attr_on_list(s) {
                log::fatalf("symbol %s listed multiple times", ldr.sym_name(s))
            }
            ldr.set_attr_on_list(s, true)
            s += 1
        }
    }
    let filter_reachable_seh = function(syms: [loader::Sym]) -> [loader::Sym] {
        let mutable out = syms[..<0]
        for s in syms {
            if ldr.attr_reachable(s) {
                out = out.appending(s)
            }
        }
        return out
    }
    sehp.pdata = filter_reachable_seh(sehp.pdata)
    sehp.xdata = filter_reachable_seh(sehp.xdata)
    if ctxt.target.head_type == objabi::HDARWIN {
        machosymorder(ctxt)
    }
    state.dynreloc(ctxt)
    state.make_relro_for_shared_lib(ctxt)
    let last_sym = (ldr.n_sym() - 1) as loader::Sym
    ldr.set_sym_align(last_sym, ldr.sym_align(last_sym))
    let mutable wg = sync::WaitGroup {}
    for symn in 0..<state.data.length() {
        let symn = symn as sym::SymKind
        wg.add(1)
        concurrently { function() {
            (state.data[symn], state.data_max_align[symn]) = state.dodata_sect(ctxt, symn, state.data[symn])
            wg.done()
        }() }
    }
    wg.wait()
    if ctxt.target.is_elf {
        let mutable syms = state.data[sym::SELFROSECT]
        let mutable reli = -1
        let mutable plti = -1
        for (i, s) in syms {
            when ldr.sym_name(s) is {
                ".rel.plt" | ".rela.plt" => {
                    plti = i
                }
                ".rel" | ".rela" => {
                    reli = i
                }
            }
        }
        if reli >= 0 and plti >= 0 and plti != reli + 1 {
            let mutable first: integer = 0
            let mutable second: integer = 0
            if plti > reli {
                (first, second) = (reli, plti)
            } else {
                (first, second) = (plti, reli)
            }
            let rel = syms[reli]
            let plt = syms[plti]
            syms[first + 2..].copy_from(syms[first + 1..<second])
            syms[first + 0] = rel
            syms[first + 1] = plt
            ldr.set_sym_align(rel, ctxt.target.arch.reg_size as int32)
            ldr.set_sym_align(plt, ctxt.target.arch.reg_size as int32)
        }
        state.data[sym::SELFROSECT] = syms
    }
    if ctxt.target.head_type == objabi::HAIX and ctxt.target.link_mode == LINK_EXTERNAL {
        ldr.set_sym_align(ldr.lookup("runtime.data", 0), state.data_max_align[sym::SDATA])
        ldr.set_sym_align(ldr.lookup("runtime.bss", 0), state.data_max_align[sym::SBSS])
    }
    state.allocate_data_sections(ctxt)
    state.allocate_seh_sections(ctxt)
    state.allocate_dwarf_sections(ctxt)
    let mutable n = 1 as int16
    for sect in segtext.sections {
        sect.extnum = n
        n += 1
    }
    for sect in segrodata.sections {
        sect.extnum = n
        n += 1
    }
    for sect in segrelrodata.sections {
        sect.extnum = n
        n += 1
    }
    for sect in segdata.sections {
        sect.extnum = n
        n += 1
    }
    for sect in segdwarf.sections {
        sect.extnum = n
        n += 1
    }
    for sect in segpdata.sections {
        sect.extnum = n
        n += 1
    }
    for sect in segxdata.sections {
        sect.extnum = n
        n += 1
    }
}

// DodataState.allocate_data_section_for_sym creates a new sym.Section into which a
// single symbol will be placed. Here "seg" is the segment into which
// the section will go, "s" is the symbol to be placed into the new
// section, and "rwx" contains permissions for the section.
function (mutable state: &DodataState).allocate_data_section_for_sym(seg: &sym::Segment, s: loader::Sym, rwx: integer) -> &sym::Section {
    let mutable ldr = state.ctxt.loader
    let mutable sname = ldr.sym_name(s)
    if strings::has_prefix(sname, "go:") {
        sname = ".go." + sname["go:".length()..]
    }
    let mutable sect = addsection(ldr, state.ctxt.target.arch, seg, sname, rwx)
    sect.align = symalign(ldr, s)
    state.datsize = rnd(state.datsize, sect.align as int64)
    sect.vaddr = state.datsize as uint64
    return sect
}

// DodataState.allocate_named_data_section creates a new sym.Section for a category
// of data symbols. Here "seg" is the segment into which the section
// will go, "sName" is the name to give to the section, "types" is a
// range of symbol types to be put into the section, and "rwx"
// contains permissions for the section.
function (mutable state: &DodataState).allocate_named_data_section(seg: &sym::Segment, s_name: string, types: [sym::SymKind], rwx: integer) -> &sym::Section {
    let mutable sect = addsection(state.ctxt.loader, state.ctxt.target.arch, seg, s_name, rwx)
    if types.length() == 0 {
        sect.align = 1
    } else if types.length() == 1 {
        sect.align = state.data_max_align[types[0]]
    } else {
        for symn in types {
            let align = state.data_max_align[symn]
            if sect.align < align {
                sect.align = align
            }
        }
    }
    state.datsize = rnd(state.datsize, sect.align as int64)
    sect.vaddr = state.datsize as uint64
    return sect
}

// DodataState.assign_dsyms_to_section assigns a collection of data symbols to a
// newly created section. "sect" is the section into which to place
// the symbols, "syms" holds the list of symbols to assign,
// "forceType" (if non-zero) contains a new sym type to apply to each
// sym during the assignment, and "aligner" is a hook to call to
// handle alignment during the assignment process.
function (mutable state: &DodataState).assign_dsyms_to_section(mutable sect: &sym::Section, syms: [loader::Sym], force_type: sym::SymKind, aligner: (&DodataState, int64, loader::Sym) -> int64) {
    let mutable ldr = state.ctxt.loader
    for s in syms {
        state.datsize = aligner(state, state.datsize, s)
        ldr.set_sym_sect(s, sect)
        if force_type != sym::SXXX {
            state.set_sym_type(s, force_type)
        }
        ldr.set_sym_value(s, ((state.datsize as uint64) - sect.vaddr) as int64)
        state.datsize += ldr.sym_size(s)
    }
    sect.length = (state.datsize as uint64) - sect.vaddr
}

function (mutable state: &DodataState).assign_to_section(sect: &sym::Section, symn: sym::SymKind, force_type: sym::SymKind) {
    state.assign_dsyms_to_section(sect, state.data[symn], force_type, aligndatsize)
    state.checkdatsize(symn)
}

// DodataState.allocate_single_sym_sections walks through the bucketed data symbols
// with type 'symn', creates a new section for each sym, and assigns
// the sym to a newly created section. Section name is set from the
// symbol name. "Seg" is the segment into which to place the new
// section, "forceType" is the new sym.SymKind to assign to the symbol
// within the section, and "rwx" holds section permissions.
function (mutable state: &DodataState).allocate_single_sym_sections(seg: &sym::Segment, symn: sym::SymKind, force_type: sym::SymKind, rwx: integer) {
    let mutable ldr = state.ctxt.loader
    for s in state.data[symn] {
        let mutable sect = state.allocate_data_section_for_sym(seg, s, rwx)
        ldr.set_sym_sect(s, sect)
        state.set_sym_type(s, force_type)
        ldr.set_sym_value(s, ((state.datsize as uint64) - sect.vaddr) as int64)
        state.datsize += ldr.sym_size(s)
        sect.length = (state.datsize as uint64) - sect.vaddr
    }
    state.checkdatsize(symn)
}

// DodataState.allocate_named_section_and_assign_syms creates a new section with the
// specified name, then walks through the bucketed data symbols with
// type 'symn' and assigns each of them to this new section. "Seg" is
// the segment into which to place the new section, "secName" is the
// name to give to the new section, "forceType" (if non-zero) contains
// a new sym type to apply to each sym during the assignment, and
// "rwx" holds section permissions.
function (mutable state: &DodataState).allocate_named_section_and_assign_syms(seg: &sym::Segment, sec_name: string, symn: sym::SymKind, force_type: sym::SymKind, rwx: integer) -> &sym::Section {
    let sect = state.allocate_named_data_section(seg, sec_name, [symn], rwx)
    state.assign_dsyms_to_section(sect, state.data[symn], force_type, aligndatsize)
    return sect
}

// DodataState.allocate_data_sections allocates sym.Section objects for data/rodata
// (and related) symbols, and then assigns symbols to those sections.
function (mutable state: &DodataState).allocate_data_sections(mutable ctxt: &Link) {
    let writable: [sym::SymKind] = [sym::SBUILDINFO, sym::SFIPSINFO, sym::SELFSECT, sym::SMACHO, sym::SWINDOWS]
    for symn in writable {
        state.allocate_single_sym_sections(&segdata, symn, sym::SDATA, 0o6)
    }
    let mutable ldr = ctxt.loader
    if state.data[sym::SMODULEDATA].length() > 0 {
        if state.data[sym::SMODULEDATA].length() != 1 {
            errorf("internal error: more than one SMODULEDATA symbol")
        }
        let s = state.data[sym::SMODULEDATA][0]
        let mutable sect = addsection(ldr, ctxt.target.arch, &segdata, ".go.module", 0o6)
        sect.align = symalign(ldr, s)
        state.datsize = rnd(state.datsize, sect.align as int64)
        sect.vaddr = state.datsize as uint64
        ldr.set_sym_sect(s, sect)
        state.set_sym_type(s, sym::SDATA)
        ldr.set_sym_value(s, ((state.datsize as uint64) - sect.vaddr) as int64)
        state.datsize += ldr.sym_size(s)
        sect.length = (state.datsize as uint64) - sect.vaddr
        state.checkdatsize(sym::SMODULEDATA)
    }
    if state.data[sym::SELFGOT].length() > 0 {
        state.allocate_named_section_and_assign_syms(&segdata, ".got", sym::SELFGOT, sym::SDATA, 0o6)
    }
    if state.data[sym::SMACHOGOT].length() > 0 {
        state.allocate_named_section_and_assign_syms(&segdata, ".got", sym::SMACHOGOT, sym::SDATA, 0o6)
    }
    let mutable sect = state.allocate_named_section_and_assign_syms(&segdata, ".noptrdata", sym::SNOPTRDATA, sym::SDATA, 0o6)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.noptrdata", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.enoptrdata", 0), sect)
    state.assign_to_section(sect, sym::SNOPTRDATAFIPSSTART, sym::SDATA)
    state.assign_to_section(sect, sym::SNOPTRDATAFIPS, sym::SDATA)
    state.assign_to_section(sect, sym::SNOPTRDATAFIPSEND, sym::SDATA)
    state.assign_to_section(sect, sym::SNOPTRDATAEND, sym::SDATA)
    let mutable hasinitarr = ctxt.target.link_shared
    when ctxt.target.build_mode is {
        BUILD_MODE_C_ARCHIVE | BUILD_MODE_C_SHARED | BUILD_MODE_SHARED | BUILD_MODE_PLUGIN => {
            hasinitarr = true
        }
    }
    if ctxt.target.head_type == objabi::HAIX {
        if state.data[sym::SINITARR].length() > 0 {
            errorf("XCOFF format doesn't allow .init_array section")
        }
    }
    if hasinitarr and state.data[sym::SINITARR].length() > 0 {
        state.allocate_named_section_and_assign_syms(&segdata, ".init_array", sym::SINITARR, sym::SXXX, 0o6)
    }
    sect = state.allocate_named_section_and_assign_syms(&segdata, ".data", sym::SDATA, sym::SDATA, 0o6)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.data", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.edata", 0), sect)
    state.assign_to_section(sect, sym::SDATAFIPSSTART, sym::SDATA)
    state.assign_to_section(sect, sym::SDATAFIPS, sym::SDATA)
    state.assign_to_section(sect, sym::SDATAFIPSEND, sym::SDATA)
    state.assign_to_section(sect, sym::SDATAEND, sym::SDATA)
    let data_gc_end = state.datsize - (sect.vaddr as int64)
    state.assign_to_section(sect, sym::SXCOFFTOC, sym::SDATA)
    state.checkdatsize(sym::SDATA)
    sect.length = (state.datsize as uint64) - sect.vaddr
    sect = state.allocate_named_section_and_assign_syms(&segdata, ".bss", sym::SBSS, sym::SXXX, 0o6)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.bss", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.ebss", 0), sect)
    let bss_gc_end = state.datsize - (sect.vaddr as int64)
    let gcs_to_emit: [struct { sym_name: string, sym_kind: sym::SymKind, gc_end: int64 }] = [struct { sym_name: string, sym_kind: sym::SymKind, gc_end: int64 } { sym_name: "runtime.gcdata", sym_kind: sym::SDATA, gc_end: data_gc_end }, struct { sym_name: string, sym_kind: sym::SymKind, gc_end: int64 } { sym_name: "runtime.gcbss", sym_kind: sym::SBSS, gc_end: bss_gc_end }]
    for g in gcs_to_emit {
        let mutable gc = GCProg {}
        gc.init(ctxt, g.sym_name)
        for s in state.data[g.sym_kind] {
            gc.add_sym(s)
        }
        gc.end(g.gc_end)
    }
    sect = state.allocate_named_section_and_assign_syms(&segdata, ".noptrbss", sym::SNOPTRBSS, sym::SXXX, 0o6)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.noptrbss", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.enoptrbss", 0), sect)
    let gcmask_sym = ldr.lookup_or_create_sym("runtime.gcmask.*", 0)
    ldr.set_sym_value(gcmask_sym, sect.length as int64)
    ldr.set_sym_sect(gcmask_sym, sect)
    state.assign_to_section(sect, sym::SGCMASK, sym::SNOPTRBSS)
    if ctxt.target.head_type == objabi::HAIX {
        xcoff_update_outer_size(ctxt, (sect.length as int64) - ldr.sym_value(gcmask_sym), sym::SGCMASK)
    }
    cov_counter_data_start_off = sect.length
    state.assign_to_section(sect, sym::SCOVERAGE_COUNTER, sym::SNOPTRBSS)
    cov_counter_data_len = sect.length - cov_counter_data_start_off
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.covctrs", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.ecovctrs", 0), sect)
    cov_counter_data_start_off += cov_counter_data_len % 4
    cov_counter_data_len -= cov_counter_data_len % 4
    if state.data[sym::SLIBFUZZER_8_BIT_COUNTER].length() > 0 {
        let sect = state.allocate_named_section_and_assign_syms(&segdata, ".go.fuzzcntrs", sym::SLIBFUZZER_8_BIT_COUNTER, sym::SXXX, 0o6)
        ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.__start___sancov_cntrs", 0), sect)
        ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.__stop___sancov_cntrs", 0), sect)
        ldr.set_sym_sect(ldr.lookup_or_create_sym("internal/fuzz._counters", 0), sect)
        ldr.set_sym_sect(ldr.lookup_or_create_sym("internal/fuzz._ecounters", 0), sect)
    }
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.end", 0), segdata.sections[segdata.sections.length() - 1])
    if state.data[sym::STLSBSS].length() > 0 {
        let mutable sect: &sym::Section = nil
        if (ctxt.target.is_elf or ctxt.target.head_type == objabi::HAIX) and (ctxt.target.link_mode == LINK_EXTERNAL or not (*flag_d)) {
            sect = addsection(ldr, ctxt.target.arch, &segdata, ".tbss", 0o6)
            sect.align = ctxt.target.arch.ptr_size as int32
            sect.vaddr = 0
        }
        state.datsize = 0
        for s in state.data[sym::STLSBSS] {
            state.datsize = aligndatsize(state, state.datsize, s)
            if sect != nil {
                ldr.set_sym_sect(s, sect)
            }
            ldr.set_sym_value(s, state.datsize)
            state.datsize += ldr.sym_size(s)
        }
        state.checkdatsize(sym::STLSBSS)
        if sect != nil {
            sect.length = state.datsize as uint64
        }
    }
    let mutable segro: &sym::Segment = nil
    if ctxt.target.is_elf and ctxt.target.link_mode == LINK_INTERNAL {
        segro = &segrodata
    } else if ctxt.target.head_type == objabi::HWINDOWS {
        segro = &segrodata
    } else {
        segro = &segtext
    }
    state.datsize = 0
    if state.data[sym::STEXT].length() != 0 {
        let culprit = ldr.sym_name(state.data[sym::STEXT][0])
        errorf("dodata found an sym.STEXT symbol: %s", culprit)
    }
    state.allocate_single_sym_sections(&segtext, sym::SELFRXSECT, sym::SRODATA, 0o5)
    state.allocate_single_sym_sections(&segtext, sym::SMACHOPLT, sym::SRODATA, 0o5)
    sect = state.allocate_named_data_section(segro, ".rodata", sym::read_only, 0o4)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.rodata", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.erodata", 0), sect)
    for symn in sym::read_only {
        let mutable symn_start_value = state.datsize
        if state.data[symn].length() != 0 {
            symn_start_value = aligndatsize(state, symn_start_value, state.data[symn][0])
        }
        state.assign_to_section(sect, symn, sym::SRODATA)
        set_carrier_size(symn, state.datsize - symn_start_value)
        if ctxt.target.head_type == objabi::HAIX {
            xcoff_update_outer_size(ctxt, state.datsize - symn_start_value, symn)
        }
    }
    sect = state.allocate_named_section_and_assign_syms(segro, ".gopclntab", sym::SPCLNTAB, sym::SRODATA, 0o4)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.pclntab", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.pcheader", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.funcnametab", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.cutab", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.filetab", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.pctab", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.functab", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("go:func.*", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.epclntab", 0), sect)
    set_carrier_size(sym::SPCLNTAB, sect.length as int64)
    if ctxt.target.head_type == objabi::HAIX {
        xcoff_update_outer_size(ctxt, sect.length as int64, sym::SPCLNTAB)
    }
    state.allocate_single_sym_sections(segro, sym::SELFROSECT, sym::SRODATA, 0o4)
    let mutable relro_perm = 0o4
    let mutable genrelrosecname = function(suffix: string) -> string {
        if suffix == "" {
            return ".rodata"
        }
        return suffix
    }
    let mutable seg_relro = segro
    if ctxt.target.use_relro() {
        if ctxt.target.link_mode == LINK_EXTERNAL and not ctxt.target.is_aix() and not ctxt.target.is_darwin() {
        } else {
            seg_relro = &segrelrodata
            state.datsize = 0
        }
        relro_perm = 0o6
        if not ctxt.target.is_darwin() {
            genrelrosecname = function(suffix: string) -> string {
                return ".data.rel.ro" + suffix
            }
        }
    }
    let check_outer = function(sect: &sym::Section, symn: sym::SymKind) {
        for s in state.data[symn] {
            let outer = ldr.outer_sym(s)
            if s != 0 and ldr.sym_sect(outer) != nil and ldr.sym_sect(outer) != sect {
                ctxt.errorf(s, "s.Outer (%s) in different section from s, %s != %s", ldr.sym_name(outer), ldr.sym_sect(outer).name, sect.name)
            }
        }
    }
    let create_relro_sect = function(name: string, symn: sym::SymKind) -> &sym::Section {
        let mutable sect = state.allocate_named_data_section(seg_relro, genrelrosecname(name), [symn], relro_perm)
        if symn == sym::STYPE {
            let types_sym = ldr.lookup("runtime.types", 0)
            if types_sym == 0 or ldr.sym_size(types_sym) == 0 {
                state.datsize += ctxt.target.arch.ptr_size as int64
            }
        }
        let mutable symn_start_value = state.datsize
        if state.data[symn].length() > 0 {
            symn_start_value = aligndatsize(state, state.datsize, state.data[symn][0])
        }
        check_outer(sect, symn)
        state.assign_to_section(sect, symn, sym::SRODATA)
        set_carrier_size(symn, state.datsize - symn_start_value)
        if ctxt.target.head_type == objabi::HAIX {
            xcoff_update_outer_size(ctxt, state.datsize - symn_start_value, symn)
        }
        sect.length = (state.datsize as uint64) - sect.vaddr
        return sect
    }
    if state.data[sym::SRODATARELRO].length() > 0 {
        create_relro_sect("", sym::SRODATARELRO)
    }
    sect = create_relro_sect(".go.type", sym::STYPE)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.types", 0), sect)
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.etypes", 0), sect)
    sect = create_relro_sect(".go.func", sym::SGOFUNC)
    state.allocate_single_sym_sections(seg_relro, sym::SELFRELROSECT, sym::SRODATA, relro_perm)
    state.allocate_single_sym_sections(seg_relro, sym::SMACHORELROSECT, sym::SRODATA, relro_perm)
    if state.datsize != state.datsize as uint32 as int64 {
        errorf("read-only data segment too large: %d", state.datsize)
    }
    let mutable siz = 0
    {
        let mutable symn = sym::SELFRXSECT
        while symn < sym::S_FIRST_UNALLOCATED {
            siz += state.data[symn].length()
            symn += 1
        }
    }
    ctxt.datap = ([loader::Sym])::with_capacity(siz)
    {
        let mutable symn = sym::SELFRXSECT
        while symn < sym::S_FIRST_UNALLOCATED {
            ctxt.datap = ctxt.datap.extend(state.data[symn])
            symn += 1
        }
    }
}

// DodataState.allocate_dwarf_sections allocates sym.Section objects for DWARF
// symbols, and assigns symbols to sections.
function (mutable state: &DodataState).allocate_dwarf_sections(ctxt: &Link) {
    let align_one = function(state: &DodataState, datsize: int64, s: loader::Sym) -> int64 {
        return datsize
    }
    let mutable ldr = ctxt.loader
    {
        let mutable i = 0
        while i < dwarfp.length() {
            let s = dwarfp[i].sec_sym()
            let mutable sect = state.allocate_named_data_section(&segdwarf, ldr.sym_name(s), ([sym::SymKind])::with_length(0), 0o4)
            ldr.set_sym_sect(s, sect)
            sect.sym = s
            let cur_type = ldr.sym_type(s)
            state.set_sym_type(s, sym::SRODATA)
            ldr.set_sym_value(s, ((state.datsize as uint64) - sect.vaddr) as int64)
            state.datsize += ldr.sym_size(s)
            let sub_syms = dwarfp[i].sub_syms()
            state.assign_dsyms_to_section(sect, sub_syms, sym::SRODATA, align_one)
            {
                let mutable j = 0
                while j < sub_syms.length() {
                    let s = sub_syms[j]
                    if ctxt.target.head_type == objabi::HAIX and cur_type == sym::SDWARFLOC {
                        add_dwsect_cu_size(".debug_loc", ldr.sym_pkg(s), ldr.sym_size(s) as uint64)
                    }
                    j += 1
                }
            }
            sect.length = (state.datsize as uint64) - sect.vaddr
            check_sect_size(sect)
            i += 1
        }
    }
}

// DodataState.allocate_seh_sections allocate a sym.Section object for SEH
// symbols, and assigns symbols to sections.
function (mutable state: &DodataState).allocate_seh_sections(ctxt: &Link) {
    if sehp.pdata.length() > 0 {
        let sect = state.allocate_named_data_section(&segpdata, ".pdata", ([sym::SymKind])::with_length(0), 0o4)
        state.assign_dsyms_to_section(sect, sehp.pdata, sym::SRODATA, aligndatsize)
        state.checkdatsize(sym::SSEHSECT)
    }
    if sehp.xdata.length() > 0 {
        let sect = state.allocate_named_data_section(&segxdata, ".xdata", ([sym::SymKind])::with_length(0), 0o4)
        state.assign_dsyms_to_section(sect, sehp.xdata, sym::SRODATA, aligndatsize)
        state.checkdatsize(sym::SSEHSECT)
    }
}

struct SymNameSize {
    name: string,
    sz: int64,
    val: int64,
    sym: loader::Sym,
    is_typelink: boolean,
    is_itab: boolean,
    type_str: string,
}

function (state: &DodataState).dodata_sect(mutable ctxt: &Link, symn: sym::SymKind, mutable syms: [loader::Sym]) -> ([loader::Sym], int32) {
    let mutable max_align: int32 = 0
    let mutable head: loader::Sym = 0
    let mutable tail: loader::Sym = 0
    let mutable zerobase: loader::Sym = 0
    let mutable ldr = ctxt.loader
    let mutable sl = ([SymNameSize])::with_length(syms.length())
    let sort_by_size = symn != sym::SELFGOT
    for (k, s) in syms {
        let ss = ldr.sym_size(s)
        sl[k] = SymNameSize { sz: ss, sym: s }
        if not sort_by_size {
            sl[k].name = ldr.sym_name(s)
        }
        let ds = ldr.data(s).length() as int64
        when {
            ss < ds => {
                ctxt.errorf(s, "initialize bounds (%d < %d)", ss, ds)
            }
            ss < 0 => {
                ctxt.errorf(s, "negative size (%d bytes)", ss)
            }
            ss > CUTOFF => {
                ctxt.errorf(s, "symbol too large (%d bytes)", ss)
            }
        }
        if (ctxt.dynlinking_go() and ctxt.target.head_type == objabi::HDARWIN) or (ctxt.target.head_type == objabi::HAIX and ctxt.target.link_mode == LINK_EXTERNAL) {
            when ldr.sym_name(s) is {
                "runtime.text" | "runtime.bss" | "runtime.data" | "runtime.types" | "runtime.rodata" | "runtime.noptrdata" | "runtime.noptrbss" => {
                    head = s
                    continue
                }
                "runtime.etext" | "runtime.ebss" | "runtime.edata" | "runtime.etypes" | "runtime.erodata" | "runtime.enoptrdata" | "runtime.enoptrbss" => {
                    tail = s
                    continue
                }
            }
        } else if ctxt.target.head_type == objabi::HAIX and ldr.sym_name(s) == "runtime.types" {
            head = s
        }
    }
    zerobase = ldr.lookup("runtime.zerobase", 0)
    let sort_head_tail = function(si: loader::Sym, sj: loader::Sym) -> (boolean, boolean) {
        when {
            si == head | sj == tail => {
                return (true, true)
            }
            sj == head | si == tail => {
                return (false, true)
            }
        }
        return (false, false)
    }
    let sort_fn = function(i: integer, j: integer) -> boolean {
        let si = sl[i].sym
        let sj = sl[j].sym
        let isz = sl[i].sz
        let jsz = sl[j].sz
        {
            let (ret, matched) = sort_head_tail(si, sj)
            if matched {
                return ret
            }
        }
        if sort_by_size {
            when {
                si == zerobase => {
                    return jsz != 0
                }
                sj == zerobase => {
                    return isz == 0
                }
                isz != jsz => {
                    return isz < jsz
                }
            }
        } else {
            let iname = sl[i].name
            let jname = sl[j].name
            if iname != jname {
                return iname < jname
            }
        }
        return si < sj
    }
    when symn is {
        sym::SPCLNTAB => {
        }
        sym::STYPE => {
            let type_star = ldr.lookup("type:*", 0)
            for k in 0..<sl.length() {
                let s = sl[k].sym
                sl[k].is_itab = ldr.is_itab(s)
                if not sl[k].is_itab {
                    sl[k].is_typelink = ldr.is_typelink(s)
                    if sl[k].is_typelink {
                        sl[k].type_str = decodetype_str(ldr, ctxt.target.arch, s)
                    }
                }
            }
            sort::slice(sl, function(i: integer, j: integer) -> boolean {
                let si = sl[i].sym
                let sj = sl[j].sym
                {
                    let (ret, matched) = sort_head_tail(si, sj)
                    if matched {
                        return ret
                    }
                }
                if type_star != 0 {
                    if si == type_star {
                        return true
                    } else if sj == type_star {
                        return false
                    }
                }
                let i_is_type = not sl[i].is_itab
                let j_is_type = not sl[j].is_itab
                if i_is_type and j_is_type {
                    let i_is_typelink = sl[i].is_typelink
                    let j_is_typelink = sl[j].is_typelink
                    if i_is_typelink and j_is_typelink {
                        return sl[i].type_str < sl[j].type_str
                    } else if i_is_typelink {
                        return true
                    } else if j_is_typelink {
                        return false
                    }
                } else if i_is_type {
                    return true
                } else if j_is_type {
                    return false
                }
                return sort_fn(i, j)
            })
            let mutable type_link_size = ctxt.target.arch.ptr_size as int64
            let mutable i = 0
            while i < sl.length() {
                let si = sl[i].sym
                if si == head or si == type_star {
                    i += 1
                    continue
                }
                if not sl[i].is_typelink {
                    break
                }
                type_link_size = rnd(type_link_size, symalign(ldr, si) as int64)
                type_link_size += sl[i].sz
                i += 1
            }
            if ctxt.moduledata_type_desc_offset == 0 {
                errorf("internal error: phase error: moduledataTypeDescOffset not set in dodataSect")
            } else {
                let mutable su = ldr.make_symbol_updater(ctxt.moduledata)
                su.set_uint(ctxt.target.arch, ctxt.moduledata_type_desc_offset, type_link_size as uint64)
            }
            let mutable type_size = type_link_size
            while i < sl.length() {
                if sl[i].is_itab {
                    break
                }
                type_size = rnd(type_size, symalign(ldr, sl[i].sym) as int64)
                type_size += sl[i].sz
                i += 1
            }
            if i < sl.length() {
                type_size = rnd(type_size, symalign(ldr, sl[i].sym) as int64)
            }
            if ctxt.moduledata_itab_offset == 0 {
                errorf("internal error: phase error: moduledataItabOffset not set in dodataSect")
            } else {
                let mutable su = ldr.make_symbol_updater(ctxt.moduledata)
                su.set_uint(ctxt.target.arch, ctxt.moduledata_itab_offset, type_size as uint64)
            }
            let mutable itab_size = 0 as int64
            while i < sl.length() {
                itab_size = rnd(itab_size, symalign(ldr, sl[i].sym) as int64)
                itab_size += sl[i].sz
                i += 1
            }
            if ctxt.moduledata_itab_size_offset == 0 {
                errorf("internal error: phase error: moduledataItabSizeOffset not set in dodataSect")
            } else {
                let mutable su = ldr.make_symbol_updater(ctxt.moduledata)
                su.set_uint(ctxt.target.arch, ctxt.moduledata_itab_size_offset, itab_size as uint64)
            }
        }
        _ => {
            sort::slice(sl, sort_fn)
        }
    }
    syms = syms[..<0]
    for k in 0..<sl.length() {
        let s = sl[k].sym
        if s != head and s != tail {
            let align = symalign(ldr, s)
            if max_align < align {
                max_align = align
            }
        }
        syms = syms.appending(s)
    }
    return (syms, max_align)
}

// Add buildid to beginning of text segment, on non-ELF systems.
// Non-ELF binary formats are not always flexible enough to
// give us a place to put the Go build ID. On those systems, we put it
// at the very beginning of the text segment.
// This “header” is read by cmd/go.
function (mutable ctxt: &Link).textbuildid() {
    if ctxt.target.is_elf or *flag_buildid == "" {
        return
    }
    let mutable ldr = ctxt.loader
    let mutable s = ldr.create_sym_for_update("go:buildid", 0)
    let data = "\xff Go build ID: " + strconv::quote(*flag_buildid) + "\n \xff"
    s.set_type(sym::STEXT)
    s.set_data(data as [byte])
    s.set_size(data.length() as int64)
    ctxt.textp = ctxt.textp.appending(0)
    ctxt.textp[1..].copy_from(ctxt.textp)
    ctxt.textp[0] = s.sym()
}

function (ctxt: &Link).buildinfo() {
    let mutable ldr = ctxt.loader
    let mutable s = ldr.create_sym_for_update("go:buildinfo", 0)
    s.set_type(sym::SBUILDINFO)
    s.set_align(16)
    // The \xff is invalid UTF-8, meant to make it less likely
    // to find one of these accidentally.
    const PREFIX = "\xff Go buildinf:"
    let mutable data = ([byte])::with_length(32)
    data.copy_from(PREFIX)
    data[PREFIX.length()] = ctxt.target.arch.ptr_size as byte
    data[PREFIX.length() + 1] = 0
    if ctxt.target.arch.byte_order == binary::big_endian {
        data[PREFIX.length() + 1] = 1
    }
    data[PREFIX.length() + 1] |= 2
    data = append_string(data, strdata["runtime.buildVersion"])
    data = append_string(data, strdata["runtime.modinfo"])
    while data.length() % 16 != 0 {
        data = data.appending(0)
    }
    s.set_data(data)
    s.set_size(data.length() as int64)
    let mutable sr = ldr.create_sym_for_update("go:buildinfo.ref", 0)
    sr.set_type(sym::SRODATA)
    sr.set_align(ctxt.target.arch.ptr_size as int32)
    sr.add_addr(ctxt.target.arch, s.sym())
}

// append_string appends s to data, prefixed by its varint-encoded length.
function append_string(mutable data: [byte], s: string) -> [byte] {
    let v: [byte; binary::MAX_VARINT_LEN64] = ([byte; 10])::zero()
    let n = binary::put_uvarint(v[..], s.length() as uint64)
    data = data.extend(v[..<n])
    data = data.extend(s)
    return data
}

// assign addresses to text
function (mutable ctxt: &Link).textaddress() {
    addsection(ctxt.loader, ctxt.target.arch, &segtext, ".text", 0o5)
    let mutable sect = segtext.sections[0]
    sect.align = funcalign as int32
    let mutable ldr = ctxt.loader
    if *flag_rand_layout != 0 {
        let mutable r = rand::new(rand::new_source(*flag_rand_layout))
        let mutable textp = ctxt.textp
        let mutable i = 0
        if textp.length() > 0 and ldr.sym_name(textp[0]) == "go:buildid" {
            i += 1
        }
        while i < textp.length() and (ldr.sub_sym(textp[i]) != 0 or ldr.attr_sub_symbol(textp[i])) {
            i += 1
        }
        textp = textp[i..]
        r.shuffle(textp.length(), function(i: integer, j: integer) {
            (textp[i], textp[j]) = (textp[j], textp[i])
        })
    }
    sort::slice_stable(ctxt.textp, function(i: integer, j: integer) -> boolean {
        return ldr.sym_type(ctxt.textp[i]) < ldr.sym_type(ctxt.textp[j])
    })
    let text = ctxt.xdefine("runtime.text", sym::STEXT, 0)
    let etext = ctxt.xdefine("runtime.etext", sym::STEXTEND, 0)
    ldr.set_sym_sect(text, sect)
    if ctxt.target.is_aix() and ctxt.target.is_external() {
        let mutable u = ldr.make_symbol_updater(text)
        u.set_align(sect.align)
        u.set_size(8)
    }
    if (ctxt.dynlinking_go() and ctxt.target.is_darwin()) or (ctxt.target.is_aix() and ctxt.target.is_external()) {
        ldr.set_sym_sect(etext, sect)
        ctxt.textp = ctxt.textp.appending_all([etext, 0])
        ctxt.textp[1..].copy_from(ctxt.textp)
        ctxt.textp[0] = text
    }
    let start = rnd(*flag_text_addr, funcalign as int64) as uint64
    let mutable va = start
    let mutable n = 1
    sect.vaddr = va
    let mutable limit = thearch.tramp_limit
    if limit == 0 {
        limit = 1 << 63
    }
    if *flag_debug_text_size != 0 {
        limit = (*flag_debug_text_size) as uint64
    }
    if *flag_debug_tramp > 1 {
        limit = 1
    }
    if ctxt.target.is_aix() and ctxt.target.is_external() {
        limit = 1
    }
    let mutable big = false
    for s in ctxt.textp {
        (sect, n, va) = assign_address(ctxt, sect, n, s, va, false, big)
        if va - start >= limit {
            big = true
            break
        }
    }
    if big {
        for s in ctxt.textp {
            if s != text {
                reset_address(ctxt, s)
            }
        }
        va = start
        let mutable ntramps = 0
        let mutable cur_pkg: string = ""
        for (i, s) in ctxt.textp {
            {
                let sym_pkg = ldr.sym_pkg(s)
                if sym_pkg != "" and cur_pkg != sym_pkg {
                    cur_pkg = sym_pkg
                    let mutable va_tmp = va
                    {
                        let mutable j = i
                        while j < ctxt.textp.length() {
                            let cur_sym = ctxt.textp[j]
                            {
                                let sym_pkg = ldr.sym_pkg(cur_sym)
                                if sym_pkg == "" or cur_pkg != sym_pkg {
                                    break
                                }
                            }
                            (sect, n, va_tmp) = assign_address(ctxt, sect, n, cur_sym, va_tmp, false, false)
                            va_tmp += max_size_trampolines(ctxt, ldr, cur_sym, false)
                            j += 1
                        }
                    }
                }
            }
            if s != text {
                reset_address(ctxt, s)
            }
            (sect, n, va) = assign_address(ctxt, sect, n, s, va, false, big)
            trampoline(ctxt, s)
            while ntramps < ctxt.tramps.length() {
                let tramp = ctxt.tramps[ntramps]
                if ctxt.target.is_aix() and strings::has_prefix(ldr.sym_name(tramp), "runtime.text.") {
                    ntramps += 1
                    continue
                }
                (sect, n, va) = assign_address(ctxt, sect, n, tramp, va, true, big)
                ntramps += 1
            }
        }
        if ntramps != 0 {
            let mutable newtextp = ([loader::Sym])::with_capacity(ctxt.textp.length() + ntramps)
            let mutable i = 0
            for s in ctxt.textp {
                while i < ntramps and ldr.sym_value(ctxt.tramps[i]) < ldr.sym_value(s) {
                    newtextp = newtextp.appending(ctxt.tramps[i])
                    i += 1
                }
                newtextp = newtextp.appending(s)
            }
            newtextp = newtextp.extend(ctxt.tramps[i..<ntramps])
            ctxt.textp = newtextp
        }
    }
    sect.length = va - sect.vaddr + (ctxt.target.arch.min_lc as uint64)
    ldr.set_sym_sect(etext, sect)
    if ldr.sym_value(etext) == 0 {
        ldr.set_sym_value(etext, va as int64)
        ldr.set_sym_value(text, segtext.sections[0].vaddr as int64)
    }
    if ctxt.target.is_windows() {
        collect_seh(ctxt)
    }
}

// assigns address for a text symbol, returns (possibly new) section, its number, and the address.
function assign_address(mutable ctxt: &Link, mutable sect: &sym::Section, mutable n: integer, s: loader::Sym, mutable va: uint64, is_tramp: boolean, big: boolean) -> (&sym::Section, integer, uint64) {
    let mutable ldr = ctxt.loader
    if thearch.assign_address != nil {
        return thearch.assign_address(ldr, sect, n, s, va, is_tramp)
    }
    ldr.set_sym_sect(s, sect)
    if ldr.attr_sub_symbol(s) {
        return (sect, n, va)
    }
    let mutable align = ldr.sym_align(s)
    align = max(align, funcalign as int32)
    va = rnd(va as int64, align as int64) as uint64
    if sect.align < align {
        sect.align = align
    }
    let mutable funcsize = abi::MINFUNC as uint64
    if ldr.sym_size(s) > abi::MINFUNC {
        funcsize = ldr.sym_size(s) as uint64
    }
    if big and split_text_sections(ctxt) and ldr.outer_sym(s) == 0 {
        let mutable text_sizelimit: uint64 = thearch.tramp_limit
        if *flag_debug_text_size != 0 {
            text_sizelimit = (*flag_debug_text_size) as uint64
        }
        if funcsize > text_sizelimit {
            panic(fmt::sprintf("error: text size limit %d less than text symbol %s size of %d", text_sizelimit, ldr.sym_name(s), funcsize))
        }
        if va - sect.vaddr + funcsize + max_size_trampolines(ctxt, ldr, s, is_tramp) > text_sizelimit {
            let mutable sect_align = thearch.funcalign as int32
            if ctxt.target.is_ppc64() {
                // Align the next text section to the worst case function alignment likely
                // to be encountered when processing function symbols. The start address
                // is rounded against the final alignment of the text section later on in
                // (*Link).address. This may happen due to usage of PCALIGN directives
                // larger than Funcalign, or usage of ISA 3.1 prefixed instructions
                // (see ISA 3.1 Book I 1.9).
                const PPC64MAX_FUNCALIGN = 64
                sect_align = PPC64MAX_FUNCALIGN
                va = rnd(va as int64, PPC64MAX_FUNCALIGN) as uint64
            }
            sect.length = va - sect.vaddr
            sect = addsection(ctxt.loader, ctxt.target.arch, &segtext, ".text", 0o5)
            sect.vaddr = va
            sect.align = sect_align
            ldr.set_sym_sect(s, sect)
            let mutable ntext = ldr.create_sym_for_update(fmt::sprintf("runtime.text.%d", n), 0)
            ntext.set_sect(sect)
            if ctxt.target.is_aix() {
                ntext.set_type(sym::STEXT)
                ntext.set_size(abi::MINFUNC as int64)
                ntext.set_on_list(true)
                ntext.set_align(sect_align)
                ctxt.tramps = ctxt.tramps.appending(ntext.sym())
                ntext.set_value(va as int64)
                va += ntext.size() as uint64
                {
                    let align = ldr.sym_align(s)
                    if align != 0 {
                        va = rnd(va as int64, align as int64) as uint64
                    } else {
                        va = rnd(va as int64, funcalign as int64) as uint64
                    }
                }
            }
            n += 1
        }
    }
    ldr.set_sym_value(s, 0)
    {
        let mutable sub = s
        while sub != 0 {
            ldr.set_sym_value(sub, ldr.sym_value(sub) + (va as int64))
            if ctxt.debugvlog > 2 {
                fmt::println("assign text address:", ldr.sym_name(sub), ldr.sym_value(sub))
            }
            sub = ldr.sub_sym(sub)
        }
    }
    va += funcsize
    return (sect, n, va)
}

function reset_address(ctxt: &Link, s: loader::Sym) {
    let mutable ldr = ctxt.loader
    if ldr.outer_sym(s) != 0 {
        return
    }
    let oldv = ldr.sym_value(s)
    {
        let mutable sub = s
        while sub != 0 {
            ldr.set_sym_value(sub, ldr.sym_value(sub) - oldv)
            sub = ldr.sub_sym(sub)
        }
    }
}

// Return whether we may need to split text sections.
// On PPC64x, when external linking, a text section should not be
// larger than 2^25 bytes due to the size of call target offset field
// in the 'bl' instruction. Splitting into smaller text sections
// smaller than this limit allows the system linker to modify the long
// calls appropriately. The limit allows for the space needed for
// tables inserted by the linker.
// The same applies to Darwin/ARM64, with 2^27 byte threshold.
// Similarly for ARM, we split sections (at 2^25 bytes) to avoid
// inconsistencies between the Go linker's reachability calculations
// (e.g. will direct call from X to Y need a trampoline) and similar
// machinery in the external linker; see #58425 for more on the
// history here.
function split_text_sections(mutable ctxt: &Link) -> boolean {
    return (ctxt.target.is_arm() or ctxt.target.is_ppc64() or (ctxt.target.is_arm64() and ctxt.target.is_darwin())) and ctxt.target.is_external()
}

// On Wasm, we reserve 4096 bytes for zero page, then 8192 bytes for wasm_exec.js
// to store command line args and environment variables.
// Data sections starts from at least address 12288.
// Keep in sync with wasm_exec.js.
const WASM_MIN_DATA_ADDR = 4096 + 8192

// Link.address assigns virtual addresses to all segments and sections and
// returns all segments in file order.
function (mutable ctxt: &Link).address() -> [&sym::Segment] {
    let mutable order: [&sym::Segment] = nil
    let mutable va = (*flag_text_addr) as uint64
    order = order.appending(&segtext)
    segtext.rwx = 0o5
    segtext.vaddr = va
    for (i, s) in segtext.sections {
        va = rnd(va as int64, s.align as int64) as uint64
        s.vaddr = va
        va += s.length
        if ctxt.target.is_wasm() and i == 0 and va < WASM_MIN_DATA_ADDR {
            va = WASM_MIN_DATA_ADDR
        }
    }
    segtext.length = va - ((*flag_text_addr) as uint64)
    if segrodata.sections.length() > 0 {
        va = rnd(va as int64, *flag_round) as uint64
        order = order.appending(&segrodata)
        segrodata.rwx = 0o4
        segrodata.vaddr = va
        for s in segrodata.sections {
            va = rnd(va as int64, s.align as int64) as uint64
            s.vaddr = va
            va += s.length
        }
        segrodata.length = va - segrodata.vaddr
    }
    if segrelrodata.sections.length() > 0 {
        va = rnd(va as int64, *flag_round) as uint64
        if ctxt.target.head_type == objabi::HAIX {
            va += (XCOFFDATABASE as uint64) - (XCOFFTEXTBASE as uint64)
        }
        order = order.appending(&segrelrodata)
        segrelrodata.rwx = 0o6
        segrelrodata.vaddr = va
        for s in segrelrodata.sections {
            va = rnd(va as int64, s.align as int64) as uint64
            s.vaddr = va
            va += s.length
        }
        segrelrodata.length = va - segrelrodata.vaddr
    }
    va = rnd(va as int64, *flag_round) as uint64
    if ctxt.target.head_type == objabi::HAIX and segrelrodata.sections.length() == 0 {
        va += (XCOFFDATABASE as uint64) - (XCOFFTEXTBASE as uint64)
    }
    order = order.appending(&segdata)
    segdata.rwx = 0o6
    if *flag_data_addr != -1 {
        segdata.vaddr = (*flag_data_addr) as uint64
        va = segdata.vaddr
    } else {
        segdata.vaddr = va
    }
    let mutable data: &sym::Section = nil
    let mutable noptr: &sym::Section = nil
    let mutable bss: &sym::Section = nil
    let mutable noptrbss: &sym::Section = nil
    let mutable fuzz_counters: &sym::Section = nil
    for (i, s) in segdata.sections {
        if (ctxt.target.is_elf or ctxt.target.head_type == objabi::HAIX) and s.name == ".tbss" {
            continue
        }
        let mutable vlen = s.length as int64
        if i + 1 < segdata.sections.length() and not ((ctxt.target.is_elf or ctxt.target.head_type == objabi::HAIX) and segdata.sections[i + 1].name == ".tbss") {
            vlen = (segdata.sections[i + 1].vaddr - s.vaddr) as int64
        }
        s.vaddr = va
        va += vlen as uint64
        segdata.length = va - segdata.vaddr
        when s.name is {
            ".data" => {
                data = s
            }
            ".noptrdata" => {
                noptr = s
            }
            ".bss" => {
                bss = s
            }
            ".noptrbss" => {
                noptrbss = s
            }
            ".go.fuzzcntrs" => {
                fuzz_counters = s
            }
        }
    }
    segdata.filelen = bss.vaddr - segdata.vaddr
    if segpdata.sections.length() > 0 {
        va = rnd(va as int64, *flag_round) as uint64
        order = order.appending(&segpdata)
        segpdata.rwx = 0o4
        segpdata.vaddr = va
        for s in segpdata.sections {
            va = rnd(va as int64, s.align as int64) as uint64
            s.vaddr = va
            va += s.length
        }
        segpdata.length = va - segpdata.vaddr
    }
    if segxdata.sections.length() > 0 {
        va = rnd(va as int64, *flag_round) as uint64
        order = order.appending(&segxdata)
        segxdata.rwx = 0o4
        segxdata.vaddr = va
        for s in segxdata.sections {
            va = rnd(va as int64, s.align as int64) as uint64
            s.vaddr = va
            va += s.length
        }
        segxdata.length = va - segxdata.vaddr
    }
    va = rnd(va as int64, *flag_round) as uint64
    order = order.appending(&segdwarf)
    segdwarf.rwx = 0o6
    segdwarf.vaddr = va
    for (i, s) in segdwarf.sections {
        let mutable vlen = s.length as int64
        if i + 1 < segdwarf.sections.length() {
            vlen = (segdwarf.sections[i + 1].vaddr - s.vaddr) as int64
        }
        s.vaddr = va
        va += vlen as uint64
        if ctxt.target.head_type == objabi::HWINDOWS {
            va = rnd(va as int64, pefilealign) as uint64
        }
        segdwarf.length = va - segdwarf.vaddr
    }
    let mutable ldr = ctxt.loader
    let rodata = ldr.sym_sect(ldr.lookup_or_create_sym("runtime.rodata", 0))
    let pclntab = ldr.sym_sect(ldr.lookup_or_create_sym("runtime.pclntab", 0))
    let types = ldr.sym_sect(ldr.lookup_or_create_sym("runtime.types", 0))
    for s in ctxt.datap {
        {
            let sect = ldr.sym_sect(s)
            if sect != nil {
                ldr.add_to_sym_value(s, sect.vaddr as int64)
            }
        }
        let v = ldr.sym_value(s)
        {
            let mutable sub = ldr.sub_sym(s)
            while sub != 0 {
                ldr.add_to_sym_value(sub, v)
                sub = ldr.sub_sym(sub)
            }
        }
    }
    for si in dwarfp {
        for s in si.syms {
            {
                let sect = ldr.sym_sect(s)
                if sect != nil {
                    ldr.add_to_sym_value(s, sect.vaddr as int64)
                }
            }
            let mutable sub = ldr.sub_sym(s)
            if sub != 0 {
                panic(fmt::sprintf("unexpected sub-sym for %s %s", ldr.sym_name(s), ldr.sym_type(s).string()))
            }
            let v = ldr.sym_value(s)
            while sub != 0 {
                ldr.add_to_sym_value(s, v)
                sub = ldr.sub_sym(sub)
            }
        }
    }
    for s in sehp.pdata {
        {
            let sect = ldr.sym_sect(s)
            if sect != nil {
                ldr.add_to_sym_value(s, sect.vaddr as int64)
            }
        }
    }
    for s in sehp.xdata {
        {
            let sect = ldr.sym_sect(s)
            if sect != nil {
                ldr.add_to_sym_value(s, sect.vaddr as int64)
            }
        }
    }
    if ctxt.target.build_mode == BUILD_MODE_SHARED {
        let s = ldr.lookup_or_create_sym("go:link.abihashbytes", 0)
        let sect = ldr.sym_sect(ldr.lookup_or_create_sym(".note.go.abihash", 0))
        ldr.set_sym_sect(s, sect)
        ldr.set_sym_value(s, (sect.vaddr + 16) as int64)
    }
    let mutable n = 1
    for sect in segtext.sections[1..] {
        if sect.name != ".text" {
            break
        }
        let symname = fmt::sprintf("runtime.text.%d", n)
        if ctxt.target.head_type != objabi::HAIX or ctxt.target.link_mode != LINK_EXTERNAL {
            ctxt.xdefine(symname, sym::STEXT, sect.vaddr as int64)
        }
        n += 1
    }
    ctxt.xdefine("runtime.rodata", sym::SRODATA, rodata.vaddr as int64)
    ctxt.xdefine("runtime.erodata", sym::SRODATA, (rodata.vaddr + rodata.length) as int64)
    ctxt.xdefine("runtime.types", sym::SRODATA, types.vaddr as int64)
    ctxt.xdefine("runtime.etypes", sym::SRODATA, (types.vaddr + types.length) as int64)
    let mutable s = ldr.lookup("runtime.gcdata", 0)
    ldr.set_attr_local(s, true)
    ctxt.xdefine("runtime.egcdata", sym::SRODATA, ldr.sym_addr(s) + ldr.sym_size(s))
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.egcdata", 0), ldr.sym_sect(s))
    s = ldr.lookup_or_create_sym("runtime.gcbss", 0)
    ldr.set_attr_local(s, true)
    ctxt.xdefine("runtime.egcbss", sym::SRODATA, ldr.sym_addr(s) + ldr.sym_size(s))
    ldr.set_sym_sect(ldr.lookup_or_create_sym("runtime.egcbss", 0), ldr.sym_sect(s))
    ctxt.xdefine("runtime.pclntab", sym::SRODATA, pclntab.vaddr as int64)
    ctxt.define_internal("runtime.pcheader", sym::SRODATA)
    ctxt.define_internal("runtime.funcnametab", sym::SRODATA)
    ctxt.define_internal("runtime.cutab", sym::SRODATA)
    ctxt.define_internal("runtime.filetab", sym::SRODATA)
    ctxt.define_internal("runtime.pctab", sym::SRODATA)
    ctxt.define_internal("runtime.functab", sym::SRODATA)
    ctxt.define_internal("go:func.*", sym::SRODATA)
    ctxt.xdefine("runtime.epclntab", sym::SRODATA, (pclntab.vaddr + pclntab.length) as int64)
    ctxt.xdefine("runtime.noptrdata", sym::SNOPTRDATA, noptr.vaddr as int64)
    ctxt.xdefine("runtime.enoptrdata", sym::SNOPTRDATAEND, (noptr.vaddr + noptr.length) as int64)
    ctxt.xdefine("runtime.bss", sym::SBSS, bss.vaddr as int64)
    ctxt.xdefine("runtime.ebss", sym::SBSS, (bss.vaddr + bss.length) as int64)
    ctxt.xdefine("runtime.data", sym::SDATA, data.vaddr as int64)
    ctxt.xdefine("runtime.edata", sym::SDATAEND, (data.vaddr + data.length) as int64)
    ctxt.xdefine("runtime.noptrbss", sym::SNOPTRBSS, noptrbss.vaddr as int64)
    ctxt.xdefine("runtime.enoptrbss", sym::SNOPTRBSS, (noptrbss.vaddr + noptrbss.length) as int64)
    s = ldr.lookup("runtime.gcmask.*", 0)
    ctxt.xdefine("runtime.gcmask.*", sym::SGCMASK, (noptrbss.vaddr + (ldr.sym_value(s) as uint64)) as int64)
    ctxt.xdefine("runtime.covctrs", sym::SCOVERAGE_COUNTER, (noptrbss.vaddr + cov_counter_data_start_off) as int64)
    ctxt.xdefine("runtime.ecovctrs", sym::SCOVERAGE_COUNTER, (noptrbss.vaddr + cov_counter_data_start_off + cov_counter_data_len) as int64)
    ctxt.xdefine("runtime.end", sym::SBSS, (segdata.vaddr + segdata.length) as int64)
    if fuzz_counters != nil {
        if *flag_asan {
            fuzz_counters.length = rnd(fuzz_counters.length as int64, 8) as uint64
        }
        ctxt.xdefine("runtime.__start___sancov_cntrs", sym::SLIBFUZZER_8_BIT_COUNTER, fuzz_counters.vaddr as int64)
        ctxt.xdefine("runtime.__stop___sancov_cntrs", sym::SLIBFUZZER_8_BIT_COUNTER, (fuzz_counters.vaddr + fuzz_counters.length) as int64)
        ctxt.xdefine("internal/fuzz._counters", sym::SLIBFUZZER_8_BIT_COUNTER, fuzz_counters.vaddr as int64)
        ctxt.xdefine("internal/fuzz._ecounters", sym::SLIBFUZZER_8_BIT_COUNTER, (fuzz_counters.vaddr + fuzz_counters.length) as int64)
    }
    if ctxt.target.is_solaris() {
        let etext = ldr.lookup("runtime.etext", 0)
        let edata = ldr.lookup("runtime.edata", 0)
        let end = ldr.lookup("runtime.end", 0)
        ldr.set_sym_extname(etext, "runtime.etext")
        ldr.set_sym_extname(edata, "runtime.edata")
        ldr.set_sym_extname(end, "runtime.end")
        ctxt.xdefine("_etext", ldr.sym_type(etext), ldr.sym_value(etext))
        ctxt.xdefine("_edata", ldr.sym_type(edata), ldr.sym_value(edata))
        ctxt.xdefine("_end", ldr.sym_type(end), ldr.sym_value(end))
        ldr.set_sym_sect(ldr.lookup("_etext", 0), ldr.sym_sect(etext))
        ldr.set_sym_sect(ldr.lookup("_edata", 0), ldr.sym_sect(edata))
        ldr.set_sym_sect(ldr.lookup("_end", 0), ldr.sym_sect(end))
    }
    if ctxt.target.is_ppc64() and ctxt.target.is_elf_inner() {
        let mutable toc_addr = (segdata.vaddr as int64) + 0x8000
        {
            let got_addr = ldr.sym_value(ctxt.arch_syms.got)
            if got_addr != 0 {
                toc_addr = got_addr + 0x8000
            }
        }
        for i in 0..<ctxt.arch_syms.dot_toc.length() {
            if i >= sym::SYM_VER_ABI_COUNT and i < sym::SYM_VER_STATIC {
                continue
            }
            {
                let toc = ldr.lookup(".TOC.", i)
                if toc != 0 {
                    ldr.set_sym_value(toc, toc_addr)
                }
            }
        }
    }
    return order
}

// Link.layout assigns file offsets and lengths to the segments in order.
// Returns the file size containing all the segments.
function (ctxt: &Link).layout(order: [&sym::Segment]) -> uint64 {
    let mutable prev: &sym::Segment = nil
    for seg in order {
        if prev == nil {
            seg.fileoff = headr as uint64
        } else {
            when ctxt.target.head_type is {
                objabi::HWINDOWS => {
                    seg.fileoff = prev.fileoff + (rnd(prev.filelen as int64, pefilealign) as uint64)
                }
                objabi::HPLAN9 => {
                    seg.fileoff = prev.fileoff + prev.filelen
                }
                _ => {
                    seg.fileoff = rnd((prev.fileoff + prev.filelen) as int64, *flag_round) as uint64
                    if seg.vaddr % ((*flag_round) as uint64) != seg.fileoff % ((*flag_round) as uint64) {
                        exitf("bad segment rounding (Vaddr=%#x Fileoff=%#x FlagRound=%#x)", seg.vaddr, seg.fileoff, *flag_round)
                    }
                }
            }
        }
        if seg != &segdata {
            seg.filelen = seg.length
        }
        prev = seg
    }
    return prev.fileoff + prev.filelen
}

// add a trampoline with symbol s (to be laid down after the current function)
export function (mutable ctxt: &Link).add_tramp(mutable s: &loader::SymbolBuilder, typ: sym::SymKind) {
    s.set_type(typ)
    s.set_reachable(true)
    s.set_on_list(true)
    ctxt.tramps = ctxt.tramps.appending(s.sym())
    if *flag_debug_tramp > 0 and ctxt.debugvlog > 0 {
        ctxt.logf("trampoline %s inserted\n", s.name())
    }
}

// compress_syms compresses syms and returns the contents of the
// compressed section. If the section would get larger, it returns nil.
function compress_syms(mutable ctxt: &Link, syms: [loader::Sym]) -> [byte] {
    let mutable ldr = ctxt.loader
    let mutable total: int64 = 0
    for sym in syms {
        total += ldr.sym_size(sym)
    }
    let mutable buf = bytes::Buffer {}
    if ctxt.target.is_elf {
        when ctxt.target.arch.ptr_size is {
            8 => {
                binary::write(&buf, ctxt.target.arch.byte_order, elf::Chdr64 { type: elf::COMPRESS_ZLIB as uint32, size: total as uint64, addralign: ctxt.target.arch.alignment as uint64 })
            }
            4 => {
                binary::write(&buf, ctxt.target.arch.byte_order, elf::Chdr32 { type: elf::COMPRESS_ZLIB as uint32, size: total as uint32, addralign: ctxt.target.arch.alignment as uint32 })
            }
            _ => {
                log::fatalf("can't compress header size:%d", ctxt.target.arch.ptr_size)
            }
        }
    } else {
        buf.write("ZLIB" as [byte])
        let size_bytes: [byte; 8] = ([byte; 8])::zero()
        binary::big_endian.put_uint64(size_bytes[..], total as uint64)
        buf.write(size_bytes[..])
    }
    let mutable relocbuf: [byte] = nil
    let (mutable z, err) = zlib::new_writer_level(&buf, zlib::BEST_SPEED)
    if err != nil {
        log::fatalf("NewWriterLevel failed: %s", err)
    }
    let mutable st = ctxt.make_reloc_sym_state()
    for s in syms {
        let mutable p = ldr.data(s)
        let mutable relocs = ldr.relocs(s)
        if relocs.count() != 0 {
            relocbuf = relocbuf[..<0].extend(p)
            p = relocbuf
            st.relocsym(s, p)
        }
        {
            let (_, err) = z.write(p)
            if err != nil {
                log::fatalf("compression failed: %s", err)
            }
        }
        {
            let mutable i = ldr.sym_size(s) - (p.length() as int64)
            while i > 0 {
                let mutable b = zeros[..]
                if i < b.length() as int64 {
                    b = b[..<i]
                }
                let (n, err) = z.write(b)
                if err != nil {
                    log::fatalf("compression failed: %s", err)
                }
                i -= n as int64
            }
        }
    }
    {
        let err = z.close()
        if err != nil {
            log::fatalf("compression failed: %s", err)
        }
    }
    if buf.len() as int64 >= total {
        return nil
    }
    return buf.bytes()
}

// write_uleb128_fixed_length writes out value v in LEB128 encoded
// format, ensuring that the space written takes up length bytes. When
// extra space is needed, we write initial bytes with just the
// continuation bit set. For example, if val is 1 and length is 3,
// we'll write 0x80 0x80 0x1 (first two bytes with zero val but
// continuation bit set). NB: this function adapted from a similar
// function in cmd/link/internal/wasm, they could be commoned up if
// needed.
function write_uleb128_fixed_length(mutable b: [byte], mutable v: uint64, length: integer) -> Error {
    {
        let mutable i = 0
        while i < length {
            let mutable c = (v & 0x7f) as uint8
            v >>= 7
            if i < length - 1 {
                c |= 0x80
            }
            b[i] = c
            i += 1
        }
    }
    if v != 0 {
        return fmt::errorf("writeUleb128FixedLength: length too small")
    }
    return nil
}
