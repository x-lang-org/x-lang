// Derived from Inferno utils/5c/swt.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/5c/swt.c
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

// Translated from go1.27.5 src/cmd/internal/obj/arm/obj5.go
module arm

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import internal.abi
import internal.buildcfg
import log

let mutable progedit_tlsfallback: &obj::LSym = nil

function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    p.from.class = 0
    p.to.class = 0
    let mutable c = Ctxt5 { ctxt: ctxt, newprog: newprog }
    when p.as is {
        AB | ABL | obj::ADUFFZERO | obj::ADUFFCOPY => {
            if p.to.type == obj::TYPE_MEM and (p.to.name == obj::NAME_EXTERN or p.to.name == obj::NAME_STATIC) and p.to.sym != nil {
                p.to.type = obj::TYPE_BRANCH
            }
        }
    }
    when p.as is {
        AMRC => {
            if p.to.offset & 0xffff0fff == 0xee1d0f70 {
                if p.to.offset & 0xf000 != 0 {
                    ctxt.diag("%v: TLS MRC instruction must write to R0 as it might get translated into a BL instruction", p.line())
                }
                if buildcfg::goarm.version < 7 {
                    if progedit_tlsfallback == nil {
                        progedit_tlsfallback = ctxt.lookup("runtime.read_tls_fallback")
                    }
                    p.as = AMOVW
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGLINK
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REGTMP
                    p = obj::appendp(p, newprog)
                    p.as = ABL
                    p.to.type = obj::TYPE_BRANCH
                    p.to.sym = progedit_tlsfallback
                    p.to.offset = 0
                    p = obj::appendp(p, newprog)
                    p.as = AMOVW
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGTMP
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REGLINK
                    break
                }
            }
            p.as = AWORD
        }
    }
    when p.as is {
        AMOVF => {
            if p.from.type == obj::TYPE_FCONST and c.chipfloat5(assert_as<float>(p.from.val)) < 0 and (c.chipzero5(assert_as<float>(p.from.val)) < 0 or p.scond & C_SCOND != C_SCOND_NONE) {
                let f32 = assert_as<float>(p.from.val) as float32
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float32_sym(f32)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AMOVD => {
            if p.from.type == obj::TYPE_FCONST and c.chipfloat5(assert_as<float>(p.from.val)) < 0 and (c.chipzero5(assert_as<float>(p.from.val)) < 0 or p.scond & C_SCOND != C_SCOND_NONE) {
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float64_sym(assert_as<float>(p.from.val))
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
    }
    if ctxt.flag_dynlink {
        c.rewrite_to_use_got(p)
    }
}

// Rewrite p, if necessary, to access global data via the global offset table.
function (mutable c: &Ctxt5).rewrite_to_use_got(mutable p: &obj::Prog) {
    if p.as == obj::ADUFFCOPY or p.as == obj::ADUFFZERO {
        let mutable sym: &obj::LSym = nil
        if p.as == obj::ADUFFZERO {
            sym = c.ctxt.lookup("runtime.duffzero")
        } else {
            sym = c.ctxt.lookup("runtime.duffcopy")
        }
        let offset = p.to.offset
        p.as = AMOVW
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        p.from.sym = sym
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R9
        p.to.name = obj::NAME_NONE
        p.to.offset = 0
        p.to.sym = nil
        let mutable p1 = obj::appendp(p, c.newprog)
        p1.as = AADD
        p1.from.type = obj::TYPE_CONST
        p1.from.offset = offset
        p1.to.type = obj::TYPE_REG
        p1.to.reg = REG_R9
        let mutable p2 = obj::appendp(p1, c.newprog)
        p2.as = obj::ACALL
        p2.to.type = obj::TYPE_MEM
        p2.to.reg = REG_R9
        return
    }
    if p.from.type == obj::TYPE_ADDR and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.as != AMOVW {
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
    p1.as = AMOVW
    p1.from.type = obj::TYPE_MEM
    p1.from.sym = source.sym
    p1.from.name = obj::NAME_GOTREF
    p1.to.type = obj::TYPE_REG
    p1.to.reg = REG_R9
    p2.as = p.as
    p2.from = p.from
    p2.to = p.to
    if p.from.name == obj::NAME_EXTERN {
        p2.from.reg = REG_R9
        p2.from.name = obj::NAME_NONE
        p2.from.sym = nil
    } else if p.to.name == obj::NAME_EXTERN {
        p2.to.reg = REG_R9
        p2.to.name = obj::NAME_NONE
        p2.to.sym = nil
    } else {
        return
    }
    obj::nopout(p)
}

export const FOLL = 1 << 0

export const LABEL = 1 << 1

export const LEAF = 1 << 2

function preprocess(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    let mutable autosize = 0 as int32
    if cursym.func().text == nil or cursym.func().text.link == nil {
        return
    }
    let mutable c = Ctxt5 { ctxt: ctxt, cursym: cursym, newprog: newprog }
    let mutable p = c.cursym.func().text
    let mutable autoffset = p.to.offset as int32
    if autoffset == -4 {
        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
        autoffset = 0
    }
    if autoffset < 0 or autoffset % 4 != 0 {
        c.ctxt.diag("frame size %d not 0 or a positive multiple of 4", autoffset)
    }
    if p.from.sym.attribute.no_frame() {
        if autoffset != 0 {
            c.ctxt.diag("NOFRAME functions must have a frame size of 0, not %d", autoffset)
        }
    }
    cursym.func().locals = autoffset
    cursym.func().args = assert_as<int32>(p.to.val)
    {
        let mutable p = cursym.func().text
        while p != nil {
            when p.as is {
                obj::ATEXT => {
                    p.mark |= LEAF
                }
                ADIV | ADIVU | AMOD | AMODU => {
                    cursym.func().text.mark &= ~(LEAF as uint16)
                }
                ABL | ABX | obj::ADUFFZERO | obj::ADUFFCOPY => {
                    cursym.func().text.mark &= ~(LEAF as uint16)
                }
            }
            p = p.link
        }
    }
    let mutable q2: &obj::Prog = nil
    {
        let mutable p = cursym.func().text
        while p != nil {
            let o = p.as
            when o is {
                obj::ATEXT => {
                    autosize = autoffset
                    if p.mark & LEAF != 0 and autosize == 0 {
                        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
                    }
                    if not p.from.sym.attribute.no_frame() {
                        autosize += 4
                    }
                    if autosize == 0 and cursym.func().text.mark & LEAF == 0 {
                        if ctxt.debugvlog {
                            ctxt.logf("save suppressed in: %s\n", cursym.name)
                        }
                        cursym.func().text.mark |= LEAF
                    }
                    p.to.offset = (autosize as int64) - 4
                    if cursym.func().text.mark & LEAF != 0 {
                        cursym.attribute.set(obj::ATTR_LEAF, true)
                        if p.from.sym.attribute.no_frame() {
                            break
                        }
                    }
                    if not p.from.sym.attribute.no_split() {
                        p = c.stacksplit(p, autosize)
                    }
                    p = obj::appendp(p, c.newprog)
                    p.as = AMOVW
                    p.scond |= C_WBIT
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGLINK
                    p.to.type = obj::TYPE_MEM
                    p.to.offset = (-autosize) as int64
                    p.to.reg = REGSP
                    p.spadj = autosize
                }
                obj::ARET => {
                    nocache(p)
                    let ret_sym = p.to.sym
                    let mutable ret_reg = p.to.reg
                    if ret_reg == obj::REG_NONE {
                        ret_reg = REGLINK
                    }
                    p.to.sym = nil
                    p.to.name = obj::NAME_NONE
                    p.to.reg = obj::REG_NONE
                    if cursym.func().text.mark & LEAF != 0 {
                        if autosize == 0 {
                            p.as = AB
                            p.from = obj::Addr {}
                            if ret_sym != nil {
                                p.to.type = obj::TYPE_BRANCH
                                p.to.name = obj::NAME_EXTERN
                                p.to.sym = ret_sym
                            } else {
                                p.to.type = obj::TYPE_MEM
                                p.to.offset = 0
                                p.to.reg = ret_reg
                            }
                            break
                        }
                    }
                    p.as = AMOVW
                    p.scond |= C_PBIT
                    p.from.type = obj::TYPE_MEM
                    p.from.offset = autosize as int64
                    p.from.reg = REGSP
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REGPC
                    if ret_sym != nil or ret_reg != REGLINK {
                        p.to.reg = REGLINK
                        p.spadj = -autosize
                        q2 = obj::appendp(p, newprog)
                        q2.as = AB
                        q2.spadj = +autosize
                        if ret_sym != nil {
                            q2.to.type = obj::TYPE_BRANCH
                            q2.to.sym = ret_sym
                        } else {
                            q2.to.type = obj::TYPE_MEM
                            q2.to.reg = ret_reg
                        }
                        p = q2
                    }
                }
                AADD => {
                    if p.from.type == obj::TYPE_CONST and p.from.reg == 0 and p.to.type == obj::TYPE_REG and p.to.reg == REGSP {
                        p.spadj = (-p.from.offset) as int32
                    }
                }
                ASUB => {
                    if p.from.type == obj::TYPE_CONST and p.from.reg == 0 and p.to.type == obj::TYPE_REG and p.to.reg == REGSP {
                        p.spadj = p.from.offset as int32
                    }
                }
                ADIV | ADIVU | AMOD | AMODU => {
                    if cursym.func().text.from.sym.attribute.no_split() {
                        ctxt.diag("cannot divide in NOSPLIT function")
                    }
                    const DEBUGDIVMOD = false
                    if DEBUGDIVMOD {
                        break
                    }
                    if p.from.type != obj::TYPE_REG {
                        break
                    }
                    if p.to.type != obj::TYPE_REG {
                        break
                    }
                    let q1 = *p
                    if q1.reg == REGTMP or (q1.reg == 0 and q1.to.reg == REGTMP) {
                        ctxt.diag("div already using REGTMP: %v", p)
                    }
                    p.as = AMOVW
                    p.pos = q1.pos
                    p.from.type = obj::TYPE_MEM
                    p.from.reg = REGG
                    p.from.offset = 6 * 4
                    p.reg = 0
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REGTMP
                    p = obj::appendp(p, newprog)
                    p.as = AMOVW
                    p.pos = q1.pos
                    p.from.type = obj::TYPE_REG
                    p.from.reg = q1.from.reg
                    p.to.type = obj::TYPE_MEM
                    p.to.reg = REGTMP
                    p.to.offset = 7 * 4
                    p = obj::appendp(p, newprog)
                    p.as = AMOVW
                    p.pos = q1.pos
                    p.from.type = obj::TYPE_REG
                    p.from.reg = q1.reg
                    if q1.reg == 0 {
                        p.from.reg = q1.to.reg
                    }
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REG_R8
                    p.to.offset = 0
                    p = obj::appendp(p, newprog)
                    p.as = ABL
                    p.pos = q1.pos
                    p.to.type = obj::TYPE_BRANCH
                    when o is {
                        ADIV => {
                            p.to.sym = symdiv
                        }
                        ADIVU => {
                            p.to.sym = symdivu
                        }
                        AMOD => {
                            p.to.sym = symmod
                        }
                        AMODU => {
                            p.to.sym = symmodu
                        }
                    }
                    p = obj::appendp(p, newprog)
                    p.as = AMOVW
                    p.pos = q1.pos
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGTMP
                    p.from.offset = 0
                    p.to.type = obj::TYPE_REG
                    p.to.reg = q1.to.reg
                }
                AMOVW => {
                    if p.scond & C_WBIT != 0 and p.to.type == obj::TYPE_MEM and p.to.reg == REGSP {
                        p.spadj = (-p.to.offset) as int32
                    }
                    if p.scond & C_PBIT != 0 and p.from.type == obj::TYPE_MEM and p.from.reg == REGSP and p.to.reg != REGPC {
                        p.spadj = (-p.from.offset) as int32
                    }
                    if p.from.type == obj::TYPE_ADDR and p.from.reg == REGSP and p.to.type == obj::TYPE_REG and p.to.reg == REGSP {
                        p.spadj = (-p.from.offset) as int32
                    }
                }
                obj::AGETCALLERPC => {
                    if cursym.attribute.leaf() {
                        p.as = AMOVW
                        p.from.type = obj::TYPE_REG
                        p.from.reg = REGLINK
                    } else {
                        p.as = AMOVW
                        p.from.type = obj::TYPE_MEM
                        p.from.reg = REGSP
                    }
                }
            }
            if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.spadj == 0 {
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

function (mutable c: &Ctxt5).stacksplit(mutable p: &obj::Prog, framesize: int32) -> &obj::Prog {
    if c.ctxt.flag_maymorestack != "" {
        // Save LR and make room for REGCTXT.
        const FRAME_SIZE = 8
        p = obj::appendp(p, c.newprog)
        p.as = AMOVW
        p.scond |= C_WBIT
        p.from.type = obj::TYPE_REG
        p.from.reg = REGLINK
        p.to.type = obj::TYPE_MEM
        p.to.offset = -FRAME_SIZE
        p.to.reg = REGSP
        p.spadj = FRAME_SIZE
        p = obj::appendp(p, c.newprog)
        p.as = AMOVW
        p.from.type = obj::TYPE_REG
        p.from.reg = REGCTXT
        p.to.type = obj::TYPE_MEM
        p.to.offset = 4
        p.to.reg = REGSP
        p = obj::appendp(p, c.newprog)
        p.as = obj::ACALL
        p.to.type = obj::TYPE_BRANCH
        p.to.sym = c.ctxt.lookup_abi(c.ctxt.flag_maymorestack, c.cursym.attribute.abi())
        p = obj::appendp(p, c.newprog)
        p.as = AMOVW
        p.from.type = obj::TYPE_MEM
        p.from.offset = 4
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGCTXT
        p.as = AMOVW
        p.scond |= C_PBIT
        p.from.type = obj::TYPE_MEM
        p.from.offset = FRAME_SIZE
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGLINK
        p.spadj = -FRAME_SIZE
    }
    let start_pred = p
    p = obj::appendp(p, c.newprog)
    p.as = AMOVW
    p.from.type = obj::TYPE_MEM
    p.from.reg = REGG
    p.from.offset = 2 * (c.ctxt.arch.arch.ptr_size as int64)
    if c.cursym.attribute.c_func() {
        p.from.offset = 3 * (c.ctxt.arch.arch.ptr_size as int64)
    }
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R1
    p = c.ctxt.start_unsafe_point(p, c.newprog)
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, c.newprog)
        p.as = ACMP
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R1
        p.reg = REGSP
    } else if framesize <= abi::STACK_BIG {
        p = obj::appendp(p, c.newprog)
        p.as = AMOVW
        p.from.type = obj::TYPE_ADDR
        p.from.reg = REGSP
        p.from.offset = -((framesize as int64) - abi::STACK_SMALL)
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R2
        p = obj::appendp(p, c.newprog)
        p.as = ACMP
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R1
        p.reg = REG_R2
    } else {
        p = obj::appendp(p, c.newprog)
        p.as = ASUB
        p.scond = C_SBIT
        p.from.type = obj::TYPE_CONST
        p.from.offset = (framesize as int64) - abi::STACK_SMALL
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R2
        p = obj::appendp(p, c.newprog)
        p.as = ACMP
        p.scond = C_SCOND_HS
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R1
        p.reg = REG_R2
    }
    let mutable bls = obj::appendp(p, c.newprog)
    bls.as = ABLS
    bls.to.type = obj::TYPE_BRANCH
    let end = c.ctxt.end_unsafe_point(bls, c.newprog, -1)
    let mutable last: &obj::Prog = nil
    {
        last = c.cursym.func().text
        while last.link != nil {
            last = last.link
        }
    }
    let mutable spfix = obj::appendp(last, c.newprog)
    spfix.as = obj::ANOP
    spfix.spadj = -framesize
    let mutable pcdata = c.ctxt.emit_entry_stack_map(c.cursym, spfix, c.newprog)
    pcdata = c.ctxt.start_unsafe_point(pcdata, c.newprog)
    let mutable movw = obj::appendp(pcdata, c.newprog)
    movw.as = AMOVW
    movw.from.type = obj::TYPE_REG
    movw.from.reg = REGLINK
    movw.to.type = obj::TYPE_REG
    movw.to.reg = REG_R3
    bls.to.set_target(movw)
    let mutable call = obj::appendp(movw, c.newprog)
    call.as = obj::ACALL
    call.to.type = obj::TYPE_BRANCH
    let mutable morestack = "runtime.morestack"
    when {
        c.cursym.attribute.c_func() => {
            morestack = "runtime.morestackc"
        }
        not c.cursym.func().text.from.sym.attribute.need_ctxt() => {
            morestack = "runtime.morestack_noctxt"
        }
    }
    call.to.sym = c.ctxt.lookup(morestack)
    pcdata = c.ctxt.end_unsafe_point(call, c.newprog, -1)
    let mutable b = obj::appendp(pcdata, c.newprog)
    b.as = obj::AJMP
    b.to.type = obj::TYPE_BRANCH
    b.to.set_target(start_pred.link)
    b.spadj = +framesize
    return end
}

let unary_dst = { ASWI: true, AWORD: true }

export let linkarm = obj::LinkArch {
    arch: sys::arch_arm,
    init: buildop,
    preprocess: preprocess,
    assemble: span5,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: armdwarf_registers,
}
