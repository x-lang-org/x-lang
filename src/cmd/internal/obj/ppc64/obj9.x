// cmd/9l/noop.c, cmd/9l/pass.c, cmd/9l/span.c from Vita Nuova.
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2008 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2008 Lucent Technologies Inc. and others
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

// X 0.0.2 — src/cmd/internal/obj/ppc64/obj9.x
module ppc64

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys
import internal.abi
import internal.buildcfg
import log
import math
import math.bits
import strings

// Test if this value can encoded as a mask for
// li -1, rx; rlic rx,rx,sh,mb.
// Masks can also extend from the msb and wrap to
// the lsb too. That is, the valid masks are 32 bit strings
// of the form: 0..01..10..0 or 1..10..01..1 or 1...1
function is_ppc64_doubleword_rotate_mask(v64: int64) -> boolean {
    let v = v64 as uint64
    let vp = (v & -v) + v
    let vn = ~v
    let vpn = (vn & -vn) + vn
    return (v & vp == 0 or vn & vpn == 0) and v != 0
}

// Encode a doubleword rotate mask into mb (mask begin) and
// me (mask end, inclusive). Note, POWER ISA labels bits in
// big endian order.
function encode_ppc64_rldc_mask(mask: int64) -> (integer, integer) {
    let mutable mb: integer = 0
    let mutable me: integer = 0
    mb = bits::leading_zeros64(mask as uint64)
    me = 64 - bits::trailing_zeros64(mask as uint64)
    let mbn = bits::leading_zeros64(~(mask as uint64))
    let men = 64 - bits::trailing_zeros64(~(mask as uint64))
    if mb == 0 and me == 64 {
        (mb, me) = (men, mbn)
    }
    return (mb, me - 1)
}

// Is this a symbol which should never have a TOC prologue generated?
// These are special functions which should not have a TOC regeneration
// prologue.
function is_noto_cfunc(name: string) -> boolean {
    when {
        name == "runtime.duffzero" => {
            return true
        }
        name == "runtime.duffcopy" => {
            return true
        }
        strings::has_prefix(name, "runtime.elf_") => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Try converting FMOVD/FMOVS to XXSPLTIDP. If it is converted,
// return true.
function convert_fmo_vto_xxspltidp(mutable p: &obj::Prog) -> boolean {
    if p.from.type != obj::TYPE_FCONST or buildcfg::goppc64 < 10 {
        return false
    }
    let v = assert_as<float>(p.from.val)
    if v as float32 as float != v {
        return false
    }
    let ival = math::float32bits(v as float32) as int64
    let is_denorm = ival & 0x7F800000 == 0 and ival & 0x007FFFFF != 0
    if not is_denorm {
        p.as = AXXSPLTIDP
        p.from.type = obj::TYPE_CONST
        p.from.offset = ival
        p.to.reg = REG_VS0 + (p.to.reg & 31)
    }
    return not is_denorm
}

function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    p.from.class = 0
    p.to.class = 0
    let mutable c = Ctxt9 { ctxt: ctxt, newprog: newprog }
    when p.as is {
        ABR | ABL | obj::ARET | obj::ADUFFZERO | obj::ADUFFCOPY => {
            if p.to.sym != nil {
                p.to.type = obj::TYPE_BRANCH
            }
        }
    }
    when p.as is {
        AFMOVS => {
            if p.from.type == obj::TYPE_FCONST and not convert_fmo_vto_xxspltidp(p) {
                let f32 = assert_as<float>(p.from.val) as float32
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float32_sym(f32)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AFMOVD => {
            if p.from.type == obj::TYPE_FCONST {
                let f64 = assert_as<float>(p.from.val)
                if f64 != 0 and not convert_fmo_vto_xxspltidp(p) {
                    p.from.type = obj::TYPE_MEM
                    p.from.sym = ctxt.float64_sym(f64)
                    p.from.name = obj::NAME_EXTERN
                    p.from.offset = 0
                }
            }
        }
        AMOVW | AMOVWZ => {
            if p.from.type == obj::TYPE_CONST and p.from.offset != 0 and p.from.offset & 0xFFFF == 0 {
                p.as = AADDIS
                if p.from.offset >= 0x80000000 {
                    p.as = AORIS
                }
                p.reg = REG_R0
                p.from.offset >>= 16
            }
        }
        AMOVD => {
            if p.from.type != obj::TYPE_CONST or p.from.name != obj::NAME_NONE or p.from.reg != 0 {
                break
            }
            let is_s32 = p.from.offset as int32 as int64 == p.from.offset
            let is_u32 = p.from.offset as uint32 as uint64 == p.from.offset as uint64
            let is_s34 = pfx_enabled and (p.from.offset << 30) >> 30 == p.from.offset
            when {
                is_s32 and p.from.offset & 0xFFFF == 0 and p.from.offset != 0 => {
                    p.as = AADDIS
                    p.from.offset >>= 16
                    p.reg = REG_R0
                }
                is_u32 and p.from.offset & 0xFFFF == 0 and p.from.offset != 0 => {
                    p.as = AORIS
                    p.from.offset >>= 16
                    p.reg = REG_R0
                }
                is_s32 or is_u32 or is_s34 => {
                }
                _ => {
                    let val = p.from.offset
                    let shift = bits::trailing_zeros64(val as uint64)
                    let mask = (0xFFFF as int64) << shift
                    if val & mask == val or (val >> (shift + 16) == -1 and (val >> shift) << shift == val) {
                        let mutable q = obj::appendp(p, c.newprog)
                        q.as = ASLD
                        q.from.set_const(shift as int64)
                        q.to = p.to
                        p.from.offset >>= shift
                        p = q
                    } else if is_ppc64_doubleword_rotate_mask(val) {
                        let (mb, me) = encode_ppc64_rldc_mask(val)
                        let mutable q = obj::appendp(p, c.newprog)
                        q.as = ARLDC
                        q.add_rest_source_const(~(me as int64) & 0x3F)
                        q.add_rest_source_const(mb as int64)
                        q.from = p.to
                        q.to = p.to
                        p.from.offset = -1
                        p = q
                    } else {
                        p.from.type = obj::TYPE_MEM
                        p.from.sym = ctxt.int64_sym(p.from.offset)
                        p.from.name = obj::NAME_EXTERN
                        p.from.offset = 0
                    }
                }
            }
        }
    }
    when p.as is {
        ASUBC => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADDC
            }
        }
        ASUBCCC => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADDCCC
            }
        }
        ASUB => {
            if p.from.type != obj::TYPE_CONST {
                break
            }
            p.from.offset = -p.from.offset
            p.as = AADD
            {
                if p.from.type != obj::TYPE_CONST or p.from.offset == 0 or p.from.offset as int32 as int64 != p.from.offset {
                    break
                }
                if p.from.offset & 0xFFFF == 0 {
                    p.as = AADDIS
                    p.from.offset >>= 16
                } else if buildcfg::goppc64 >= 10 {
                    break
                } else if (p.from.offset < -0x8000 and p.from.offset as int32 as int64 == p.from.offset) or (p.from.offset > 0xFFFF and p.from.offset < 0x7FFF8000) {
                    let is = (p.from.offset >> 16) + ((p.from.offset >> 15) & 1)
                    let i = p.from.offset as int16 as int64
                    p.as = AADDIS
                    p.from.offset = is
                    let mutable q = obj::appendp(p, c.newprog)
                    q.as = AADD
                    q.from.set_const(i)
                    q.reg = p.to.reg
                    q.to = p.to
                    p = q
                }
            }
        }
        AADD => {
            if p.from.type != obj::TYPE_CONST or p.from.offset == 0 or p.from.offset as int32 as int64 != p.from.offset {
                break
            }
            if p.from.offset & 0xFFFF == 0 {
                p.as = AADDIS
                p.from.offset >>= 16
            } else if buildcfg::goppc64 >= 10 {
                break
            } else if (p.from.offset < -0x8000 and p.from.offset as int32 as int64 == p.from.offset) or (p.from.offset > 0xFFFF and p.from.offset < 0x7FFF8000) {
                let is = (p.from.offset >> 16) + ((p.from.offset >> 15) & 1)
                let i = p.from.offset as int16 as int64
                p.as = AADDIS
                p.from.offset = is
                let mutable q = obj::appendp(p, c.newprog)
                q.as = AADD
                q.from.set_const(i)
                q.reg = p.to.reg
                q.to = p.to
                p = q
            }
        }
        AOR => {
            if p.from.type == obj::TYPE_CONST and (p.from.offset as uint64) & 0xFFFFFFFF0000FFFF == 0 and p.from.offset != 0 {
                p.as = AORIS
                p.from.offset >>= 16
            }
        }
        AXOR => {
            if p.from.type == obj::TYPE_CONST and (p.from.offset as uint64) & 0xFFFFFFFF0000FFFF == 0 and p.from.offset != 0 {
                p.as = AXORIS
                p.from.offset >>= 16
            }
        }
        AANDCC => {
            if p.from.type == obj::TYPE_CONST and (p.from.offset as uint64) & 0xFFFFFFFF0000FFFF == 0 and p.from.offset != 0 {
                p.as = AANDISCC
                p.from.offset >>= 16
            }
        }
        AVSHASIGMAW | AVSHASIGMAD | AADDEX | AXXSLDWI | AXXPERMDI => {
            if p.rest_args.length() == 2 and p.reg == 0 and p.rest_args[0].addr.type == obj::TYPE_CONST and p.rest_args[1].addr.type == obj::TYPE_REG {
                p.reg = p.rest_args[1].addr.reg
                p.rest_args = p.rest_args[..<1]
            }
        }
    }
    if c.ctxt.headtype == objabi::HAIX {
        c.rewrite_to_use_toc(p)
    } else if c.ctxt.flag_dynlink {
        c.rewrite_to_use_got(p)
    }
}

// Rewrite p, if necessary, to access a symbol using its TOC anchor.
// This code is for AIX only.
function (mutable c: &Ctxt9).rewrite_to_use_toc(mutable p: &obj::Prog) {
    if p.as == obj::ATEXT or p.as == obj::AFUNCDATA or p.as == obj::ACALL or p.as == obj::ARET or p.as == obj::AJMP {
        return
    }
    if p.as == obj::ADUFFCOPY or p.as == obj::ADUFFZERO {
        if not c.ctxt.flag_dynlink {
            return
        }
        let mutable sym: &obj::LSym = nil
        if p.as == obj::ADUFFZERO {
            sym = c.ctxt.lookup("runtime.duffzero")
        } else {
            sym = c.ctxt.lookup("runtime.duffcopy")
        }
        let symtoc = c.ctxt.lookup_init("TOC." + sym.name, function(mutable s: &obj::LSym) {
            s.type = objabi::SDATA
            s.attribute.set(obj::ATTR_DUPLICATE_OK, true)
            s.attribute.set(obj::ATTR_STATIC, true)
            c.ctxt.data = c.ctxt.data.appending(s)
            s.write_addr(c.ctxt, 0, 8, sym, 0)
        })
        let offset = p.to.offset
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_TOCREF
        p.from.sym = symtoc
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R12
        p.to.name = obj::NAME_NONE
        p.to.offset = 0
        p.to.sym = nil
        let mutable p1 = obj::appendp(p, c.newprog)
        p1.as = AADD
        p1.from.type = obj::TYPE_CONST
        p1.from.offset = offset
        p1.to.type = obj::TYPE_REG
        p1.to.reg = REG_R12
        let mutable p2 = obj::appendp(p1, c.newprog)
        p2.as = AMOVD
        p2.from.type = obj::TYPE_REG
        p2.from.reg = REG_R12
        p2.to.type = obj::TYPE_REG
        p2.to.reg = REG_LR
        let mutable p3 = obj::appendp(p2, c.newprog)
        p3.as = obj::ACALL
        p3.to.type = obj::TYPE_REG
        p3.to.reg = REG_LR
    }
    let mutable source: &obj::Addr = nil
    if p.from.name == obj::NAME_EXTERN or p.from.name == obj::NAME_STATIC {
        if p.from.type == obj::TYPE_ADDR {
            if p.as == ADWORD {
                return
            }
            if p.as != AMOVD {
                c.ctxt.diag("do not know how to handle TYPE_ADDR in %v", p)
                return
            }
            if p.to.type != obj::TYPE_REG {
                c.ctxt.diag("do not know how to handle LEAQ-type insn to non-register in %v", p)
                return
            }
        } else if p.from.type != obj::TYPE_MEM {
            c.ctxt.diag("do not know how to handle %v without TYPE_MEM", p)
            return
        }
        source = &p.from
    } else if p.to.name == obj::NAME_EXTERN or p.to.name == obj::NAME_STATIC {
        if p.to.type != obj::TYPE_MEM {
            c.ctxt.diag("do not know how to handle %v without TYPE_MEM", p)
            return
        }
        if source != nil {
            c.ctxt.diag("cannot handle symbols on both sides in %v", p)
            return
        }
        source = &p.to
    } else {
        return
    }
    if source.sym == nil {
        c.ctxt.diag("do not know how to handle nil symbol in %v", p)
        return
    }
    if source.sym.type == objabi::STLSBSS {
        return
    }
    let symtoc = c.ctxt.lookup_init("TOC." + source.sym.name, function(mutable s: &obj::LSym) {
        s.type = objabi::SDATA
        s.attribute.set(obj::ATTR_DUPLICATE_OK, true)
        s.attribute.set(obj::ATTR_STATIC, true)
        c.ctxt.data = c.ctxt.data.appending(s)
        s.write_addr(c.ctxt, 0, 8, source.sym, 0)
    })
    if source.type == obj::TYPE_ADDR {
        p.from.type = obj::TYPE_MEM
        p.from.sym = symtoc
        p.from.name = obj::NAME_TOCREF
        if p.from.offset != 0 {
            let mutable q = obj::appendp(p, c.newprog)
            q.as = AADD
            q.from.type = obj::TYPE_CONST
            q.from.offset = p.from.offset
            p.from.offset = 0
            q.to = p.to
        }
        return
    }
    let mutable q = obj::appendp(p, c.newprog)
    q.as = AMOVD
    q.from.type = obj::TYPE_MEM
    q.from.sym = symtoc
    q.from.name = obj::NAME_TOCREF
    q.to.type = obj::TYPE_REG
    q.to.reg = REGTMP
    q = obj::appendp(q, c.newprog)
    q.as = p.as
    q.from = p.from
    q.to = p.to
    if p.from.name != obj::NAME_NONE {
        q.from.type = obj::TYPE_MEM
        q.from.reg = REGTMP
        q.from.name = obj::NAME_NONE
        q.from.sym = nil
    } else if p.to.name != obj::NAME_NONE {
        q.to.type = obj::TYPE_MEM
        q.to.reg = REGTMP
        q.to.name = obj::NAME_NONE
        q.to.sym = nil
    } else {
        c.ctxt.diag("unreachable case in rewriteToUseTOC with %v", p)
    }
    obj::nopout(p)
}

// Rewrite p, if necessary, to access global data via the global offset table.
function (mutable c: &Ctxt9).rewrite_to_use_got(mutable p: &obj::Prog) {
    if p.as == obj::ADUFFCOPY or p.as == obj::ADUFFZERO {
        let mutable sym: &obj::LSym = nil
        if p.as == obj::ADUFFZERO {
            sym = c.ctxt.lookup_abi("runtime.duffzero", obj::ABI_INTERNAL)
        } else {
            sym = c.ctxt.lookup_abi("runtime.duffcopy", obj::ABI_INTERNAL)
        }
        let offset = p.to.offset
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        p.from.sym = sym
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R12
        p.to.name = obj::NAME_NONE
        p.to.offset = 0
        p.to.sym = nil
        let mutable p1 = obj::appendp(p, c.newprog)
        p1.as = AADD
        p1.from.type = obj::TYPE_CONST
        p1.from.offset = offset
        p1.to.type = obj::TYPE_REG
        p1.to.reg = REG_R12
        let mutable p2 = obj::appendp(p1, c.newprog)
        p2.as = AMOVD
        p2.from.type = obj::TYPE_REG
        p2.from.reg = REG_R12
        p2.to.type = obj::TYPE_REG
        p2.to.reg = REG_LR
        let mutable p3 = obj::appendp(p2, c.newprog)
        p3.as = obj::ACALL
        p3.to.type = obj::TYPE_REG
        p3.to.reg = REG_LR
    }
    if p.from.type == obj::TYPE_ADDR and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.as != AMOVD {
            c.ctxt.diag("do not know how to handle TYPE_ADDR in %v with -dynlink", p)
        }
        if p.to.type != obj::TYPE_REG {
            c.ctxt.diag("do not know how to handle LEAQ-type insn to non-register in %v with -dynlink", p)
        }
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        if p.from.offset != 0 {
            let mutable q = obj::appendp(p, c.newprog)
            q.as = AADD
            q.from.type = obj::TYPE_CONST
            q.from.offset = p.from.offset
            q.to = p.to
            p.from.offset = 0
        }
    }
    if p.get_from3() != nil and p.get_from3().name == obj::NAME_EXTERN {
        c.ctxt.diag("don't know how to handle %v with -dynlink", p)
    }
    let mutable source: &obj::Addr = nil
    if p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.to.name == obj::NAME_EXTERN and not p.to.sym.attribute.local() {
            c.ctxt.diag("cannot handle NAME_EXTERN on both sides in %v with -dynlink", p)
        }
        source = &p.from
    } else if p.to.name == obj::NAME_EXTERN and not p.to.sym.attribute.local() {
        source = &p.to
    } else {
        return
    }
    if p.as == obj::ATEXT or p.as == obj::AFUNCDATA or p.as == obj::ACALL or p.as == obj::ARET or p.as == obj::AJMP {
        return
    }
    if source.sym.type == objabi::STLSBSS {
        return
    }
    if source.type != obj::TYPE_MEM {
        c.ctxt.diag("don't know how to handle %v with -dynlink", p)
    }
    let mutable p1 = obj::appendp(p, c.newprog)
    let mutable p2 = obj::appendp(p1, c.newprog)
    p1.as = AMOVD
    p1.from.type = obj::TYPE_MEM
    p1.from.sym = source.sym
    p1.from.name = obj::NAME_GOTREF
    p1.to.type = obj::TYPE_REG
    p1.to.reg = REGTMP
    p2.as = p.as
    p2.from = p.from
    p2.to = p.to
    if p.from.name == obj::NAME_EXTERN {
        p2.from.reg = REGTMP
        p2.from.name = obj::NAME_NONE
        p2.from.sym = nil
    } else if p.to.name == obj::NAME_EXTERN {
        p2.to.reg = REGTMP
        p2.to.name = obj::NAME_NONE
        p2.to.sym = nil
    } else {
        return
    }
    obj::nopout(p)
}

function preprocess(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if cursym.func().text == nil or cursym.func().text.link == nil {
        return
    }
    let mutable c = Ctxt9 { ctxt: ctxt, cursym: cursym, newprog: newprog }
    let mutable p = c.cursym.func().text
    let mutable textstksiz = p.to.offset
    if textstksiz == -8 {
        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
        textstksiz = 0
    }
    if textstksiz % 8 != 0 {
        c.ctxt.diag("frame size %d not a multiple of 8", textstksiz)
    }
    if p.from.sym.attribute.no_frame() {
        if textstksiz != 0 {
            c.ctxt.diag("NOFRAME functions must have a frame size of 0, not %d", textstksiz)
        }
    }
    c.cursym.func().args = assert_as<int32>(p.to.val)
    c.cursym.func().locals = textstksiz as int32
    let mutable q: &obj::Prog = nil
    let mutable q1: &obj::Prog = nil
    {
        let mutable p = c.cursym.func().text
        while p != nil {
            when p.as is {
                obj::ATEXT => {
                    q = p
                    p.mark |= LABEL | LEAF | SYNC
                    if p.link != nil {
                        p.link.mark |= LABEL
                    }
                }
                ANOR => {
                    q = p
                    if p.to.type == obj::TYPE_REG {
                        if p.to.reg == REGZERO {
                            p.mark |= LABEL | SYNC
                        }
                    }
                }
                ALWAR | ALBAR | ASTBCCC | ASTWCCC | AEIEIO | AICBI | AISYNC | ATLBIE | ATLBIEL | ASLBIA | ASLBIE | ASLBMFEE | ASLBMFEV | ASLBMTE | ADCBF | ADCBI | ADCBST | ADCBT | ADCBTST | ADCBZ | ASYNC | ATLBSYNC | APTESYNC | ALWSYNC | ATW | AWORD | ARFI | ARFCI | ARFID | AHRFID => {
                    q = p
                    p.mark |= LABEL | SYNC
                    p = p.link
                    continue
                }
                AMOVW | AMOVWZ | AMOVD => {
                    q = p
                    if p.from.reg >= REG_SPECIAL or p.to.reg >= REG_SPECIAL {
                        p.mark |= LABEL | SYNC
                    }
                    p = p.link
                    continue
                }
                AFABS | AFABSCC | AFADD | AFADDCC | AFCTIW | AFCTIWCC | AFCTIWZ | AFCTIWZCC | AFDIV | AFDIVCC | AFMADD | AFMADDCC | AFMOVD | AFMOVDU | AFMOVS | AFMOVSU | AFMSUB | AFMSUBCC | AFMUL | AFMULCC | AFNABS | AFNABSCC | AFNEG | AFNEGCC | AFNMADD | AFNMADDCC | AFNMSUB | AFNMSUBCC | AFRSP | AFRSPCC | AFSUB | AFSUBCC => {
                    q = p
                    p.mark |= FLOAT
                    p = p.link
                    continue
                }
                ABL | ABCL | obj::ADUFFZERO | obj::ADUFFCOPY => {
                    c.cursym.func().text.mark &= ~(LEAF as uint16)
                    {
                        p.mark |= BRANCH
                        q = p
                        q1 = p.to.target()
                        if q1 != nil {
                            if q1.mark & LEAF == 0 {
                                q1.mark |= LABEL
                            }
                        } else {
                            p.mark |= LABEL
                        }
                        q1 = p.link
                        if q1 != nil {
                            q1.mark |= LABEL
                        }
                        p = p.link
                        continue
                    }
                }
                ABC | ABEQ | ABGE | ABGT | ABLE | ABLT | ABNE | ABR | ABVC | ABVS => {
                    p.mark |= BRANCH
                    q = p
                    q1 = p.to.target()
                    if q1 != nil {
                        if q1.mark & LEAF == 0 {
                            q1.mark |= LABEL
                        }
                    } else {
                        p.mark |= LABEL
                    }
                    q1 = p.link
                    if q1 != nil {
                        q1.mark |= LABEL
                    }
                    p = p.link
                    continue
                }
                AFCMPO | AFCMPU => {
                    q = p
                    p.mark |= FCMP | FLOAT
                    p = p.link
                    continue
                }
                obj::ARET => {
                    q = p
                    if p.link != nil {
                        p.link.mark |= LABEL
                    }
                    p = p.link
                    continue
                }
                obj::ANOP => {
                    p = p.link
                    continue
                }
                _ => {
                    q = p
                    p = p.link
                    continue
                }
            }
            p = p.link
        }
    }
    let mutable autosize = 0 as int32
    {
        let mutable p = c.cursym.func().text
        while p != nil {
            let o = p.as
            when o is {
                obj::ATEXT => {
                    autosize = textstksiz as int32
                    if p.mark & LEAF != 0 and autosize == 0 {
                        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
                    }
                    if not p.from.sym.attribute.no_frame() {
                        autosize += c.ctxt.arch.arch.fixed_frame_size as int32
                    }
                    if p.mark & LEAF != 0 and autosize < abi::STACK_SMALL {
                        p.from.sym.attribute.set(obj::ATTR_NO_SPLIT, true)
                    }
                    p.to.offset = autosize as int64
                    q = p
                    if need_to_cpointer(c.ctxt) and not is_noto_cfunc(c.cursym.name) {
                        q = obj::appendp(q, c.newprog)
                        q.as = AWORD
                        q.pos = p.pos
                        q.from.type = obj::TYPE_CONST
                        q.from.offset = 0x3c4c0000
                        q = obj::appendp(q, c.newprog)
                        q.as = AWORD
                        q.pos = p.pos
                        q.from.type = obj::TYPE_CONST
                        q.from.offset = 0x38420000
                        c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRPOWER_PCREL, off: 0, siz: 8, sym: c.ctxt.lookup(".TOC.") })
                    }
                    if not c.cursym.func().text.from.sym.attribute.no_split() {
                        q = c.stacksplit(q, autosize)
                    }
                    if autosize != 0 {
                        let mutable prologue_end: &obj::Prog = nil
                        if autosize >= -BIG and autosize <= BIG {
                            q = obj::appendp(q, c.newprog)
                            q.as = AMOVD
                            q.pos = p.pos
                            q.from.type = obj::TYPE_REG
                            q.from.reg = REG_LR
                            q.to.type = obj::TYPE_REG
                            q.to.reg = REGTMP
                            prologue_end = q
                            q = obj::appendp(q, c.newprog)
                            q.as = AMOVDU
                            q.pos = p.pos
                            q.from.type = obj::TYPE_REG
                            q.from.reg = REGTMP
                            q.to.type = obj::TYPE_MEM
                            q.to.offset = (-autosize) as int64
                            q.to.reg = REGSP
                            q.spadj = autosize
                        } else {
                            q = obj::appendp(q, c.newprog)
                            q.as = AMOVD
                            q.pos = p.pos
                            q.from.type = obj::TYPE_REG
                            q.from.reg = REG_LR
                            q.to.type = obj::TYPE_REG
                            q.to.reg = REG_R29
                            q = obj::appendp(q, c.newprog)
                            q.as = AMOVD
                            q.pos = p.pos
                            q.from.type = obj::TYPE_CONST
                            q.from.offset = (-autosize) as int64
                            q.to.type = obj::TYPE_REG
                            q.to.reg = REGTMP
                            prologue_end = q
                            q = obj::appendp(q, c.newprog)
                            q.as = AMOVDU
                            q.pos = p.pos
                            q.from.type = obj::TYPE_REG
                            q.from.reg = REG_R29
                            q.to.type = obj::TYPE_MEM
                            q.to.reg = REGTMP
                            q.to.index = REGSP
                            q.spadj = autosize
                        }
                        prologue_end.pos = prologue_end.pos.with_xlogue(src::POS_PROLOGUE_END)
                    } else if c.cursym.func().text.mark & LEAF == 0 {
                        c.cursym.func().text.mark |= LEAF
                    }
                    if c.cursym.func().text.mark & LEAF != 0 {
                        c.cursym.attribute.set(obj::ATTR_LEAF, true)
                        break
                    }
                    if need_to_cpointer(c.ctxt) {
                        q = obj::appendp(q, c.newprog)
                        q.as = AMOVD
                        q.pos = p.pos
                        q.from.type = obj::TYPE_REG
                        q.from.reg = REG_R2
                        q.to.type = obj::TYPE_MEM
                        q.to.reg = REGSP
                        q.to.offset = 24
                    }
                }
                obj::ARET => {
                    if p.from.type == obj::TYPE_CONST {
                        c.ctxt.diag("using BECOME (%v) is not supported!", p)
                        break
                    }
                    let ret_target = p.to.sym
                    let mutable ret_reg = p.to.reg
                    let mutable finish = function(last: &obj::Prog) {
                    }
                    if ret_reg == obj::REG_NONE {
                        ret_reg = REG_LR
                    } else {
                        let mutable x = newprog()
                        *x = *p
                        p.as = AMOVD
                        p.from.type = obj::TYPE_REG
                        p.from.reg = ret_reg
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REG_CTR
                        ret_reg = REG_CTR
                        p.link = x
                        c.ctxt.start_unsafe_point(p, c.newprog)
                        finish = function(last: &obj::Prog) {
                            c.ctxt.end_unsafe_point(last, c.newprog, -1)
                        }
                        p = x
                    }
                    if c.cursym.func().text.mark & LEAF != 0 {
                        if autosize == 0 {
                            p.as = ABR
                            p.from = obj::Addr {}
                            if ret_target == nil {
                                p.to.type = obj::TYPE_REG
                                p.to.reg = ret_reg
                            } else {
                                p.to.type = obj::TYPE_BRANCH
                                p.to.sym = ret_target
                            }
                            p.mark |= BRANCH
                            finish(p)
                            break
                        }
                        p.as = AADD
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = autosize as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REGSP
                        p.spadj = -autosize
                        q = c.newprog()
                        q.as = ABR
                        q.pos = p.pos
                        if ret_target == nil {
                            q.to.type = obj::TYPE_REG
                            q.to.reg = ret_reg
                        } else {
                            q.to.type = obj::TYPE_BRANCH
                            q.to.sym = ret_target
                        }
                        q.mark |= BRANCH
                        q.spadj = +autosize
                        q.link = p.link
                        p.link = q
                        finish(q)
                        break
                    }
                    p.as = AMOVD
                    p.from.type = obj::TYPE_MEM
                    p.from.offset = 0
                    p.from.reg = REGSP
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REGTMP
                    q = c.newprog()
                    q.as = AMOVD
                    q.pos = p.pos
                    q.from.type = obj::TYPE_REG
                    q.from.reg = REGTMP
                    q.to.type = obj::TYPE_REG
                    q.to.reg = REG_LR
                    q.link = p.link
                    p.link = q
                    p = q
                    if false {
                        q = c.newprog()
                        q.as = AMOVD
                        q.pos = p.pos
                        q.from.type = obj::TYPE_MEM
                        q.from.offset = 0
                        q.from.reg = REGTMP
                        q.to.type = obj::TYPE_REG
                        q.to.reg = REGTMP
                        q.link = p.link
                        p.link = q
                        p = q
                    }
                    let mutable prev = p
                    if autosize != 0 {
                        q = c.newprog()
                        q.as = AADD
                        q.pos = p.pos
                        q.from.type = obj::TYPE_CONST
                        q.from.offset = autosize as int64
                        q.to.type = obj::TYPE_REG
                        q.to.reg = REGSP
                        q.spadj = -autosize
                        q.link = p.link
                        prev.link = q
                        prev = q
                    }
                    q1 = c.newprog()
                    q1.as = ABR
                    q1.pos = p.pos
                    if ret_target == nil {
                        q1.to.type = obj::TYPE_REG
                        q1.to.reg = ret_reg
                    } else {
                        q1.to.type = obj::TYPE_BRANCH
                        q1.to.sym = ret_target
                    }
                    q1.mark |= BRANCH
                    q1.spadj = +autosize
                    q1.link = q.link
                    prev.link = q1
                    finish(q1)
                }
                AADD => {
                    if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.from.type == obj::TYPE_CONST {
                        p.spadj = (-p.from.offset) as int32
                    }
                }
                AMOVDU => {
                    if p.to.type == obj::TYPE_MEM and p.to.reg == REGSP {
                        p.spadj = (-p.to.offset) as int32
                    }
                    if p.from.type == obj::TYPE_MEM and p.from.reg == REGSP {
                        p.spadj = (-p.from.offset) as int32
                    }
                }
                obj::AGETCALLERPC => {
                    if cursym.attribute.leaf() {
                        p.as = AMOVD
                        p.from.type = obj::TYPE_REG
                        p.from.reg = REG_LR
                    } else {
                        p.as = AMOVD
                        p.from.type = obj::TYPE_MEM
                        p.from.reg = REGSP
                    }
                }
            }
            if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.spadj == 0 and p.as != ACMPU {
                let f = c.cursym.func()
                if f.func_flag & abi::FUNC_FLAG_SP_WRITE == 0 {
                    c.cursym.func().func_flag |= abi::FUNC_FLAG_SP_WRITE
                    if ctxt.debugvlog or not ctxt.is_asm {
                        ctxt.logf("auto-SPWRITE: %s %v\n", c.cursym.name, p)
                        if not ctxt.is_asm {
                            ctxt.diag("invalid auto-SPWRITE in non-assembly")
                            ctxt.diag_flush()
                            log::fatalf("bad SPWRITE")
                        }
                    }
                }
            }
            p = p.link
        }
    }
}

// // instruction scheduling
// if(debug['Q'] == 0)
// return;
// curtext = nil;
// q = nil;	// p - 1
// q1 = firstp;	// top of block
// o = 0;		// count of instructions
// for(p = firstp; p != nil; p = p1) {
// p1 = p->link;
// o++;
// if(p->mark & NOSCHED){
// if(q1 != p){
// sched(q1, q);
// }
// for(; p != nil; p = p->link){
// if(!(p->mark & NOSCHED))
// break;
// q = p;
// }
// p1 = p;
// q1 = p;
// o = 0;
// continue;
// }
// if(p->mark & (LABEL|SYNC)) {
// if(q1 != p)
// sched(q1, q);
// q1 = p;
// o = 1;
// }
// if(p->mark & (BRANCH|SYNC)) {
// sched(q1, p);
// q1 = p1;
// o = 0;
// }
// if(o >= NSCHED) {
// sched(q1, p);
// q1 = p1;
// o = 0;
// }
// q = p;
// }
function (mutable c: &Ctxt9).stacksplit(mutable p: &obj::Prog, framesize: int32) -> &obj::Prog {
    if c.ctxt.flag_maymorestack != "" {
        if c.ctxt.flag_shared or c.ctxt.flag_dynlink {
            c.ctxt.diag("maymorestack with -shared or -dynlink is not supported")
        }
        p = c.cursym.func().spill_register_args(p, c.newprog)
        let frame_size = 8 + c.ctxt.arch.arch.fixed_frame_size
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_LR
        p.to.type = obj::TYPE_REG
        p.to.reg = REGTMP
        p = obj::appendp(p, c.newprog)
        p.as = AMOVDU
        p.from.type = obj::TYPE_REG
        p.from.reg = REGTMP
        p.to.type = obj::TYPE_MEM
        p.to.offset = -frame_size
        p.to.reg = REGSP
        p.spadj = frame_size as int32
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REGCTXT
        p.to.type = obj::TYPE_MEM
        p.to.offset = 8
        p.to.reg = REGSP
        p = obj::appendp(p, c.newprog)
        p.as = ABL
        p.to.type = obj::TYPE_BRANCH
        p.to.sym = c.ctxt.lookup_abi(c.ctxt.flag_maymorestack, c.cursym.attribute.abi())
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.offset = 8
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGCTXT
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.offset = 0
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGTMP
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REGTMP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_LR
        p = obj::appendp(p, c.newprog)
        p.as = AADD
        p.from.type = obj::TYPE_CONST
        p.from.offset = frame_size
        p.to.type = obj::TYPE_REG
        p.to.reg = REGSP
        p.spadj = -(frame_size as int32)
        p = c.cursym.func().unspill_register_args(p, c.newprog)
    }
    let start_pred = p
    p = obj::appendp(p, c.newprog)
    p.as = AMOVD
    p.from.type = obj::TYPE_MEM
    p.from.reg = REGG
    p.from.offset = 2 * (c.ctxt.arch.arch.ptr_size as int64)
    if c.cursym.attribute.c_func() {
        p.from.offset = 3 * (c.ctxt.arch.arch.ptr_size as int64)
    }
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R22
    p = c.ctxt.start_unsafe_point(p, c.newprog)
    let mutable q: &obj::Prog = nil
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, c.newprog)
        p.as = ACMPU
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R22
        p.to.type = obj::TYPE_REG
        p.to.reg = REGSP
    } else {
        let offset = (framesize as int64) - abi::STACK_SMALL
        if framesize > abi::STACK_BIG {
            if offset <= 0xffff {
                p = obj::appendp(p, c.newprog)
                p.as = ACMPU
                p.from.type = obj::TYPE_REG
                p.from.reg = REGSP
                p.to.type = obj::TYPE_CONST
                p.to.offset = offset
            } else {
                p = obj::appendp(p, c.newprog)
                p.as = AMOVD
                p.from.type = obj::TYPE_CONST
                p.from.offset = offset
                p.to.type = obj::TYPE_REG
                p.to.reg = REG_R23
                p = obj::appendp(p, c.newprog)
                p.as = ACMPU
                p.from.type = obj::TYPE_REG
                p.from.reg = REGSP
                p.to.type = obj::TYPE_REG
                p.to.reg = REG_R23
            }
            p = obj::appendp(p, c.newprog)
            q = p
            p.as = ABLT
            p.to.type = obj::TYPE_BRANCH
        }
        p = obj::appendp(p, c.newprog)
        p.as = AADD
        p.from.type = obj::TYPE_CONST
        p.from.offset = -offset
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R23
        p = obj::appendp(p, c.newprog)
        p.as = ACMPU
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R22
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R23
    }
    p = obj::appendp(p, c.newprog)
    let mutable q1 = p
    p.as = ABLT
    p.to.type = obj::TYPE_BRANCH
    p = obj::appendp(p, c.newprog)
    p.as = obj::ANOP
    if q != nil {
        q.to.set_target(p)
    }
    let spill = c.cursym.func().spill_register_args(p, c.newprog)
    p = obj::appendp(spill, c.newprog)
    p.as = AMOVD
    p.from.type = obj::TYPE_REG
    p.from.reg = REG_LR
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R5
    p = c.ctxt.emit_entry_stack_map(c.cursym, p, c.newprog)
    let mutable morestacksym: &obj::LSym = nil
    if c.cursym.attribute.c_func() {
        morestacksym = c.ctxt.lookup("runtime.morestackc")
    } else if not c.cursym.func().text.from.sym.attribute.need_ctxt() {
        morestacksym = c.ctxt.lookup("runtime.morestack_noctxt")
    } else {
        morestacksym = c.ctxt.lookup("runtime.morestack")
    }
    if need_to_cpointer(c.ctxt) {
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R2
        p.to.type = obj::TYPE_MEM
        p.to.reg = REGSP
        p.to.offset = 8
    }
    if c.ctxt.flag_dynlink {
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.sym = morestacksym
        p.from.name = obj::NAME_GOTREF
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R12
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R12
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_LR
        p = obj::appendp(p, c.newprog)
        p.as = obj::ACALL
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_LR
    } else {
        p = obj::appendp(p, c.newprog)
        p.as = ABL
        p.to.type = obj::TYPE_BRANCH
        p.to.sym = morestacksym
    }
    if need_to_cpointer(c.ctxt) {
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.reg = REGSP
        p.from.offset = 8
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R2
    }
    p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
    let unspill = c.cursym.func().unspill_register_args(p, c.newprog)
    p = obj::appendp(unspill, c.newprog)
    p.as = ABR
    p.to.type = obj::TYPE_BRANCH
    p.to.set_target(start_pred.link)
    p = obj::appendp(p, c.newprog)
    p.as = obj::ANOP
    q1.to.set_target(p)
    return p
}

// MMA accumulator to/from instructions are slightly ambiguous since
// the argument represents both source and destination, specified as
// an accumulator. It is treated as a unary destination to simplify
// the code generation in ppc64map.
let unary_dst: {obj::As: boolean} = { AXXSETACCZ: true, AXXMTACC: true, AXXMFACC: true }

export let linkppc64 = obj::LinkArch {
    arch: sys::arch_ppc64,
    init: buildop,
    preprocess: preprocess,
    assemble: span9,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: ppc64_dwarf_registers,
}

export let linkppc64le = obj::LinkArch {
    arch: sys::arch_ppc64_le,
    init: buildop,
    preprocess: preprocess,
    assemble: span9,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: ppc64_dwarf_registers,
}
