// Based on cmd/internal/obj/ppc64/obj9.go.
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

// X 0.0.1 — src/cmd/internal/obj/s390x/objz.x
module s390x

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import internal.abi
import log
import math

function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    p.from.class = 0
    p.to.class = 0
    let mutable c = Ctxtz { ctxt: ctxt, newprog: newprog }
    when p.as is {
        ABR | ABL | obj::ARET | obj::ADUFFZERO | obj::ADUFFCOPY => {
            if p.to.sym != nil {
                p.to.type = obj::TYPE_BRANCH
            }
        }
    }
    when p.as is {
        AFMOVS => {
            if p.from.type == obj::TYPE_FCONST {
                let f32 = assert_as<float>(p.from.val) as float32
                if math::float32bits(f32) == 0 {
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float32_sym(f32)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AFMOVD => {
            if p.from.type == obj::TYPE_FCONST {
                let f64 = assert_as<float>(p.from.val)
                if math::float64bits(f64) == 0 {
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float64_sym(f64)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AMOVD => {
            if p.from.type == obj::TYPE_CONST {
                let val = p.from.offset
                if val as int32 as int64 != val and val as uint32 as int64 != val and ((val as uint64) & (0xffffffff << 32)) as int64 != val {
                    p.from.type = obj::TYPE_MEM
                    p.from.sym = ctxt.int64_sym(p.from.offset)
                    p.from.name = obj::NAME_EXTERN
                    p.from.offset = 0
                }
            }
        }
    }
    when p.as is {
        ASUBC => {
            if p.from.type == obj::TYPE_CONST and isint32(-p.from.offset) {
                p.from.offset = -p.from.offset
                p.as = AADDC
            }
        }
        ASUB => {
            if p.from.type == obj::TYPE_CONST and isint32(-p.from.offset) {
                p.from.offset = -p.from.offset
                p.as = AADD
            }
        }
    }
    if c.ctxt.flag_dynlink {
        c.rewrite_to_use_got(p)
    }
}

// Rewrite p, if necessary, to access global data via the global offset table.
function (mutable c: &Ctxtz).rewrite_to_use_got(mutable p: &obj::Prog) {
    if p.as == AEXRL {
        return
    }
    if p.from.type == obj::TYPE_ADDR and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.to.type != obj::TYPE_REG or p.as != AMOVD {
            c.ctxt.diag("do not know how to handle LEA-type insn to non-register in %v with -dynlink", p)
        }
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        let mutable q = p
        if p.from.offset != 0 {
            let target = p.to.reg
            if target == REG_R0 {
                p.to.reg = REGTMP2
            }
            q = obj::appendp(q, c.newprog)
            q.as = AMOVD
            q.from.type = obj::TYPE_ADDR
            q.from.offset = p.from.offset
            q.from.reg = p.to.reg
            q.to.type = obj::TYPE_REG
            q.to.reg = target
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
    p1.to.reg = REGTMP2
    p2.as = p.as
    p2.from = p.from
    p2.to = p.to
    if p.from.name == obj::NAME_EXTERN {
        p2.from.reg = REGTMP2
        p2.from.name = obj::NAME_NONE
        p2.from.sym = nil
    } else if p.to.name == obj::NAME_EXTERN {
        p2.to.reg = REGTMP2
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
    let mutable c = Ctxtz { ctxt: ctxt, cursym: cursym, newprog: newprog }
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
    {
        let mutable p = c.cursym.func().text
        while p != nil {
            when p.as is {
                obj::ATEXT => {
                    q = p
                    p.mark |= LEAF
                }
                ABL | ABCL => {
                    q = p
                    c.cursym.func().text.mark &= ~(LEAF as uint16)
                    {
                        q = p
                        p.mark |= BRANCH
                    }
                }
                ABC | ABRC | ABEQ | ABGE | ABGT | ABLE | ABLT | ABLEU | ABLTU | ABNE | ABR | ABVC | ABVS | ACRJ | ACGRJ | ACLRJ | ACLGRJ | ACIJ | ACGIJ | ACLIJ | ACLGIJ | ACMPBEQ | ACMPBGE | ACMPBGT | ACMPBLE | ACMPBLT | ACMPBNE | ACMPUBEQ | ACMPUBGE | ACMPUBGT | ACMPUBLE | ACMPUBLT | ACMPUBNE => {
                    q = p
                    p.mark |= BRANCH
                }
                _ => {
                    q = p
                }
            }
            p = p.link
        }
    }
    let mutable autosize = 0 as int32
    let mutable p_last: &obj::Prog = nil
    let mutable p_pre: &obj::Prog = nil
    let mutable p_preempt: &obj::Prog = nil
    let mutable p_check: &obj::Prog = nil
    let mutable was_split = false
    {
        let mutable p = c.cursym.func().text
        while p != nil {
            p_last = p
            when p.as is {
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
                    let mutable q = p
                    if not p.from.sym.attribute.no_split() {
                        (p, p_preempt, p_check) = c.stacksplit_pre(p, autosize)
                        p_pre = p
                        p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
                        was_split = true
                    }
                    if autosize != 0 {
                        q = c.ctxt.start_unsafe_point(p, c.newprog)
                        q = obj::appendp(q, c.newprog)
                        q.as = AMOVD
                        q.from.type = obj::TYPE_REG
                        q.from.reg = REG_LR
                        q.to.type = obj::TYPE_MEM
                        q.to.reg = REGSP
                        q.to.offset = (-autosize) as int64
                        q = obj::appendp(q, c.newprog)
                        q.as = AMOVD
                        q.from.type = obj::TYPE_ADDR
                        q.from.offset = (-autosize) as int64
                        q.from.reg = REGSP
                        q.to.type = obj::TYPE_REG
                        q.to.reg = REGSP
                        q.spadj = autosize
                        q = c.ctxt.end_unsafe_point(q, c.newprog, -1)
                        q = obj::appendp(q, c.newprog)
                        q.as = AMOVD
                        q.from.type = obj::TYPE_REG
                        q.from.reg = REG_LR
                        q.to.type = obj::TYPE_MEM
                        q.to.reg = REGSP
                        q.to.offset = 0
                    } else if c.cursym.func().text.mark & LEAF == 0 {
                        c.cursym.func().text.mark |= LEAF
                    }
                    if c.cursym.func().text.mark & LEAF != 0 {
                        c.cursym.attribute.set(obj::ATTR_LEAF, true)
                        break
                    }
                }
                obj::ARET => {
                    let ret_target = p.to.sym
                    let mutable ret_reg = p.to.reg
                    if ret_reg == obj::REG_NONE {
                        ret_reg = REG_LR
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
                            break
                        }
                        p.as = AADD
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = autosize as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REGSP
                        p.spadj = -autosize
                        q = obj::appendp(p, c.newprog)
                        q.as = ABR
                        q.from = obj::Addr {}
                        if ret_target == nil {
                            q.to.type = obj::TYPE_REG
                            q.to.reg = ret_reg
                        } else {
                            q.to.type = obj::TYPE_BRANCH
                            q.to.sym = ret_target
                        }
                        q.mark |= BRANCH
                        q.spadj = autosize
                        break
                    }
                    p.as = AMOVD
                    p.from.type = obj::TYPE_MEM
                    p.from.reg = REGSP
                    p.from.offset = 0
                    p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
                    q = p
                    if autosize != 0 {
                        q = obj::appendp(q, c.newprog)
                        q.as = AADD
                        q.from.type = obj::TYPE_CONST
                        q.from.offset = autosize as int64
                        q.to.type = obj::TYPE_REG
                        q.to.reg = REGSP
                        q.spadj = -autosize
                    }
                    q = obj::appendp(q, c.newprog)
                    q.as = ABR
                    q.from = obj::Addr {}
                    if ret_target == nil {
                        q.to.type = obj::TYPE_REG
                        q.to.reg = ret_reg
                    } else {
                        q.to.type = obj::TYPE_BRANCH
                        q.to.sym = ret_target
                    }
                    q.mark |= BRANCH
                    q.spadj = autosize
                }
                AADD => {
                    if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.from.type == obj::TYPE_CONST {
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
            if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.spadj == 0 {
                let f = c.cursym.func()
                if f.func_flag & abi::FUNC_FLAG_SP_WRITE == 0 {
                    c.cursym.func().func_flag |= abi::FUNC_FLAG_SP_WRITE
                    if ctxt.debugvlog or not ctxt.is_asm {
                        ctxt.logf("auto-SPWRITE: %s\n", c.cursym.name)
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
    if was_split {
        c.stacksplit_post(p_last, p_pre, p_preempt, p_check, autosize)
    }
}

// Ctxtz.stacksplit_pre generates the function stack check prologue following
// Prog p (which should be the TEXT Prog). It returns one or two
// branch Progs that must be patched to jump to the morestack epilogue,
// and the Prog that starts the morestack check.
function (mutable c: &Ctxtz).stacksplit_pre(mutable p: &obj::Prog, framesize: int32) -> (&obj::Prog, &obj::Prog, &obj::Prog) {
    let mutable p_preempt: &obj::Prog = nil
    let mutable p_check: &obj::Prog = nil
    if c.ctxt.flag_maymorestack != "" {
        // Save LR and REGCTXT
        const FRAME_SIZE = 16
        p = c.ctxt.start_unsafe_point(p, c.newprog)
        p = c.cursym.func().spill_register_args(p, c.newprog)
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
        p.to = obj::Addr { type: obj::TYPE_MEM, reg: REGSP, offset: -FRAME_SIZE }
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from = obj::Addr { type: obj::TYPE_ADDR, offset: -FRAME_SIZE, reg: REGSP }
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REGSP }
        p.spadj = FRAME_SIZE
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from = obj::Addr { type: obj::TYPE_REG, reg: REGCTXT }
        p.to = obj::Addr { type: obj::TYPE_MEM, reg: REGSP, offset: 8 }
        p = obj::appendp(p, c.newprog)
        p.as = ABL
        let sym = c.ctxt.lookup_abi(c.ctxt.flag_maymorestack, c.cursym.attribute.abi())
        p.to = obj::Addr { type: obj::TYPE_BRANCH, sym: sym }
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from = obj::Addr { type: obj::TYPE_MEM, reg: REGSP, offset: 8 }
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REGCTXT }
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from = obj::Addr { type: obj::TYPE_MEM, reg: REGSP, offset: 0 }
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from = obj::Addr { type: obj::TYPE_CONST, reg: REGSP, offset: FRAME_SIZE }
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REGSP }
        p.spadj = -FRAME_SIZE
        p = c.cursym.func().unspill_register_args(p, c.newprog)
        p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
    }
    p = obj::appendp(p, c.newprog)
    p_check = p
    p.as = AMOVD
    p.from.type = obj::TYPE_MEM
    p.from.reg = REGG
    p.from.offset = 2 * (c.ctxt.arch.arch.ptr_size as int64)
    if c.cursym.attribute.c_func() {
        p.from.offset = 3 * (c.ctxt.arch.arch.ptr_size as int64)
    }
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R10
    p = c.ctxt.start_unsafe_point(p, c.newprog)
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, c.newprog)
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R10
        p.reg = REGSP
        p.as = ACMPUBGE
        p.to.type = obj::TYPE_BRANCH
        return (p, nil, p_check)
    }
    let offset = (framesize as int64) - abi::STACK_SMALL
    if framesize > abi::STACK_BIG {
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_CONST
        p.from.offset = offset
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R11
        p = obj::appendp(p, c.newprog)
        p_preempt = p
        p.as = ACMPUBLT
        p.from.type = obj::TYPE_REG
        p.from.reg = REGSP
        p.reg = REG_R11
        p.to.type = obj::TYPE_BRANCH
    }
    p = obj::appendp(p, c.newprog)
    p.as = AADD
    p.from.type = obj::TYPE_CONST
    p.from.offset = -offset
    p.reg = REGSP
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R11
    p = obj::appendp(p, c.newprog)
    p.from.type = obj::TYPE_REG
    p.from.reg = REG_R10
    p.reg = REG_R11
    p.as = ACMPUBGE
    p.to.type = obj::TYPE_BRANCH
    return (p, p_preempt, p_check)
}

// Ctxtz.stacksplit_post generates the function epilogue that calls morestack
// and returns the new last instruction in the function.
// p is the last Prog in the function. pPre and pPreempt, if non-nil,
// are the instructions that branch to the epilogue. This will fill in
// their branch targets. pCheck is the Prog that begins the stack check.
function (mutable c: &Ctxtz).stacksplit_post(mutable p: &obj::Prog, mutable p_pre: &obj::Prog, mutable p_preempt: &obj::Prog, p_check: &obj::Prog, framesize: int32) -> &obj::Prog {
    let mutable spfix = obj::appendp(p, c.newprog)
    spfix.as = obj::ANOP
    spfix.spadj = -framesize
    let mutable pcdata = c.ctxt.emit_entry_stack_map(c.cursym, spfix, c.newprog)
    pcdata = c.ctxt.start_unsafe_point(pcdata, c.newprog)
    if p_preempt != nil {
        p_preempt.to.set_target(pcdata)
    }
    p_pre.to.set_target(pcdata)
    let spill = c.cursym.func().spill_register_args(pcdata, c.newprog)
    p = obj::appendp(spill, c.newprog)
    p.as = AMOVD
    p.from.type = obj::TYPE_REG
    p.from.reg = REG_LR
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R5
    p = obj::appendp(p, c.newprog)
    p.as = ABL
    p.to.type = obj::TYPE_BRANCH
    if c.cursym.attribute.c_func() {
        p.to.sym = c.ctxt.lookup("runtime.morestackc")
    } else if not c.cursym.func().text.from.sym.attribute.need_ctxt() {
        p.to.sym = c.ctxt.lookup("runtime.morestack_noctxt")
    } else {
        p.to.sym = c.ctxt.lookup("runtime.morestack")
    }
    p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
    let unspill = c.cursym.func().unspill_register_args(p, c.newprog)
    p = obj::appendp(unspill, c.newprog)
    p.as = ABR
    p.to.type = obj::TYPE_BRANCH
    p.to.set_target(p_check)
    return p
}

let unary_dst: {obj::As: boolean} = {
    ASTCK: true,
    ASTCKC: true,
    ASTCKE: true,
    ASTCKF: true,
    ANEG: true,
    ANEGW: true,
    AVONE: true,
    AVZERO: true,
}

export let links390x = obj::LinkArch {
    arch: sys::arch_s390_x,
    init: buildop,
    preprocess: preprocess,
    assemble: spanz,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: s390_xdwarf_registers,
}
