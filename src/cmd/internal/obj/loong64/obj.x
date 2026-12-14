// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/loong64/obj.go
module loong64

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys
import internal.abi
import log
import math

function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    when p.as is {
        AJMP | AJAL | ARET => {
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
                if math::float64bits(f64) == 0 {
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
    }
    when p.as is {
        ASUB => {
            if p.from.type == obj::TYPE_CONST {
                p.from.offset = -p.from.offset
                p.as = AADD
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
    if ctxt.flag_dynlink {
        rewrite_to_use_got(ctxt, p, newprog)
    }
}

function rewrite_to_use_got(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    if p.from.type == obj::TYPE_ADDR and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.as != AMOVV {
            ctxt.diag("do not know how to handle TYPE_ADDR in %v with -shared", p)
        }
        if p.to.type != obj::TYPE_REG {
            ctxt.diag("do not know how to handle LEAQ-type insn to non-register in %v with -shared", p)
        }
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        if p.from.offset != 0 {
            let mutable q = obj::appendp(p, newprog)
            q.as = AADDV
            q.from.type = obj::TYPE_CONST
            q.from.offset = p.from.offset
            q.to = p.to
            p.from.offset = 0
        }
    }
    if p.get_from3() != nil and p.get_from3().name == obj::NAME_EXTERN {
        ctxt.diag("don't know how to handle %v with -shared", p)
    }
    let mutable source: &obj::Addr = nil
    if p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.to.name == obj::NAME_EXTERN and not p.to.sym.attribute.local() {
            ctxt.diag("cannot handle NAME_EXTERN on both sides in %v with -shared", p)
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
        ctxt.diag("don't know how to handle %v with -shared", p)
    }
    let mutable p1 = obj::appendp(p, newprog)
    let mutable p2 = obj::appendp(p1, newprog)
    p1.as = AMOVV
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
    let mutable c = Ctxt0 { ctxt: ctxt, newprog: newprog, cursym: cursym }
    let mutable p = c.cursym.func().text
    let textstksiz = p.to.offset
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
                ASYSCALL | AWORD => {
                    p.mark |= LABEL | SYNC
                }
                ANOR => {
                    if p.to.type == obj::TYPE_REG {
                        if p.to.reg == REGZERO {
                            p.mark |= LABEL | SYNC
                        }
                    }
                }
                AJAL => {
                    c.cursym.func().text.mark &= ~(LEAF as uint16)
                    {
                        p.mark |= BRANCH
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
                AJMP | ABEQ | ABGEU | ABLTU | ABLTZ | ABNE | ABFPT | ABFPF => {
                    p.mark |= BRANCH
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
    add = AADDV
    mov = AMOVV
    let mutable q: &obj::Prog = nil
    let mutable q1: &obj::Prog = nil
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
                    if autosize & 4 != 0 {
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
                        q.pos = q.pos.with_xlogue(src::POS_PROLOGUE_END)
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
                            q.to.offset = 0
                            q.to.reg = ret_reg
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
                AADD | AADDV | AADDVU => {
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
}

function (mutable c: &Ctxt0).stacksplit(mutable p: &obj::Prog, framesize: int32) -> &obj::Prog {
    let mutable mov: obj::As = 0
    let mutable add: obj::As = 0
    add = AADDV
    mov = AMOVV
    if c.ctxt.flag_maymorestack != "" {
        let frame_size = 2 * c.ctxt.arch.arch.ptr_size
        p = c.ctxt.start_unsafe_point(p, c.newprog)
        p = c.cursym.func().spill_register_args(p, c.newprog)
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
        p = c.cursym.func().unspill_register_args(p, c.newprog)
        p = c.ctxt.end_unsafe_point(p, c.newprog, -1)
    }
    let start_pred = p
    p = obj::appendp(p, c.newprog)
    p.as = mov
    p.from.type = obj::TYPE_MEM
    p.from.reg = REGG
    p.from.offset = 2 * (c.ctxt.arch.arch.ptr_size as int64)
    if c.cursym.attribute.c_func() {
        p.from.offset = 3 * (c.ctxt.arch.arch.ptr_size as int64)
    }
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R20
    p = c.ctxt.start_unsafe_point(p, c.newprog)
    let mutable q: &obj::Prog = nil
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, c.newprog)
        p.as = ASGTU
        p.from.type = obj::TYPE_REG
        p.from.reg = REGSP
        p.reg = REG_R20
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R20
    } else {
        let offset = (framesize as int64) - abi::STACK_SMALL
        if framesize > abi::STACK_BIG {
            p = obj::appendp(p, c.newprog)
            p.as = ASGTU
            p.from.type = obj::TYPE_CONST
            p.from.offset = offset
            p.reg = REGSP
            p.to.type = obj::TYPE_REG
            p.to.reg = REG_R24
            p = obj::appendp(p, c.newprog)
            q = p
            p.as = ABNE
            p.from.type = obj::TYPE_REG
            p.from.reg = REG_R24
            p.to.type = obj::TYPE_BRANCH
            p.mark |= BRANCH
        }
        p = obj::appendp(p, c.newprog)
        p.as = add
        p.from.type = obj::TYPE_CONST
        p.from.offset = -offset
        p.reg = REGSP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R24
        p = obj::appendp(p, c.newprog)
        p.as = ASGTU
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_R24
        p.reg = REG_R20
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_R20
    }
    p = obj::appendp(p, c.newprog)
    let mutable q1 = p
    p.as = ABEQ
    p.from.type = obj::TYPE_REG
    p.from.reg = REG_R20
    p.to.type = obj::TYPE_BRANCH
    p.mark |= BRANCH
    let end = c.ctxt.end_unsafe_point(p, c.newprog, -1)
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
    q1.to.set_target(pcdata)
    p = c.cursym.func().spill_register_args(pcdata, c.newprog)
    p = obj::appendp(p, c.newprog)
    p.as = mov
    p.from.type = obj::TYPE_REG
    p.from.reg = REGLINK
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_R31
    if q != nil {
        q.to.set_target(p)
        p.mark |= LABEL
    }
    let mutable call = obj::appendp(p, c.newprog)
    call.as = AJAL
    call.to.type = obj::TYPE_BRANCH
    if c.cursym.attribute.c_func() {
        call.to.sym = c.ctxt.lookup("runtime.morestackc")
    } else if not c.cursym.func().text.from.sym.attribute.need_ctxt() {
        call.to.sym = c.ctxt.lookup("runtime.morestack_noctxt")
    } else {
        call.to.sym = c.ctxt.lookup("runtime.morestack")
    }
    call.mark |= BRANCH
    pcdata = c.ctxt.end_unsafe_point(call, c.newprog, -1)
    let unspill = c.cursym.func().unspill_register_args(pcdata, c.newprog)
    let mutable jmp = obj::appendp(unspill, c.newprog)
    jmp.as = AJMP
    jmp.to.type = obj::TYPE_BRANCH
    jmp.to.set_target(start_pred.link)
    jmp.spadj = +framesize
    return end
}

export let linkloong64 = obj::LinkArch {
    arch: sys::arch_loong64,
    init: buildop,
    preprocess: preprocess,
    assemble: span0,
    progedit: progedit,
    dwarf_registers: loong64_dwarf_registers,
}
