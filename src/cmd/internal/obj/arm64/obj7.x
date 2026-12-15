// cmd/7l/noop.c, cmd/7l/obj.c, cmd/ld/pass.c from Vita Nuova.
// https://bitbucket.org/plan9-from-bell-labs/9-cc/src/master/
//
// 	Copyright © 1994-1999 Lucent Technologies Inc. All rights reserved.
// 	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
// 	Portions Copyright © 1997-1999 Vita Nuova Limited
// 	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
// 	Portions Copyright © 2004,2006 Bruce Ellis
// 	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
// 	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
// 	Portions Copyright © 2009 The Go Authors. All rights reserved.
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

// X 0.0.3 — src/cmd/internal/obj/arm64/obj7.x
module arm64

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys
import internal.abi
import internal.buildcfg
import log
import math
import unsafe as _

//x:linkname zr_replace cmd/internal/obj/arm64.zrReplace
// zr_replace is the set of instructions for which $0 in the From operand
// should be replaced with REGZERO.
let zr_replace: {obj::As: boolean} = {
    AMOVD: true,
    AMOVW: true,
    AMOVWU: true,
    AMOVH: true,
    AMOVHU: true,
    AMOVB: true,
    AMOVBU: true,
    ASBC: true,
    ASBCW: true,
    ASBCS: true,
    ASBCSW: true,
    AADC: true,
    AADCW: true,
    AADCS: true,
    AADCSW: true,
    AFMOVD: true,
    AFMOVS: true,
    AMSR: true,
}

function (mutable c: &Ctxt7).stacksplit(mutable p: &obj::Prog, framesize: int32) -> &obj::Prog {
    if c.ctxt.flag_maymorestack != "" {
        p = c.cursym.func().spill_register_args(p, c.newprog)
        // Save LR and make room for FP, REGCTXT. Leave room
        // for caller's saved FP.
        const FRAME_SIZE = 32
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REGLINK
        p.to.type = obj::TYPE_MEM
        p.scond = C_XPRE
        p.to.offset = -FRAME_SIZE
        p.to.reg = REGSP
        p.spadj = FRAME_SIZE
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REGFP
        p.to.type = obj::TYPE_MEM
        p.to.reg = REGSP
        p.to.offset = -8
        p = obj::appendp(p, c.newprog)
        p.as = ASUB
        p.from.type = obj::TYPE_CONST
        p.from.offset = 8
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGFP
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_REG
        p.from.reg = REGCTXT
        p.to.type = obj::TYPE_MEM
        p.to.reg = REGSP
        p.to.offset = 8
        p = obj::appendp(p, c.newprog)
        p.as = ABL
        p.to.type = obj::TYPE_BRANCH
        p.to.sym = c.ctxt.lookup_abi(c.ctxt.flag_maymorestack, c.cursym.attribute.abi())
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.reg = REGSP
        p.from.offset = 8
        p.to.type = obj::TYPE_REG
        p.to.reg = REGCTXT
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.from.reg = REGSP
        p.from.offset = -8
        p.to.type = obj::TYPE_REG
        p.to.reg = REGFP
        p = obj::appendp(p, c.newprog)
        p.as = AMOVD
        p.from.type = obj::TYPE_MEM
        p.scond = C_XPOST
        p.from.offset = FRAME_SIZE
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGLINK
        p.spadj = -FRAME_SIZE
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
    p.to.reg = REGRT1
    p = c.ctxt.start_unsafe_point(p, c.newprog)
    let mutable q = nil as &obj::Prog
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, c.newprog)
        p.as = ACMP
        p.from.type = obj::TYPE_REG
        p.from.reg = REGRT1
        p.reg = REGSP
    } else if framesize <= abi::STACK_BIG {
        p = obj::appendp(p, c.newprog)
        p.as = ASUB
        p.from.type = obj::TYPE_CONST
        p.from.offset = (framesize as int64) - abi::STACK_SMALL
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGRT2
        p = obj::appendp(p, c.newprog)
        p.as = ACMP
        p.from.type = obj::TYPE_REG
        p.from.reg = REGRT1
        p.reg = REGRT2
    } else {
        p = obj::appendp(p, c.newprog)
        p.as = ASUBS
        p.from.type = obj::TYPE_CONST
        p.from.offset = (framesize as int64) - abi::STACK_SMALL
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGRT2
        p = obj::appendp(p, c.newprog)
        q = p
        p.as = ABLO
        p.to.type = obj::TYPE_BRANCH
        p = obj::appendp(p, c.newprog)
        p.as = ACMP
        p.from.type = obj::TYPE_REG
        p.from.reg = REGRT1
        p.reg = REGRT2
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
    if q != nil {
        q.to.set_target(pcdata)
    }
    bls.to.set_target(pcdata)
    let spill = c.cursym.func().spill_register_args(pcdata, c.newprog)
    let mutable movlr = obj::appendp(spill, c.newprog)
    movlr.as = AMOVD
    movlr.from.type = obj::TYPE_REG
    movlr.from.reg = REGLINK
    movlr.to.type = obj::TYPE_REG
    movlr.to.reg = REG_R3
    let mutable debug = movlr
    if false {
        debug = obj::appendp(debug, c.newprog)
        debug.as = AMOVD
        debug.from.type = obj::TYPE_CONST
        debug.from.offset = framesize as int64
        debug.to.type = obj::TYPE_REG
        debug.to.reg = REGTMP
    }
    let mutable call = obj::appendp(debug, c.newprog)
    call.as = ABL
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
    let unspill = c.cursym.func().unspill_register_args(pcdata, c.newprog)
    let mutable jmp = obj::appendp(unspill, c.newprog)
    jmp.as = AB
    jmp.to.type = obj::TYPE_BRANCH
    jmp.to.set_target(start_pred.link)
    jmp.spadj = +framesize
    return end
}

function progedit(ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    let mutable c = Ctxt7 { ctxt: ctxt, newprog: newprog }
    p.from.class = 0
    p.to.class = 0
    if p.from.type == obj::TYPE_CONST and p.from.offset == 0 and zr_replace[p.as] {
        p.from.type = obj::TYPE_REG
        p.from.reg = REGZERO
    }
    when p.as is {
        AB | ABL | obj::ARET => {
            if p.to.sym != nil {
                p.to.type = obj::TYPE_BRANCH
            }
            break
        }
    }
    when p.as is {
        AVMOVS => {
            if p.from.type == obj::TYPE_CONST {
                p.from.type = obj::TYPE_MEM
                p.from.sym = c.ctxt.int32_sym(p.from.offset)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AVMOVD => {
            if p.from.type == obj::TYPE_CONST {
                p.from.type = obj::TYPE_MEM
                p.from.sym = c.ctxt.int64_sym(p.from.offset)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AVMOVQ => {
            if p.from.type == obj::TYPE_CONST {
                p.from.type = obj::TYPE_MEM
                p.from.sym = c.ctxt.int128_sym(p.get_from3().offset, p.from.offset)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
                p.rest_args = nil
            }
        }
        AFMOVS => {
            if p.from.type == obj::TYPE_FCONST {
                let f64 = assert_as<float>(p.from.val)
                let f32 = f64 as float32
                if c.chipfloat7(f64) > 0 {
                    break
                }
                if math::float32bits(f32) == 0 {
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGZERO
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = c.ctxt.float32_sym(f32)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AFMOVD => {
            if p.from.type == obj::TYPE_FCONST {
                let f64 = assert_as<float>(p.from.val)
                if c.chipfloat7(f64) > 0 {
                    break
                }
                if math::float64bits(f64) == 0 {
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGZERO
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = c.ctxt.float64_sym(f64)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
    }
    if c.ctxt.flag_dynlink {
        c.rewrite_to_use_got(p)
    }
}

// Rewrite p, if necessary, to access global data via the global offset table.
function (mutable c: &Ctxt7).rewrite_to_use_got(mutable p: &obj::Prog) {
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
    let mutable c = Ctxt7 { ctxt: ctxt, newprog: newprog, cursym: cursym }
    let mutable p = c.cursym.func().text
    let mutable textstksiz = p.to.offset
    if textstksiz == -8 {
        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
        textstksiz = 0
    }
    if textstksiz < 0 {
        c.ctxt.diag("negative frame size %d - did you mean NOFRAME?", textstksiz)
    }
    if p.from.sym.attribute.no_frame() {
        if textstksiz != 0 {
            c.ctxt.diag("NOFRAME functions must have a frame size of 0, not %d", textstksiz)
        }
    }
    c.cursym.func().args = assert_as<int32>(p.to.val)
    c.cursym.func().locals = textstksiz as int32
    {
        let mutable p = c.cursym.func().text
        while p != nil {
            when p.as is {
                obj::ATEXT => {
                    p.mark |= LEAF
                }
                ABL => {
                    c.cursym.func().text.mark &= ~(LEAF as uint16)
                }
            }
            p = p.link
        }
    }
    let mutable q: &obj::Prog = nil
    let mutable q1: &obj::Prog = nil
    {
        let mutable p = c.cursym.func().text
        while p != nil {
            let o = p.as
            when o is {
                obj::ATEXT => {
                    c.cursym.func().text = p
                    c.autosize = textstksiz as int32
                    if p.mark & LEAF != 0 and c.autosize == 0 {
                        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
                    }
                    if not p.from.sym.attribute.no_frame() {
                        c.autosize += 8
                    }
                    if c.autosize != 0 {
                        let mutable extrasize = 0 as int32
                        if c.autosize % 16 == 8 {
                            extrasize = 8
                        } else if c.autosize & (16 - 1) == 0 {
                            extrasize = 16
                        } else {
                            c.ctxt.diag("%v: unaligned frame size %d - must be 16 aligned", p, c.autosize - 8)
                        }
                        c.autosize += extrasize
                        c.cursym.func().locals += extrasize
                        p.to.offset = (c.autosize as int64) | ((extrasize as int64) << 32)
                    } else {
                        p.to.offset = 0
                    }
                    if c.autosize == 0 and c.cursym.func().text.mark & LEAF == 0 {
                        if c.ctxt.debugvlog {
                            c.ctxt.logf("save suppressed in: %s\n", c.cursym.func().text.from.sym.name)
                        }
                        c.cursym.func().text.mark |= LEAF
                    }
                    if cursym.func().text.mark & LEAF != 0 {
                        cursym.attribute.set(obj::ATTR_LEAF, true)
                        if p.from.sym.attribute.no_frame() {
                            break
                        }
                    }
                    if p.mark & LEAF != 0 and c.autosize < abi::STACK_SMALL {
                        p.from.sym.attribute.set(obj::ATTR_NO_SPLIT, true)
                    }
                    if not p.from.sym.attribute.no_split() {
                        p = c.stacksplit(p, c.autosize)
                    }
                    let mutable prologue_end: &obj::Prog = nil
                    let mutable aoffset = c.autosize
                    if aoffset > 0xf0 {
                        aoffset = 0xf0
                    }
                    q = p
                    if c.autosize > aoffset {
                        q1 = obj::appendp(q, c.newprog)
                        q1.pos = p.pos
                        q1.as = ASUB
                        q1.from.type = obj::TYPE_CONST
                        q1.from.offset = c.autosize as int64
                        q1.reg = REGSP
                        q1.to.type = obj::TYPE_REG
                        q1.to.reg = REG_R20
                        prologue_end = q1
                        q1 = obj::appendp(q1, c.newprog)
                        q1.pos = p.pos
                        q1.as = ASTP
                        q1.from.type = obj::TYPE_REGREG
                        q1.from.reg = REGFP
                        q1.from.offset = REGLINK
                        q1.to.type = obj::TYPE_MEM
                        q1.to.reg = REG_R20
                        q1.to.offset = -8
                        q1 = c.ctxt.start_unsafe_point(q1, c.newprog)
                        q1 = obj::appendp(q1, c.newprog)
                        q1.pos = p.pos
                        q1.as = AMOVD
                        q1.from.type = obj::TYPE_REG
                        q1.from.reg = REG_R20
                        q1.to.type = obj::TYPE_REG
                        q1.to.reg = REGSP
                        q1.spadj = c.autosize
                        q1 = c.ctxt.end_unsafe_point(q1, c.newprog, -1)
                        if buildcfg::goos == "ios" {
                            q1 = obj::appendp(q1, c.newprog)
                            q1.pos = p.pos
                            q1.as = ASTP
                            q1.from.type = obj::TYPE_REGREG
                            q1.from.reg = REGFP
                            q1.from.offset = REGLINK
                            q1.to.type = obj::TYPE_MEM
                            q1.to.reg = REGSP
                            q1.to.offset = -8
                        }
                    } else {
                        q1 = obj::appendp(q, c.newprog)
                        q1.as = AMOVD
                        q1.pos = p.pos
                        q1.from.type = obj::TYPE_REG
                        q1.from.reg = REGLINK
                        q1.to.type = obj::TYPE_MEM
                        q1.scond = C_XPRE
                        q1.to.offset = (-aoffset) as int64
                        q1.to.reg = REGSP
                        q1.spadj = aoffset
                        prologue_end = q1
                        q1 = obj::appendp(q1, c.newprog)
                        q1.pos = p.pos
                        q1.as = AMOVD
                        q1.from.type = obj::TYPE_REG
                        q1.from.reg = REGFP
                        q1.to.type = obj::TYPE_MEM
                        q1.to.reg = REGSP
                        q1.to.offset = -8
                    }
                    prologue_end.pos = prologue_end.pos.with_xlogue(src::POS_PROLOGUE_END)
                    q1 = obj::appendp(q1, c.newprog)
                    q1.pos = p.pos
                    q1.as = ASUB
                    q1.from.type = obj::TYPE_CONST
                    q1.from.offset = 8
                    q1.reg = REGSP
                    q1.to.type = obj::TYPE_REG
                    q1.to.reg = REGFP
                }
                obj::ARET => {
                    nocache(p)
                    if p.from.type == obj::TYPE_CONST {
                        c.ctxt.diag("using BECOME (%v) is not supported!", p)
                        break
                    }
                    let ret_jmp = p.to.sym
                    let mutable ret_reg = p.to.reg
                    if ret_reg == 0 {
                        ret_reg = REGLINK
                    }
                    p.to = obj::Addr {}
                    let aoffset = c.autosize
                    if c.cursym.func().text.mark & LEAF != 0 {
                        if aoffset != 0 {
                            p.as = AADD
                            p.from.type = obj::TYPE_CONST
                            p.from.offset = (c.autosize as int64) - 8
                            p.reg = REGSP
                            p.to.type = obj::TYPE_REG
                            p.to.reg = REGFP
                            p = obj::appendp(p, c.newprog)
                            p.as = AADD
                            p.from.type = obj::TYPE_CONST
                            p.from.offset = c.autosize as int64
                            p.to.type = obj::TYPE_REG
                            p.to.reg = REGSP
                            p.spadj = -c.autosize
                        }
                    } else if aoffset <= 0xF0 {
                        p.as = AMOVD
                        p.from.type = obj::TYPE_MEM
                        p.from.reg = REGSP
                        p.from.offset = -8
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REGFP
                        p = obj::appendp(p, c.newprog)
                        p.as = AMOVD
                        p.from.type = obj::TYPE_MEM
                        p.scond = C_XPOST
                        p.from.offset = aoffset as int64
                        p.from.reg = REGSP
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REGLINK
                        p.spadj = -aoffset
                    } else {
                        p.as = ALDP
                        p.from.type = obj::TYPE_MEM
                        p.from.offset = -8
                        p.from.reg = REGSP
                        p.to.type = obj::TYPE_REGREG
                        p.to.reg = REGFP
                        p.to.offset = REGLINK
                        if aoffset < 1 << 12 {
                            q = newprog()
                            q.as = AADD
                            q.from.type = obj::TYPE_CONST
                            q.from.offset = aoffset as int64
                            q.to.type = obj::TYPE_REG
                            q.to.reg = REGSP
                            q.spadj = -aoffset
                            q.pos = p.pos
                            q.link = p.link
                            p.link = q
                            p = q
                        } else {
                            q = newprog()
                            q.as = AMOVD
                            q.from.type = obj::TYPE_CONST
                            q.from.offset = aoffset as int64
                            q.to.type = obj::TYPE_REG
                            q.to.reg = REGTMP
                            q.pos = p.pos
                            q.link = p.link
                            p.link = q
                            p = q
                            q = newprog()
                            q.as = AADD
                            q.from.type = obj::TYPE_REG
                            q.from.reg = REGTMP
                            q.to.type = obj::TYPE_REG
                            q.to.reg = REGSP
                            q.spadj = -aoffset
                            q.pos = p.pos
                            q.link = p.link
                            p.link = q
                            p = q
                        }
                    }
                    // If enabled, this code emits 'MOV PC, R27' before every 'MOV LR, PC',
                    // so that if you are debugging a low-level crash where PC and LR are zero,
                    // you can look at R27 to see what jumped to the zero.
                    // This is useful when bringing up Go on a new system.
                    // (There is similar code in ../ppc64/obj9.go:/if.false.)
                    const DEBUG_RETZERO = false
                    if DEBUG_RETZERO {
                        if p.as != obj::ARET {
                            q = newprog()
                            q.pos = p.pos
                            q.link = p.link
                            p.link = q
                            p = q
                        }
                        p.as = AADR
                        p.from.type = obj::TYPE_BRANCH
                        p.from.offset = 0
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REGTMP
                    }
                    if p.as != obj::ARET {
                        q = newprog()
                        q.pos = p.pos
                        q.link = p.link
                        p.link = q
                        p = q
                    }
                    if ret_jmp != nil {
                        p.as = AB
                        p.to.type = obj::TYPE_BRANCH
                        p.to.sym = ret_jmp
                        p.spadj = +c.autosize
                        break
                    }
                    p.as = obj::ARET
                    p.to.type = obj::TYPE_MEM
                    p.to.offset = 0
                    p.to.reg = ret_reg
                    p.spadj = +c.autosize
                }
                AADD | ASUB => {
                    if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.from.type == obj::TYPE_CONST {
                        if p.as == AADD {
                            p.spadj = (-p.from.offset) as int32
                        } else {
                            p.spadj = (+p.from.offset) as int32
                        }
                    }
                }
                obj::AGETCALLERPC => {
                    if cursym.attribute.leaf() {
                        p.as = AMOVD
                        p.from.type = obj::TYPE_REG
                        p.from.reg = REGLINK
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
                        ctxt.logf("auto-SPWRITE: %s %v\n", c.cursym.name, p)
                        if not ctxt.is_asm {
                            ctxt.diag("invalid auto-SPWRITE in non-assembly")
                            ctxt.diag_flush()
                            log::fatalf("bad SPWRITE")
                        }
                    }
                }
            }
            if p.from.type == obj::TYPE_SHIFT and (p.to.reg == REG_RSP or p.reg == REG_RSP) {
                let offset = p.from.offset
                let op = offset & (3 << 22)
                if op != SHIFT_LL {
                    ctxt.diag("illegal combination: %v", p)
                }
                let r = (offset >> 16) & 31
                let mutable shift = (offset >> 10) & 63
                if shift > 4 {
                    shift = 7
                }
                p.from.type = obj::TYPE_REG
                p.from.reg = (REG_LSL + r + ((shift & 7) << 5)) as int16
                p.from.offset = 0
            }
            p = p.link
        }
    }
}

function nocache(mutable p: &obj::Prog) {
    p.optab = 0
    p.from.class = 0
    p.to.class = 0
}

//x:linkname unary_dst cmd/internal/obj/arm64.unaryDst
let unary_dst: {obj::As: boolean} = { AWORD: true, ADWORD: true, ABL: true, AB: true, ACLREX: true }

//x:linkname linkarm64 cmd/internal/obj/arm64.Linkarm64
export let linkarm64 = obj::LinkArch {
    arch: sys::arch_arm64,
    init: buildop,
    preprocess: preprocess,
    assemble: span7,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: arm64_dwarf_registers,
}
