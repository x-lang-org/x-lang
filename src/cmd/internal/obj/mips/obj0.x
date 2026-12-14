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

// Translated from go1.27.5 src/cmd/internal/obj/mips/obj0.go
module mips

import cmd.internal.obj
import cmd.internal.sys
import encoding.binary
import fmt
import internal.abi
import log
import math

function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    let c = Ctxt0 { ctxt: ctxt }
    p.from.class = 0
    p.to.class = 0
    when p.as is {
        AJMP | AJAL | ARET | obj::ADUFFZERO | obj::ADUFFCOPY => {
            if p.to.sym != nil {
                p.to.type = obj::TYPE_BRANCH
            }
        }
    }
    when p.as is {
        AMOVF => {
            if p.from.type == obj::TYPE_FCONST {
                let f32 = assert_as<float>(p.from.val) as float32
                if math::float32bits(f32) == 0 {
                    p.as = AMOVW
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGZERO
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float32_sym(f32)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AMOVD => {
            if p.from.type == obj::TYPE_FCONST {
                let f64 = assert_as<float>(p.from.val)
                if math::float64bits(f64) == 0 and c.ctxt.arch.arch.family == sys::MIPS64 {
                    p.as = AMOVV
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REGZERO
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float64_sym(f64)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AMOVV => {
            if p.from.type == obj::TYPE_CONST and p.from.name == obj::NAME_NONE and p.from.reg == 0 and p.from.offset as int32 as int64 != p.from.offset {
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.int64_sym(p.from.offset)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
    }
    when p.as is {
        ASUB => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADD
            }
        }
        ASUBU => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADDU
            }
        }
        ASUBV => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADDV
            }
        }
        ASUBVU => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADDVU
            }
        }
    }
}

function preprocess(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    let mutable c = Ctxt0 { ctxt: ctxt, newprog: newprog, cursym: cursym }
    let nosched = true
    if c.cursym.func().text == nil or c.cursym.func().text.link == nil {
        return
    }
    let mutable p = c.cursym.func().text
    let mutable textstksiz = p.to.offset
    if textstksiz == -ctxt.arch.arch.fixed_frame_size {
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
                    p.mark |= LABEL | LEAF | SYNC
                    if p.link != nil {
                        p.link.mark |= LABEL
                    }
                }
                AMOVW | AMOVV => {
                    if p.to.type == obj::TYPE_REG and p.to.reg >= REG_SPECIAL {
                        p.mark |= LABEL | SYNC
                        break
                    }
                    if p.from.type == obj::TYPE_REG and p.from.reg >= REG_SPECIAL {
                        p.mark |= LABEL | SYNC
                    }
                }
                ASYSCALL | AWORD | ATLBWR | ATLBWI | ATLBP | ATLBR => {
                    p.mark |= LABEL | SYNC
                }
                ANOR => {
                    if p.to.type == obj::TYPE_REG {
                        if p.to.reg == REGZERO {
                            p.mark |= LABEL | SYNC
                        }
                    }
                }
                ABGEZAL | ABLTZAL | AJAL | obj::ADUFFZERO | obj::ADUFFCOPY => {
                    c.cursym.func().text.mark &= ~(LEAF as uint16)
                    {
                        if p.as == ABFPT or p.as == ABFPF {
                            p.mark |= SYNC
                        } else {
                            p.mark |= BRANCH
                        }
                        let mutable q1 = p.to.target()
                        if q1 != nil {
                            while q1.as == obj::ANOP {
                                q1 = q1.link
                                p.to.set_target(q1)
                            }
                            if q1.mark & LEAF == 0 {
                                q1.mark |= LABEL
                            }
                        }
                        q1 = p.link
                        if q1 != nil {
                            q1.mark |= LABEL
                        }
                    }
                }
                AJMP | ABEQ | ABGEZ | ABGTZ | ABLEZ | ABLTZ | ABNE | ABFPT | ABFPF => {
                    if p.as == ABFPT or p.as == ABFPF {
                        p.mark |= SYNC
                    } else {
                        p.mark |= BRANCH
                    }
                    let mutable q1 = p.to.target()
                    if q1 != nil {
                        while q1.as == obj::ANOP {
                            q1 = q1.link
                            p.to.set_target(q1)
                        }
                        if q1.mark & LEAF == 0 {
                            q1.mark |= LABEL
                        }
                    }
                    q1 = p.link
                    if q1 != nil {
                        q1.mark |= LABEL
                    }
                }
                ARET => {
                    if p.link != nil {
                        p.link.mark |= LABEL
                    }
                }
            }
            p = p.link
        }
    }
    let mutable mov: obj::As = 0
    let mutable add: obj::As = 0
    if c.ctxt.arch.arch.family == sys::MIPS64 {
        add = AADDV
        mov = AMOVV
    } else {
        add = AADDU
        mov = AMOVW
    }
    let mutable q: &obj::Prog = nil
    let mutable q1: &obj::Prog = nil
    let mutable autosize = 0 as int32
    let mutable p1: &obj::Prog = nil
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
                    if autosize & 4 != 0 and c.ctxt.arch.arch.family == sys::MIPS64 {
                        autosize += 4
                    }
                    if autosize == 0 and c.cursym.func().text.mark & LEAF == 0 {
                        if c.cursym.func().text.from.sym.attribute.no_split() {
                            if ctxt.debugvlog {
                                ctxt.logf("save suppressed in: %s\n", c.cursym.name)
                            }
                            c.cursym.func().text.mark |= LEAF
                        }
                    }
                    p.to.offset = (autosize as int64) - ctxt.arch.arch.fixed_frame_size
                    if c.cursym.func().text.mark & LEAF != 0 {
                        c.cursym.attribute.set(obj::ATTR_LEAF, true)
                        if p.from.sym.attribute.no_frame() {
                            break
                        }
                    }
                    if not p.from.sym.attribute.no_split() {
                        p = c.stacksplit(p, autosize)
                    }
                    q = p
                    if autosize != 0 {
                        q = c.ctxt.start_unsafe_point(q, c.newprog)
                        q = obj::appendp(q, newprog)
                        q.as = mov
                        q.pos = p.pos
                        q.from.type = obj::TYPE_REG
                        q.from.reg = REGLINK
                        q.to.type = obj::TYPE_MEM
                        q.to.offset = (-autosize) as int64
                        q.to.reg = REGSP
                        q = obj::appendp(q, newprog)
                        q.as = add
                        q.pos = p.pos
                        q.from.type = obj::TYPE_CONST
                        q.from.offset = (-autosize) as int64
                        q.to.type = obj::TYPE_REG
                        q.to.reg = REGSP
                        q.spadj = +autosize
                        q = c.ctxt.end_unsafe_point(q, c.newprog, -1)
                        q = obj::appendp(q, newprog)
                        q.as = mov
                        q.pos = p.pos
                        q.from.type = obj::TYPE_REG
                        q.from.reg = REGLINK
                        q.to.type = obj::TYPE_MEM
                        q.to.offset = 0
                        q.to.reg = REGSP
                    }
                }
                ARET => {
                    if p.from.type == obj::TYPE_CONST {
                        ctxt.diag("using BECOME (%v) is not supported!", p)
                        break
                    }
                    let ret_sym = p.to.sym
                    let mutable ret_reg = p.to.reg
                    if ret_reg == obj::REG_NONE {
                        ret_reg = REGLINK
                    }
                    p.to.name = obj::NAME_NONE
                    p.to.sym = nil
                    p.to.reg = obj::REG_NONE
                    if c.cursym.func().text.mark & LEAF != 0 {
                        if autosize == 0 {
                            p.as = AJMP
                            p.from = obj::Addr {}
                            if ret_sym != nil {
                                p.to.type = obj::TYPE_BRANCH
                                p.to.name = obj::NAME_EXTERN
                                p.to.sym = ret_sym
                            } else {
                                p.to.type = obj::TYPE_MEM
                                p.to.reg = ret_reg
                                p.to.offset = 0
                            }
                            p.mark |= BRANCH
                            break
                        }
                        p.as = add
                        p.from.type = obj::TYPE_CONST
                        p.from.offset = autosize as int64
                        p.to.type = obj::TYPE_REG
                        p.to.reg = REGSP
                        p.spadj = -autosize
                        q = c.newprog()
                        q.as = AJMP
                        q.pos = p.pos
                        if ret_sym != nil {
                            q.to.type = obj::TYPE_BRANCH
                            q.to.name = obj::NAME_EXTERN
                            q.to.sym = ret_sym
                        } else {
                            q.to.type = obj::TYPE_MEM
                            q.to.reg = ret_reg
                            q.to.offset = 0
                        }
                        q.mark |= BRANCH
                        q.spadj = +autosize
                        q.link = p.link
                        p.link = q
                        break
                    }
                    p.as = mov
                    p.from.type = obj::TYPE_MEM
                    p.from.offset = 0
                    p.from.reg = REGSP
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REGLINK
                    if autosize != 0 {
                        q = c.newprog()
                        q.as = add
                        q.pos = p.pos
                        q.from.type = obj::TYPE_CONST
                        q.from.offset = autosize as int64
                        q.to.type = obj::TYPE_REG
                        q.to.reg = REGSP
                        q.spadj = -autosize
                        q.link = p.link
                        p.link = q
                    }
                    q1 = c.newprog()
                    q1.as = AJMP
                    q1.pos = p.pos
                    if ret_sym != nil {
                        q1.to.type = obj::TYPE_BRANCH
                        q1.to.name = obj::NAME_EXTERN
                        q1.to.sym = ret_sym
                    } else {
                        q1.to.type = obj::TYPE_MEM
                        q1.to.offset = 0
                        q1.to.reg = ret_reg
                    }
                    q1.mark |= BRANCH
                    q1.spadj = +autosize
                    q1.link = q.link
                    q.link = q1
                }
                AADD | AADDU | AADDV | AADDVU => {
                    if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.from.type == obj::TYPE_CONST {
                        p.spadj = (-p.from.offset) as int32
                    }
                }
                obj::AGETCALLERPC => {
                    if cursym.attribute.leaf() {
                        p.as = mov
                        p.from.type = obj::TYPE_REG
                        p.from.reg = REGLINK
                    } else {
                        p.as = mov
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
    if c.ctxt.arch.arch.family == sys::MIPS {
        {
            p = c.cursym.func().text
            while p != nil {
                p1 = p.link
                if p.as != AMOVD {
                    p = p1
                    continue
                }
                if p.from.type != obj::TYPE_MEM and p.to.type != obj::TYPE_MEM {
                    p = p1
                    continue
                }
                p.as = AMOVF
                q = c.newprog()
                *q = *p
                q.link = p.link
                p.link = q
                p1 = q.link
                let mutable addr_off: int64 = 0
                if c.ctxt.arch.arch.byte_order == binary::big_endian {
                    addr_off = 4
                }
                if p.from.type == obj::TYPE_MEM {
                    let reg = REG_F0 + ((p.to.reg - REG_F0) & ~1)
                    p.to.reg = reg
                    q.to.reg = reg + 1
                    p.from.offset += addr_off
                    q.from.offset += 4 - addr_off
                } else if p.to.type == obj::TYPE_MEM {
                    let reg = REG_F0 + ((p.from.reg - REG_F0) & ~1)
                    p.from.reg = reg
                    q.from.reg = reg + 1
                    p.to.offset += addr_off
                    q.to.offset += 4 - addr_off
                }
                p = p1
            }
        }
    }
    if nosched {
        {
            p = c.cursym.func().text
            while p != nil {
                if p.mark & BRANCH != 0 {
                    c.addnop(p)
                }
                p = p.link
            }
        }
        return
    }
    q = nil
    q1 = c.cursym.func().text
    let mutable o = 0
    {
        p = c.cursym.func().text
        while p != nil {
            p1 = p.link
            o += 1
            if p.mark & NOSCHED != 0 {
                if q1 != p {
                    c.sched(q1, q)
                }
                while p != nil {
                    if p.mark & NOSCHED == 0 {
                        break
                    }
                    q = p
                    p = p.link
                }
                p1 = p
                q1 = p
                o = 0
                p = p1
                continue
            }
            if p.mark & (LABEL | SYNC) != 0 {
                if q1 != p {
                    c.sched(q1, q)
                }
                q1 = p
                o = 1
            }
            if p.mark & (BRANCH | SYNC) != 0 {
                c.sched(q1, p)
                q1 = p1
                o = 0
            }
            if o >= NSCHED {
                c.sched(q1, p)
                q1 = p1
                o = 0
            }
            q = p
            p = p1
        }
    }
}

function (mutable c: &Ctxt0).stacksplit(mutable p: &obj::Prog, framesize: int32) -> &obj::Prog {
    let mutable mov: obj::As = 0
    let mutable add: obj::As = 0
    if c.ctxt.arch.arch.family == sys::MIPS64 {
        add = AADDV
        mov = AMOVV
    } else {
        add = AADDU
        mov = AMOVW
    }
    if c.ctxt.flag_maymorestack != "" {
        let frame_size = 2 * c.ctxt.arch.arch.ptr_size
        p = c.ctxt.start_unsafe_point(p, c.newprog)
        p = obj::appendp(p, c.newprog)
        p.as = mov
        p.from.type = obj::TYPE_REG
        p.from.reg = REGLINK
        p.to.type = obj::TYPE_MEM
        p.to.offset = (-frame_size) as int64
        p.to.reg = REGSP
        p = obj::appendp(p, c.newprog)
        p.as = mov
        p.from.type = obj::TYPE_REG
        p.from.reg = REGCTXT
        p.to.type = obj::TYPE_MEM
        p.to.offset = -(c.ctxt.arch.arch.ptr_size as int64)
        p.to.reg = REGSP
        p = obj::appendp(p, c.newprog)
        p.as = add
        p.from.type = obj::TYPE_CONST
        p.from.offset = (-frame_size) as int64
        p.to.type = obj::TYPE_REG
        p.to.reg = REGSP
        p.spadj = frame_size as int32
        p = obj::appendp(p, c.newprog)
        p.as = AJAL
        p.to.type = obj::TYPE_BRANCH
        p.to.sym = c.ctxt.lookup_abi(c.ctxt.flag_maymorestack, c.cursym.attribute.abi())
        p.mark |= BRANCH
        p = obj::appendp(p, c.newprog)
        p.as = mov
        p.from.type = obj::TYPE_MEM
        p.from.offset = 0
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGLINK
        p = obj::appendp(p, c.newprog)
        p.as = mov
        p.from.type = obj::TYPE_MEM
        p.from.offset = c.ctxt.arch.arch.ptr_size as int64
        p.from.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REGCTXT
        p = obj::appendp(p, c.newprog)
        p.as = add
        p.from.type = obj::TYPE_CONST
        p.from.offset = frame_size as int64
        p.to.type = obj::TYPE_REG
        p.to.reg = REGSP
        p.spadj = (-frame_size) as int32
        p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
    }
    let mutable start_pred = p
    p = obj::appendp(p, c.newprog)
    p.as = mov
    p.from.type = obj::TYPE_MEM
    p.from.reg = REGG
    p.from.offset = 2 * (c.ctxt.arch.arch.ptr_size as int64)
    if c.cursym.attribute.c_func() {
        p.from.offset = 3 * (c.ctxt.arch.arch.ptr_size as int64)
    }
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R1
    p = c.ctxt.start_unsafe_point(p, c.newprog)
    let mutable q: &obj::Prog = nil
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, c.newprog)
        p.as = ASGTU
        p.from.type = obj::TYPE_REG
        p.from.reg = REGSP
        p.reg = REG_R1
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R1
    } else {
        let offset = (framesize as int64) - abi::STACK_SMALL
        if framesize > abi::STACK_BIG {
            p = obj::appendp(p, c.newprog)
            p.as = ASGTU
            p.from.type = obj::TYPE_CONST
            p.from.offset = offset
            p.reg = REGSP
            p.to.type = obj::TYPE_REG
            p.to.reg = REG_R2
            p = obj::appendp(p, c.newprog)
            q = p
            p.as = ABNE
            p.from.type = obj::TYPE_REG
            p.from.reg = REG_R2
            p.to.type = obj::TYPE_BRANCH
            p.mark |= BRANCH
        }
        p = obj::appendp(p, c.newprog)
        p.as = add
        p.from.type = obj::TYPE_CONST
        p.from.offset = -offset
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R2
        p = obj::appendp(p, c.newprog)
        p.as = ASGTU
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R2
        p.reg = REG_R1
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R1
    }
    p = obj::appendp(p, c.newprog)
    let mutable q1 = p
    p.as = ABNE
    p.from.type = obj::TYPE_REG
    p.from.reg = REG_R1
    p.to.type = obj::TYPE_BRANCH
    p.mark |= BRANCH
    p = obj::appendp(p, c.newprog)
    p.as = mov
    p.from.type = obj::TYPE_REG
    p.from.reg = REGLINK
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R3
    if q != nil {
        q.to.set_target(p)
        p.mark |= LABEL
    }
    p = c.ctxt.emit_entry_stack_map(c.cursym, p, c.newprog)
    p = obj::appendp(p, c.newprog)
    p.as = AJAL
    p.to.type = obj::TYPE_BRANCH
    if c.cursym.attribute.c_func() {
        p.to.sym = c.ctxt.lookup("runtime.morestackc")
    } else if not c.cursym.func().text.from.sym.attribute.need_ctxt() {
        p.to.sym = c.ctxt.lookup("runtime.morestack_noctxt")
    } else {
        p.to.sym = c.ctxt.lookup("runtime.morestack")
    }
    p.mark |= BRANCH
    p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
    p = obj::appendp(p, c.newprog)
    p.as = AJMP
    p.to.type = obj::TYPE_BRANCH
    p.to.set_target(start_pred.link)
    start_pred.link.mark |= LABEL
    p.mark |= BRANCH
    p = obj::appendp(p, c.newprog)
    p.as = obj::ANOP
    q1.to.set_target(p)
    return p
}

function (c: &Ctxt0).addnop(mutable p: &obj::Prog) {
    let mutable q = c.newprog()
    q.as = ANOOP
    q.pos = p.pos
    q.link = p.link
    p.link = q
}

export const E_HILO = 1 << 0

export const E_FCR = 1 << 1

export const E_MCR = 1 << 2

export const E_MEM = 1 << 3

export const E_MEMSP = 1 << 4

export const E_MEMSB = 1 << 5

export const ANYMEM = E_MEM | E_MEMSP | E_MEMSB

// DELAY = LOAD|BRANCH|FCMP
export const DELAY = BRANCH

export struct Dep {
    ireg: uint32,
    freg: uint32,
    cc: uint32,
}

export struct Sch {
    p: obj::Prog,
    set: Dep,
    used: Dep,
    soffset: int32,
    size: uint8,
    nop: uint8,
    comp: boolean,
}

function (mutable c: &Ctxt0).sched(p0: &obj::Prog, pe: &obj::Prog) {
    let sch: [Sch; NSCHED] = ([Sch; 20])::zero()
    let mutable s = sch[..]
    {
        let mutable p = p0
        loop {
            s[0].p = *p
            c.markregused(&s[0])
            if p == pe {
                break
            }
            s = s[1..]
            p = p.link
        }
    }
    let se = s
    {
        let mutable i = sch.capacity() - se.capacity()
        while i >= 0 {
            s = sch[i..]
            if s[0].p.mark & DELAY == 0 {
                i -= 1
                continue
            }
            if -s.capacity() < -se.capacity() {
                if not conflict(&s[0], &s[1]) {
                    i -= 1
                    continue
                }
            }
            let mutable t: [Sch] = nil
            let mutable j: integer = 0
            {
                j = sch.capacity() - s.capacity() - 1
                while j >= 0 {
                    t = sch[j..]
                    if t[0].comp {
                        if s[0].p.mark & BRANCH != 0 {
                            j -= 1
                            continue
                        }
                    }
                    if t[0].p.mark & DELAY != 0 {
                        if -s.capacity() >= -se.capacity() or conflict(&t[0], &s[1]) {
                            j -= 1
                            continue
                        }
                    }
                    {
                        let mutable u = t[1..]
                        while -u.capacity() <= -s.capacity() {
                            if c.depend(&u[0], &t[0]) {
                                u = u[1..]
                                continue
                            }
                            u = u[1..]
                        }
                    }
                    jump 'out2
                    j -= 1
                }
            }
            if s[0].p.mark & BRANCH != 0 {
                s[0].nop = 1
            }
            i -= 1
            continue
            label 'out2:
            let stmp = t[0]
            t[..<i - j].copy_from(t[1..<i - j + 1])
            s[0] = stmp
            if t[i - j - 1].p.mark & BRANCH != 0 {
                t[i - j - 1].p.spadj += t[i - j].p.spadj
                t[i - j].p.spadj = 0
            }
            i -= 1
            i -= 1
        }
    }
    let mutable p: &obj::Prog = nil
    let mutable q: &obj::Prog = nil
    {
        (s, p) = (sch[..], p0)
        while -s.capacity() <= -se.capacity() {
            q = p.link
            if q != s[0].p.link {
                *p = s[0].p
                p.link = q
            }
            while s[0].nop != 0 {
                s[0].nop -= 1
                c.addnop(p)
            }
            (s, p) = (s[1..], q)
        }
    }
}

function (mutable c: &Ctxt0).markregused(mutable s: &Sch) {
    let mutable p = &s.p
    s.comp = c.compound(p)
    s.nop = 0
    if s.comp {
        s.set.ireg |= 1 << (REGTMP - REG_R0)
        s.used.ireg |= 1 << (REGTMP - REG_R0)
    }
    let mutable ar = 0
    let mutable ad = 0
    let mutable ld = 0
    let mutable sz = 20
    when p.as is {
        obj::ATEXT => {
            c.autosize = (p.to.offset + 8) as int32
            ad = 1
        }
        AJAL => {
            let mutable r = p.reg
            if r == 0 {
                r = REGLINK
            }
            s.set.ireg |= 1 << ((r - REG_R0) as uint)
            ar = 1
            ad = 1
        }
        ABGEZAL | ABLTZAL => {
            s.set.ireg |= 1 << (REGLINK - REG_R0)
            {
                ar = 1
                ad = 1
            }
        }
        ABEQ | ABGEZ | ABGTZ | ABLEZ | ABLTZ | ABNE => {
            ar = 1
            ad = 1
        }
        ABFPT | ABFPF => {
            ad = 1
            s.used.cc |= E_FCR
        }
        ACMPEQD | ACMPEQF | ACMPGED | ACMPGEF | ACMPGTD | ACMPGTF => {
            ar = 1
            s.set.cc |= E_FCR
            p.mark |= FCMP
        }
        AJMP => {
            ar = 1
            ad = 1
        }
        AMOVB | AMOVBU => {
            sz = 1
            ld = 1
        }
        AMOVH | AMOVHU => {
            sz = 2
            ld = 1
        }
        AMOVF | AMOVW | AMOVWL | AMOVWR => {
            sz = 4
            ld = 1
        }
        AMOVD | AMOVV | AMOVVL | AMOVVR => {
            sz = 8
            ld = 1
        }
        ADIV | ADIVU | AMUL | AMULU | AREM | AREMU | ADIVV | ADIVVU | AMULV | AMULVU | AREMV | AREMVU => {
            s.set.cc = E_HILO
            {
                if p.reg == 0 {
                    if p.to.type == obj::TYPE_REG {
                        p.reg = p.to.reg
                    }
                }
            }
        }
        AADD | AADDU | AADDV | AADDVU | AAND | ANOR | AOR | ASGT | ASGTU | ASLL | ASRA | ASRL | ASLLV | ASRAV | ASRLV | ASUB | ASUBU | ASUBV | ASUBVU | AXOR | AADDD | AADDF | AADDW | ASUBD | ASUBF | ASUBW | AMULF | AMULD | AMULW | ADIVF | ADIVD | ADIVW => {
            if p.reg == 0 {
                if p.to.type == obj::TYPE_REG {
                    p.reg = p.to.reg
                }
            }
        }
    }
    let mutable cls = p.to.class as integer
    if cls == 0 {
        cls = c.aclass(&p.to) + 1
        p.to.class = cls as int8
    }
    cls -= 1
    when cls is {
        C_ZCON | C_SCON | C_ADD0_CON | C_AND0_CON | C_ADDCON | C_ANDCON | C_UCON | C_LCON | C_NONE | C_SBRA | C_LBRA | C_ADDR | C_TEXTSIZE => {
            break
        }
        C_HI | C_LO => {
            s.set.cc |= E_HILO
        }
        C_FCREG => {
            s.set.cc |= E_FCR
        }
        C_MREG => {
            s.set.cc |= E_MCR
        }
        C_ZOREG | C_SOREG | C_LOREG => {
            cls = p.to.reg as integer
            s.used.ireg |= 1 << ((cls - REG_R0) as uint)
            if ad != 0 {
                break
            }
            s.size = sz as uint8
            s.soffset = c.regoff(&p.to)
            let mutable m = ANYMEM as uint32
            if cls == REGSB {
                m = E_MEMSB
            }
            if cls == REGSP {
                m = E_MEMSP
            }
            if ar != 0 {
                s.used.cc |= m
            } else {
                s.set.cc |= m
            }
        }
        C_SACON | C_LACON => {
            s.used.ireg |= 1 << (REGSP - REG_R0)
        }
        C_SECON | C_LECON => {
            s.used.ireg |= 1 << (REGSB - REG_R0)
        }
        C_REG => {
            if ar != 0 {
                s.used.ireg |= 1 << ((p.to.reg - REG_R0) as uint)
            } else {
                s.set.ireg |= 1 << ((p.to.reg - REG_R0) as uint)
            }
        }
        C_FREG => {
            if ar != 0 {
                s.used.freg |= 1 << ((p.to.reg - REG_F0) as uint)
            } else {
                s.set.freg |= 1 << ((p.to.reg - REG_F0) as uint)
            }
            if ld != 0 and p.from.type == obj::TYPE_REG {
                p.mark |= LOAD
            }
        }
        C_SAUTO | C_LAUTO => {
            s.used.ireg |= 1 << (REGSP - REG_R0)
            if ad != 0 {
                break
            }
            s.size = sz as uint8
            s.soffset = c.regoff(&p.to)
            if ar != 0 {
                s.used.cc |= E_MEMSP
            } else {
                s.set.cc |= E_MEMSP
            }
        }
        C_SEXT | C_LEXT => {
            s.used.ireg |= 1 << (REGSB - REG_R0)
            if ad != 0 {
                break
            }
            s.size = sz as uint8
            s.soffset = c.regoff(&p.to)
            if ar != 0 {
                s.used.cc |= E_MEMSB
            } else {
                s.set.cc |= E_MEMSB
            }
        }
        _ => {
            fmt::printf("unknown class %d %v\n", cls, p)
        }
    }
    cls = p.from.class as integer
    if cls == 0 {
        cls = c.aclass(&p.from) + 1
        p.from.class = cls as int8
    }
    cls -= 1
    when cls is {
        C_ZCON | C_SCON | C_ADD0_CON | C_AND0_CON | C_ADDCON | C_ANDCON | C_UCON | C_LCON | C_NONE | C_SBRA | C_LBRA | C_ADDR | C_TEXTSIZE => {
            break
        }
        C_HI | C_LO => {
            s.used.cc |= E_HILO
        }
        C_FCREG => {
            s.used.cc |= E_FCR
        }
        C_MREG => {
            s.used.cc |= E_MCR
        }
        C_ZOREG | C_SOREG | C_LOREG => {
            cls = p.from.reg as integer
            s.used.ireg |= 1 << ((cls - REG_R0) as uint)
            if ld != 0 {
                p.mark |= LOAD
            }
            s.size = sz as uint8
            s.soffset = c.regoff(&p.from)
            let mutable m = ANYMEM as uint32
            if cls == REGSB {
                m = E_MEMSB
            }
            if cls == REGSP {
                m = E_MEMSP
            }
            s.used.cc |= m
        }
        C_SACON | C_LACON => {
            cls = p.from.reg as integer
            if cls == 0 {
                cls = REGSP
            }
            s.used.ireg |= 1 << ((cls - REG_R0) as uint)
        }
        C_SECON | C_LECON => {
            s.used.ireg |= 1 << (REGSB - REG_R0)
        }
        C_REG => {
            s.used.ireg |= 1 << ((p.from.reg - REG_R0) as uint)
        }
        C_FREG => {
            s.used.freg |= 1 << ((p.from.reg - REG_F0) as uint)
            if ld != 0 and p.to.type == obj::TYPE_REG {
                p.mark |= LOAD
            }
        }
        C_SAUTO | C_LAUTO => {
            s.used.ireg |= 1 << (REGSP - REG_R0)
            if ld != 0 {
                p.mark |= LOAD
            }
            if ad != 0 {
                break
            }
            s.size = sz as uint8
            s.soffset = c.regoff(&p.from)
            s.used.cc |= E_MEMSP
        }
        C_SEXT => {
        }
        C_LEXT => {
            s.used.ireg |= 1 << (REGSB - REG_R0)
            if ld != 0 {
                p.mark |= LOAD
            }
            if ad != 0 {
                break
            }
            s.size = sz as uint8
            s.soffset = c.regoff(&p.from)
            s.used.cc |= E_MEMSB
        }
        _ => {
            fmt::printf("unknown class %d %v\n", cls, p)
        }
    }
    cls = p.reg as integer
    if cls != 0 {
        if REG_F0 <= cls and cls <= REG_F31 {
            s.used.freg |= 1 << ((cls - REG_F0) as uint)
        } else {
            s.used.ireg |= 1 << ((cls - REG_R0) as uint)
        }
    }
    s.set.ireg &= ~((1 << (REGZERO - REG_R0)) as uint32)
}

// test to see if two instructions can be
// interchanged without changing semantics
function (mutable c: &Ctxt0).depend(mutable sa: &Sch, mutable sb: &Sch) -> boolean {
    if sa.set.ireg & (sb.set.ireg | sb.used.ireg) != 0 {
        return true
    }
    if sb.set.ireg & sa.used.ireg != 0 {
        return true
    }
    if sa.set.freg & (sb.set.freg | sb.used.freg) != 0 {
        return true
    }
    if sb.set.freg & sa.used.freg != 0 {
        return true
    }
    if sa.used.cc & sb.used.cc & E_MEM != 0 {
        if sa.p.reg == sb.p.reg {
            if c.regoff(&sa.p.from) == c.regoff(&sb.p.from) {
                return true
            }
        }
    }
    let mutable x = (sa.set.cc & (sb.set.cc | sb.used.cc)) | (sb.set.cc & sa.used.cc)
    if x != 0 {
        if x != E_MEMSP and x != E_MEMSB {
            return true
        }
        x = sa.set.cc | sb.set.cc | sa.used.cc | sb.used.cc
        if x & E_MEM != 0 {
            return true
        }
        if offoverlap(sa, sb) {
            return true
        }
    }
    return false
}

function offoverlap(sa: &Sch, sb: &Sch) -> boolean {
    if sa.soffset < sb.soffset {
        if sa.soffset + (sa.size as int32) > sb.soffset {
            return true
        }
        return false
    }
    if sb.soffset + (sb.size as int32) > sa.soffset {
        return true
    }
    return false
}

// test 2 adjacent instructions
// and find out if inserted instructions
// are desired to prevent stalls.
function conflict(sa: &Sch, sb: &Sch) -> boolean {
    if sa.set.ireg & sb.used.ireg != 0 {
        return true
    }
    if sa.set.freg & sb.used.freg != 0 {
        return true
    }
    if sa.set.cc & sb.used.cc != 0 {
        return true
    }
    return false
}

function (mutable c: &Ctxt0).compound(p: &obj::Prog) -> boolean {
    let o = c.oplook(p)
    if o.size != 4 {
        return true
    }
    if p.to.type == obj::TYPE_REG and p.to.reg == REGSB {
        return true
    }
    return false
}

export let linkmips64 = obj::LinkArch {
    arch: sys::arch_mips64,
    init: buildop,
    preprocess: preprocess,
    assemble: span0,
    progedit: progedit,
    dwarf_registers: mipsdwarf_registers,
}

export let linkmips64le = obj::LinkArch {
    arch: sys::arch_mips64_le,
    init: buildop,
    preprocess: preprocess,
    assemble: span0,
    progedit: progedit,
    dwarf_registers: mipsdwarf_registers,
}

export let linkmips = obj::LinkArch {
    arch: sys::arch_mips,
    init: buildop,
    preprocess: preprocess,
    assemble: span0,
    progedit: progedit,
    dwarf_registers: mipsdwarf_registers,
}

export let linkmipsle = obj::LinkArch {
    arch: sys::arch_mipsle,
    init: buildop,
    preprocess: preprocess,
    assemble: span0,
    progedit: progedit,
    dwarf_registers: mipsdwarf_registers,
}
