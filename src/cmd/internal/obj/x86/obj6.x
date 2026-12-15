// Inferno utils/6l/pass.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/pass.c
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

// X 0.0.1 — src/cmd/internal/obj/x86/obj6.x
module x86

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys
import internal.abi
import log
import math
import path
import strings

export function can_use1_insn_tls(ctxt: &obj::Link) -> boolean {
    if is_android {
        return false
    }
    if ctxt.arch.arch.family == sys::I386 {
        when ctxt.headtype is {
            objabi::HLINUX | objabi::HPLAN9 | objabi::HWINDOWS => {
                return false
            }
        }
        return true
    }
    when ctxt.headtype is {
        objabi::HPLAN9 | objabi::HWINDOWS => {
            return false
        }
        objabi::HLINUX | objabi::HFREEBSD => {
            return not ctxt.flag_shared
        }
    }
    return true
}

function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    if can_use1_insn_tls(ctxt) {
        if (p.as == AMOVQ or p.as == AMOVL) and p.from.type == obj::TYPE_REG and p.from.reg == REG_TLS and p.to.type == obj::TYPE_REG and REG_AX <= p.to.reg and p.to.reg <= REG_R15 and ctxt.headtype != objabi::HSOLARIS {
            obj::nopout(p)
        }
        if p.from.type == obj::TYPE_MEM and p.from.index == REG_TLS and REG_AX <= p.from.reg and p.from.reg <= REG_R15 {
            p.from.reg = REG_TLS
            p.from.scale = 0
            p.from.index = REG_NONE
        }
        if p.to.type == obj::TYPE_MEM and p.to.index == REG_TLS and REG_AX <= p.to.reg and p.to.reg <= REG_R15 {
            p.to.reg = REG_TLS
            p.to.scale = 0
            p.to.index = REG_NONE
        }
    } else {
        if (p.as == AMOVQ or p.as == AMOVL) and p.from.type == obj::TYPE_MEM and p.from.reg == REG_TLS and p.to.type == obj::TYPE_REG and REG_AX <= p.to.reg and p.to.reg <= REG_R15 {
            let mutable q = obj::appendp(p, newprog)
            q.as = p.as
            q.from = p.from
            q.from.type = obj::TYPE_MEM
            q.from.reg = p.to.reg
            q.from.index = REG_TLS
            q.from.scale = 2
            q.to = p.to
            p.from.type = obj::TYPE_REG
            p.from.reg = REG_TLS
            p.from.index = REG_NONE
            p.from.offset = 0
        }
    }
    if (is_android or ctxt.headtype == objabi::HWINDOWS) and (p.as == AMOVQ or p.as == AMOVL) and p.from.type == obj::TYPE_REG and p.from.reg == REG_TLS and p.to.type == obj::TYPE_REG and REG_AX <= p.to.reg and p.to.reg <= REG_R15 {
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_EXTERN
        p.from.reg = REG_NONE
        p.from.sym = ctxt.lookup("runtime.tls_g")
        p.from.index = REG_NONE
        if ctxt.headtype == objabi::HWINDOWS {
            let mutable q = obj::appendp(p, newprog)
            q.as = p.as
            q.from = obj::Addr {}
            q.from.type = obj::TYPE_MEM
            q.from.reg = p.to.reg
            if ctxt.arch.arch.family == sys::AMD64 {
                q.from.index = REG_GS
            } else {
                q.from.index = REG_FS
            }
            q.from.scale = 1
            q.from.offset = 0
            q.to = p.to
        }
    }
    if (ctxt.headtype == objabi::HWINDOWS and ctxt.arch.arch.family == sys::AMD64) or ctxt.headtype == objabi::HPLAN9 {
        if p.from.scale == 1 and p.from.index == REG_TLS {
            p.from.scale = 2
        }
        if p.to.scale == 1 and p.to.index == REG_TLS {
            p.to.scale = 2
        }
    }
    when p.as is {
        ACMPPD | ACMPPS | ACMPSD | ACMPSS => {
            if p.to.type == obj::TYPE_MEM and p.to.name == obj::NAME_NONE and p.to.reg == REG_NONE and p.to.index == REG_NONE and p.to.sym == nil {
                p.to.type = obj::TYPE_CONST
            }
        }
    }
    when p.as is {
        obj::ACALL | obj::AJMP | obj::ARET => {
            if p.to.type == obj::TYPE_MEM and (p.to.name == obj::NAME_EXTERN or p.to.name == obj::NAME_STATIC) and p.to.sym != nil {
                p.to.type = obj::TYPE_BRANCH
            }
        }
    }
    if p.from.type == obj::TYPE_ADDR and (ctxt.arch.arch.family == sys::AMD64 or (p.from.name != obj::NAME_EXTERN and p.from.name != obj::NAME_STATIC)) {
        when p.as is {
            AMOVL => {
                p.as = ALEAL
                p.from.type = obj::TYPE_MEM
            }
            AMOVQ => {
                p.as = ALEAQ
                p.from.type = obj::TYPE_MEM
            }
        }
    }
    when p.as is {
        AMOVSS | AVMOVSS => {
            if p.from.type == obj::TYPE_FCONST {
                {
                    let f = assert_as<float>(p.from.val)
                    if math::float64bits(f) == 0 {
                        if p.to.type == obj::TYPE_REG and REG_X0 <= p.to.reg and p.to.reg <= REG_X15 {
                            p.as = AXORPS
                            p.from = p.to
                            break
                        }
                    }
                }
            }
            {
                if p.from.type == obj::TYPE_FCONST {
                    let f32 = assert_as<float>(p.from.val) as float32
                    p.from.type = obj::TYPE_MEM
                    p.from.name = obj::NAME_EXTERN
                    p.from.sym = ctxt.float32_sym(f32)
                    p.from.offset = 0
                }
            }
        }
        AFMOVF | AFADDF | AFSUBF | AFSUBRF | AFMULF | AFDIVF | AFDIVRF | AFCOMF | AFCOMFP | AADDSS | ASUBSS | AMULSS | ADIVSS | ACOMISS | AUCOMISS => {
            if p.from.type == obj::TYPE_FCONST {
                let f32 = assert_as<float>(p.from.val) as float32
                p.from.type = obj::TYPE_MEM
                p.from.name = obj::NAME_EXTERN
                p.from.sym = ctxt.float32_sym(f32)
                p.from.offset = 0
            }
        }
        AMOVSD | AVMOVSD => {
            if p.from.type == obj::TYPE_FCONST {
                {
                    let f = assert_as<float>(p.from.val)
                    if math::float64bits(f) == 0 {
                        if p.to.type == obj::TYPE_REG and REG_X0 <= p.to.reg and p.to.reg <= REG_X15 {
                            p.as = AXORPS
                            p.from = p.to
                            break
                        }
                    }
                }
            }
            {
                if p.from.type == obj::TYPE_FCONST {
                    let f64 = assert_as<float>(p.from.val)
                    p.from.type = obj::TYPE_MEM
                    p.from.name = obj::NAME_EXTERN
                    p.from.sym = ctxt.float64_sym(f64)
                    p.from.offset = 0
                }
            }
        }
        AFMOVD | AFADDD | AFSUBD | AFSUBRD | AFMULD | AFDIVD | AFDIVRD | AFCOMD | AFCOMDP | AADDSD | ASUBSD | AMULSD | ADIVSD | ACOMISD | AUCOMISD => {
            if p.from.type == obj::TYPE_FCONST {
                let f64 = assert_as<float>(p.from.val)
                p.from.type = obj::TYPE_MEM
                p.from.name = obj::NAME_EXTERN
                p.from.sym = ctxt.float64_sym(f64)
                p.from.offset = 0
            }
        }
    }
    if ctxt.flag_dynlink {
        rewrite_to_use_got(ctxt, p, newprog)
    }
    if ctxt.flag_shared and ctxt.arch.arch.family == sys::I386 {
        rewrite_to_pcrel(ctxt, p, newprog)
    }
}

// Rewrite p, if necessary, to access global data via the global offset table.
function rewrite_to_use_got(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    let mutable lea: obj::As = 0
    let mutable mov: obj::As = 0
    let mutable reg: int16 = 0
    if ctxt.arch.arch.family == sys::AMD64 {
        lea = ALEAQ
        mov = AMOVQ
        reg = REG_R15
    } else {
        lea = ALEAL
        mov = AMOVL
        reg = REG_CX
        if p.as == ALEAL and p.to.reg != p.from.reg and p.to.reg != p.from.index {
            reg = p.to.reg
        }
    }
    if p.as == obj::ADUFFCOPY or p.as == obj::ADUFFZERO {
        let mutable sym: &obj::LSym = nil
        if p.as == obj::ADUFFZERO {
            sym = ctxt.lookup_abi("runtime.duffzero", obj::ABI_INTERNAL)
        } else {
            sym = ctxt.lookup_abi("runtime.duffcopy", obj::ABI_INTERNAL)
        }
        let offset = p.to.offset
        p.as = mov
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        p.from.sym = sym
        p.to.type = obj::TYPE_REG
        p.to.reg = reg
        p.to.offset = 0
        p.to.sym = nil
        let mutable p1 = obj::appendp(p, newprog)
        p1.as = lea
        p1.from.type = obj::TYPE_MEM
        p1.from.offset = offset
        p1.from.reg = reg
        p1.to.type = obj::TYPE_REG
        p1.to.reg = reg
        let mutable p2 = obj::appendp(p1, newprog)
        p2.as = obj::ACALL
        p2.to.type = obj::TYPE_REG
        p2.to.reg = reg
    }
    if p.as == lea and p.from.type == obj::TYPE_MEM and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        p.as = mov
        p.from.type = obj::TYPE_ADDR
    }
    if p.from.type == obj::TYPE_ADDR and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        let mutable cmplxdest = false
        let p_as = p.as
        let mutable dest = obj::Addr {}
        if p.to.type != obj::TYPE_REG or p_as != mov {
            if ctxt.arch.arch.family == sys::AMD64 {
                ctxt.diag("do not know how to handle LEA-type insn to non-register in %v with -dynlink", p)
            }
            cmplxdest = true
            dest = p.to
            p.as = mov
            p.to.type = obj::TYPE_REG
            p.to.reg = reg
            p.to.sym = nil
            p.to.name = obj::NAME_NONE
        }
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        let mutable q = p
        if p.from.offset != 0 {
            q = obj::appendp(p, newprog)
            q.as = lea
            q.from.type = obj::TYPE_MEM
            q.from.reg = p.to.reg
            q.from.offset = p.from.offset
            q.to = p.to
            p.from.offset = 0
        }
        if cmplxdest {
            q = obj::appendp(q, newprog)
            q.as = p_as
            q.to = dest
            q.from.type = obj::TYPE_REG
            q.from.reg = reg
        }
    }
    let mutable from3 = p.get_from3()
    for i in 0..<p.rest_args.length() {
        let mutable a = &p.rest_args[i].addr
        if a != from3 and a.name == obj::NAME_EXTERN and not a.sym.attribute.local() {
            ctxt.diag("don't know how to handle %v with -dynlink", p)
        }
    }
    let mutable source: &obj::Addr = nil
    if p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.to.name == obj::NAME_EXTERN and not p.to.sym.attribute.local() {
            ctxt.diag("cannot handle NAME_EXTERN on both sides in %v with -dynlink", p)
        }
        if from3 != nil and from3.name == obj::NAME_EXTERN and not from3.sym.attribute.local() {
            ctxt.diag("cannot handle NAME_EXTERN on multiple operands in %v with -dynlink", p)
        }
        source = &p.from
    } else if p.to.name == obj::NAME_EXTERN and not p.to.sym.attribute.local() {
        if from3 != nil and from3.name == obj::NAME_EXTERN and not from3.sym.attribute.local() {
            ctxt.diag("cannot handle NAME_EXTERN on multiple operands in %v with -dynlink", p)
        }
        source = &p.to
    } else if from3 != nil and from3.name == obj::NAME_EXTERN and not from3.sym.attribute.local() {
        source = from3
    } else {
        return
    }
    if p.as == obj::ACALL {
        if ctxt.arch.arch.family == sys::AMD64 or (p.to.sym != nil and p.to.sym.attribute.local()) or p.reg_to2 != 0 {
            return
        }
        let mutable p1 = obj::appendp(p, newprog)
        let mutable p2 = obj::appendp(p1, newprog)
        p1.as = ALEAL
        p1.from.type = obj::TYPE_MEM
        p1.from.name = obj::NAME_STATIC
        p1.from.sym = ctxt.lookup("_GLOBAL_OFFSET_TABLE_")
        p1.to.type = obj::TYPE_REG
        p1.to.reg = REG_BX
        p2.as = p.as
        p2.scond = p.scond
        p2.from = p.from
        if p.rest_args != nil {
            p2.rest_args = p2.rest_args.extend(p.rest_args)
        }
        p2.reg = p.reg
        p2.to = p.to
        p2.to.type = obj::TYPE_MEM
        p2.reg_to2 = 1
        obj::nopout(p)
        return
    }
    if p.as == obj::ATEXT or p.as == obj::AFUNCDATA or p.as == obj::ARET or p.as == obj::AJMP {
        return
    }
    if source.type != obj::TYPE_MEM {
        ctxt.diag("don't know how to handle %v with -dynlink", p)
    }
    let mutable p1 = obj::appendp(p, newprog)
    let mutable p2 = obj::appendp(p1, newprog)
    p1.as = mov
    p1.from.type = obj::TYPE_MEM
    p1.from.sym = source.sym
    p1.from.name = obj::NAME_GOTREF
    p1.to.type = obj::TYPE_REG
    p1.to.reg = reg
    p2.as = p.as
    p2.from = p.from
    p2.to = p.to
    p2.rest_args = p.rest_args
    if p.from.name == obj::NAME_EXTERN {
        p2.from.reg = reg
        p2.from.name = obj::NAME_NONE
        p2.from.sym = nil
    } else if p.to.name == obj::NAME_EXTERN {
        p2.to.reg = reg
        p2.to.name = obj::NAME_NONE
        p2.to.sym = nil
    } else if p.get_from3() != nil and p.get_from3().name == obj::NAME_EXTERN {
        from3 = p2.get_from3()
        from3.reg = reg
        from3.name = obj::NAME_NONE
        from3.sym = nil
    } else {
        return
    }
    obj::nopout(p)
}

function rewrite_to_pcrel(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    if p.reg_to2 != 0 {
        return
    }
    if p.as == obj::ATEXT or p.as == obj::AFUNCDATA or p.as == obj::ACALL or p.as == obj::ARET or p.as == obj::AJMP {
        return
    }
    let is_name = function(a: &obj::Addr) -> boolean {
        if a.sym == nil or (a.type != obj::TYPE_MEM and a.type != obj::TYPE_ADDR) or a.reg != 0 {
            return false
        }
        if a.sym.type == objabi::STLSBSS {
            return false
        }
        return a.name == obj::NAME_EXTERN or a.name == obj::NAME_STATIC or a.name == obj::NAME_GOTREF
    }
    if is_name(&p.from) and p.from.type == obj::TYPE_ADDR {
        if p.to.type != obj::TYPE_REG {
            let mutable q = obj::appendp(p, newprog)
            q.as = p.as
            q.from.type = obj::TYPE_REG
            q.from.reg = REG_CX
            q.to = p.to
            p.as = AMOVL
            p.to.type = obj::TYPE_REG
            p.to.reg = REG_CX
            p.to.sym = nil
            p.to.name = obj::NAME_NONE
        }
    }
    if not is_name(&p.from) and not is_name(&p.to) and (p.get_from3() == nil or not is_name(p.get_from3())) {
        return
    }
    let mutable dst: int16 = REG_CX
    if (p.as == ALEAL or p.as == AMOVL) and p.to.reg != p.from.reg and p.to.reg != p.from.index {
        dst = p.to.reg
    }
    let mutable q = obj::appendp(p, newprog)
    q.reg_to2 = 1
    let mutable r = obj::appendp(q, newprog)
    r.reg_to2 = 1
    q.as = obj::ACALL
    let thunkname = "__x86.get_pc_thunk." + strings::to_lower(rconv(dst as integer))
    q.to.sym = ctxt.lookup_init(thunkname, function(mutable s: &obj::LSym) {
        s.attribute.set(obj::ATTR_LOCAL, true)
    })
    q.to.type = obj::TYPE_MEM
    q.to.name = obj::NAME_EXTERN
    r.as = p.as
    r.scond = p.scond
    r.from = p.from
    r.rest_args = p.rest_args
    r.reg = p.reg
    r.to = p.to
    if is_name(&p.from) {
        r.from.reg = dst
    }
    if is_name(&p.to) {
        r.to.reg = dst
    }
    if p.get_from3() != nil and is_name(p.get_from3()) {
        r.get_from3().reg = dst
    }
    obj::nopout(p)
}

// Prog.mark
const MARK_BIT = 1 << 0

function preprocess(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if cursym.func().text == nil or cursym.func().text.link == nil {
        return
    }
    let mutable p = cursym.func().text
    let mutable autoffset = p.to.offset as int32
    if autoffset < 0 {
        autoffset = 0
    }
    let mutable has_call = false
    {
        let mutable q = p
        while q != nil {
            if q.as == obj::ACALL or q.as == obj::ADUFFCOPY or q.as == obj::ADUFFZERO {
                has_call = true
                break
            }
            q = q.link
        }
    }
    let mutable bpsize: integer = 0
    if ctxt.arch.arch.family == sys::AMD64 and not p.from.sym.attribute.no_frame() and not (autoffset == 0 and not has_call) {
        bpsize = ctxt.arch.arch.ptr_size
        autoffset += bpsize as int32
        p.to.offset += bpsize as int64
    } else {
        bpsize = 0
        p.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
    }
    let textarg = assert_as<int32>(p.to.val) as int64
    cursym.func().args = textarg as int32
    cursym.func().locals = p.to.offset as int32
    if ctxt.arch.arch.family == sys::I386 and cursym.func().locals < 0 {
        cursym.func().locals = 0
    }
    if ctxt.arch.arch.family == sys::AMD64 and autoffset < abi::STACK_SMALL and not p.from.sym.attribute.no_split() {
        let mutable leaf = true
        label 'leaf_search:
        let mutable q = p
        while q != nil {
            when q.as is {
                obj::ACALL => {
                    if not is_zero_arg_runtime_call(q.to.sym) {
                        leaf = false
                        break 'leaf_search
                    }
                    {
                        if autoffset >= abi::STACK_SMALL - 8 {
                            leaf = false
                            break 'leaf_search
                        }
                    }
                }
                obj::ADUFFCOPY | obj::ADUFFZERO => {
                    if autoffset >= abi::STACK_SMALL - 8 {
                        leaf = false
                        break 'leaf_search
                    }
                }
            }
            q = q.link
        }
        if leaf {
            p.from.sym.attribute.set(obj::ATTR_NO_SPLIT, true)
        }
    }
    if not p.from.sym.attribute.no_split() {
        p = stacksplit(ctxt, cursym, p, newprog, autoffset, textarg as int32)
    }
    if bpsize > 0 {
        p = obj::appendp(p, newprog)
        p.as = APUSHQ
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_BP
        p = obj::appendp(p, newprog)
        p.as = AMOVQ
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_SP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_BP
    }
    if autoffset % (ctxt.arch.arch.reg_size as int32) != 0 {
        ctxt.diag("unaligned stack size %d", autoffset)
    }
    let localoffset = autoffset - (bpsize as int32)
    if localoffset != 0 {
        p = obj::appendp(p, newprog)
        p.as = AADJSP
        p.from.type = obj::TYPE_CONST
        p.from.offset = localoffset as int64
        p.spadj = localoffset
    }
    if autoffset != 0 {
        p.pos = p.pos.with_xlogue(src::POS_PROLOGUE_END)
    }
    let mutable deltasp: int32 = 0
    {
        p = cursym.func().text
        while p != nil {
            let pcsize = ctxt.arch.arch.reg_size
            when p.from.name is {
                obj::NAME_AUTO => {
                    p.from.offset += (deltasp as int64) - (bpsize as int64)
                }
                obj::NAME_PARAM => {
                    p.from.offset += (deltasp as int64) + (pcsize as int64)
                }
            }
            if p.get_from3() != nil {
                when p.get_from3().name is {
                    obj::NAME_AUTO => {
                        p.get_from3().offset += (deltasp as int64) - (bpsize as int64)
                    }
                    obj::NAME_PARAM => {
                        p.get_from3().offset += (deltasp as int64) + (pcsize as int64)
                    }
                }
            }
            when p.to.name is {
                obj::NAME_AUTO => {
                    p.to.offset += (deltasp as int64) - (bpsize as int64)
                }
                obj::NAME_PARAM => {
                    p.to.offset += (deltasp as int64) + (pcsize as int64)
                }
            }
            when p.as is {
                APUSHL | APUSHFL => {
                    deltasp += 4
                    p.spadj = 4
                    p = p.link
                    continue
                }
                APUSHQ | APUSHFQ => {
                    deltasp += 8
                    p.spadj = 8
                    p = p.link
                    continue
                }
                APUSHW | APUSHFW => {
                    deltasp += 2
                    p.spadj = 2
                    p = p.link
                    continue
                }
                APOPL | APOPFL => {
                    deltasp -= 4
                    p.spadj = -4
                    p = p.link
                    continue
                }
                APOPQ | APOPFQ => {
                    deltasp -= 8
                    p.spadj = -8
                    p = p.link
                    continue
                }
                APOPW | APOPFW => {
                    deltasp -= 2
                    p.spadj = -2
                    p = p.link
                    continue
                }
                AADJSP => {
                    p.spadj = p.from.offset as int32
                    deltasp += p.from.offset as int32
                    p = p.link
                    continue
                }
                obj::ARET => {
                }
                _ => {
                    if p.to.type == obj::TYPE_REG and p.to.reg == REG_SP and p.as != ACMPL and p.as != ACMPQ {
                        let mutable f = cursym.func()
                        if f.func_flag & abi::FUNC_FLAG_SP_WRITE == 0 {
                            f.func_flag |= abi::FUNC_FLAG_SP_WRITE
                            if ctxt.debugvlog or not ctxt.is_asm {
                                ctxt.logf("auto-SPWRITE: %s %v\n", cursym.name, p)
                                if not ctxt.is_asm {
                                    ctxt.diag("invalid auto-SPWRITE in non-assembly")
                                    ctxt.diag_flush()
                                    log::fatalf("bad SPWRITE")
                                }
                            }
                        }
                    }
                    p = p.link
                    continue
                }
            }
            if autoffset != deltasp {
                ctxt.diag("%s: unbalanced PUSH/POP", cursym)
            }
            if autoffset != 0 {
                let to = p.to
                p.to = obj::Addr {}
                if localoffset != 0 {
                    p.as = AADJSP
                    p.from.type = obj::TYPE_CONST
                    p.from.offset = (-localoffset) as int64
                    p.spadj = -localoffset
                    p = obj::appendp(p, newprog)
                }
                if bpsize > 0 {
                    p.as = APOPQ
                    p.to.type = obj::TYPE_REG
                    p.to.reg = REG_BP
                    p.spadj = -(bpsize as int32)
                    p = obj::appendp(p, newprog)
                }
                p.as = obj::ARET
                p.to = to
                p.spadj = +autoffset
            }
            if p.as == obj::ARET and (p.to.sym != nil or p.to.type == obj::TYPE_REG) {
                p.as = obj::AJMP
            }
            p = p.link
        }
    }
}

function is_zero_arg_runtime_call(s: &obj::LSym) -> boolean {
    if s == nil {
        return false
    }
    when s.name is {
        "runtime.panicdivide" | "runtime.panicwrap" | "runtime.panicshift" | "runtime.panicBounds" | "runtime.panicExtend" => {
            return true
        }
    }
    return false
}

// load_g ensures the G is loaded into a register (either CX or REGG),
// appending instructions to p if necessary. It returns the new last
// instruction and the G register.
function load_g(ctxt: &obj::Link, mutable cursym: &obj::LSym, mutable p: &obj::Prog, newprog: obj::ProgAlloc) -> (&obj::Prog, int16) {
    if ctxt.arch.arch.family == sys::AMD64 and cursym.attribute.abi() == obj::ABI_INTERNAL {
        return (p, REGG)
    }
    let mutable regg: int16 = REG_CX
    if ctxt.arch.arch.family == sys::AMD64 {
        regg = REGG
    }
    p = obj::appendp(p, newprog)
    p.as = AMOVQ
    if ctxt.arch.arch.ptr_size == 4 {
        p.as = AMOVL
    }
    p.from.type = obj::TYPE_MEM
    p.from.reg = REG_TLS
    p.from.offset = 0
    p.to.type = obj::TYPE_REG
    p.to.reg = regg
    let next = p.link
    progedit(ctxt, p, newprog)
    while p.link != next {
        p = p.link
        progedit(ctxt, p, newprog)
    }
    if p.from.index == REG_TLS {
        p.from.scale = 2
    }
    return (p, regg)
}

// Append code to p to check for stack split.
// Appends to (does not overwrite) p.
// Assumes g is in rg.
// Returns last new instruction.
function stacksplit(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, mutable p: &obj::Prog, newprog: obj::ProgAlloc, framesize: int32, textarg: int32) -> &obj::Prog {
    let mutable cmp = ACMPQ
    let mutable lea = ALEAQ
    let mutable mov = AMOVQ
    let mutable sub = ASUBQ
    let mutable push = APUSHQ
    let mutable pop = APOPQ
    if ctxt.arch.arch.family == sys::I386 {
        cmp = ACMPL
        lea = ALEAL
        mov = AMOVL
        sub = ASUBL
        (push, pop) = (APUSHL, APOPL)
    }
    let mutable tmp = REG_AX as int16
    if ctxt.arch.arch.family == sys::AMD64 {
        tmp = REGENTRYTMP0 as int16
    }
    if ctxt.flag_maymorestack != "" {
        p = cursym.func().spill_register_args(p, newprog)
        if cursym.func().text.from.sym.attribute.need_ctxt() {
            p = obj::appendp(p, newprog)
            p.as = push
            p.from.type = obj::TYPE_REG
            p.from.reg = REGCTXT
        }
        p = obj::appendp(p, newprog)
        p.as = obj::ACALL
        p.to.type = obj::TYPE_BRANCH
        p.to.name = obj::NAME_EXTERN
        p.to.sym = ctxt.lookup_abi(ctxt.flag_maymorestack, cursym.attribute.abi())
        if cursym.func().text.from.sym.attribute.need_ctxt() {
            p = obj::appendp(p, newprog)
            p.as = pop
            p.to.type = obj::TYPE_REG
            p.to.reg = REGCTXT
        }
        p = cursym.func().unspill_register_args(p, newprog)
    }
    let start_pred = p
    let mutable rg: int16 = 0
    (p, rg) = load_g(ctxt, cursym, p, newprog)
    let mutable q1: &obj::Prog = nil
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, newprog)
        p.as = cmp
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_SP
        p.to.type = obj::TYPE_MEM
        p.to.reg = rg
        p.to.offset = 2 * (ctxt.arch.arch.ptr_size as int64)
        if cursym.attribute.c_func() {
            p.to.offset = 3 * (ctxt.arch.arch.ptr_size as int64)
        }
        p = ctxt.start_unsafe_point(p, newprog)
    } else if framesize <= abi::STACK_BIG {
        p = obj::appendp(p, newprog)
        p.as = lea
        p.from.type = obj::TYPE_MEM
        p.from.reg = REG_SP
        p.from.offset = -((framesize as int64) - abi::STACK_SMALL)
        p.to.type = obj::TYPE_REG
        p.to.reg = tmp
        p = obj::appendp(p, newprog)
        p.as = cmp
        p.from.type = obj::TYPE_REG
        p.from.reg = tmp
        p.to.type = obj::TYPE_MEM
        p.to.reg = rg
        p.to.offset = 2 * (ctxt.arch.arch.ptr_size as int64)
        if cursym.attribute.c_func() {
            p.to.offset = 3 * (ctxt.arch.arch.ptr_size as int64)
        }
        p = ctxt.start_unsafe_point(p, newprog)
    } else {
        p = obj::appendp(p, newprog)
        p.as = mov
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_SP
        p.to.type = obj::TYPE_REG
        p.to.reg = tmp
        p = ctxt.start_unsafe_point(p, newprog)
        p = obj::appendp(p, newprog)
        p.as = sub
        p.from.type = obj::TYPE_CONST
        p.from.offset = (framesize as int64) - abi::STACK_SMALL
        p.to.type = obj::TYPE_REG
        p.to.reg = tmp
        p = obj::appendp(p, newprog)
        p.as = AJCS
        p.to.type = obj::TYPE_BRANCH
        q1 = p
        p = obj::appendp(p, newprog)
        p.as = cmp
        p.from.type = obj::TYPE_REG
        p.from.reg = tmp
        p.to.type = obj::TYPE_MEM
        p.to.reg = rg
        p.to.offset = 2 * (ctxt.arch.arch.ptr_size as int64)
        if cursym.attribute.c_func() {
            p.to.offset = 3 * (ctxt.arch.arch.ptr_size as int64)
        }
    }
    let mutable jls = obj::appendp(p, newprog)
    jls.as = AJLS
    jls.to.type = obj::TYPE_BRANCH
    let end = ctxt.end_unsafe_point(jls, newprog, -1)
    let mutable last: &obj::Prog = nil
    {
        last = cursym.func().text
        while last.link != nil {
            last = last.link
        }
    }
    let mutable spfix = obj::appendp(last, newprog)
    spfix.as = obj::ANOP
    spfix.spadj = -framesize
    let mutable pcdata = ctxt.emit_entry_stack_map(cursym, spfix, newprog)
    let spill = ctxt.start_unsafe_point(pcdata, newprog)
    pcdata = cursym.func().spill_register_args(spill, newprog)
    let mutable call = obj::appendp(pcdata, newprog)
    call.pos = cursym.func().text.pos
    call.as = obj::ACALL
    call.to.type = obj::TYPE_BRANCH
    call.to.name = obj::NAME_EXTERN
    let mutable morestack = "runtime.morestack"
    when {
        cursym.attribute.c_func() => {
            morestack = "runtime.morestackc"
        }
        not cursym.func().text.from.sym.attribute.need_ctxt() => {
            morestack = "runtime.morestack_noctxt"
        }
    }
    call.to.sym = ctxt.lookup(morestack)
    let mutable callend = call
    progedit(ctxt, callend, newprog)
    while callend.link != nil {
        progedit(ctxt, callend.link, newprog)
        callend = callend.link
    }
    pcdata = ctxt.end_unsafe_point(callend, newprog, -1)
    let unspill = cursym.func().unspill_register_args(pcdata, newprog)
    let mutable jmp = obj::appendp(unspill, newprog)
    jmp.as = obj::AJMP
    jmp.to.type = obj::TYPE_BRANCH
    jmp.to.set_target(start_pred.link)
    jmp.spadj = +framesize
    jls.to.set_target(spill)
    if q1 != nil {
        q1.to.set_target(spill)
    }
    return end
}

function is_r15(r: int16) -> boolean {
    return r == REG_R15 or r == REG_R15_B
}

function addr_mentions_r15(a: &obj::Addr) -> boolean {
    if a == nil {
        return false
    }
    return is_r15(a.reg) or is_r15(a.index)
}

function prog_mentions_r15(mutable p: &obj::Prog) -> boolean {
    return addr_mentions_r15(&p.from) or addr_mentions_r15(&p.to) or is_r15(p.reg) or addr_mentions_r15(p.get_from3())
}

function addr_uses_global(mutable a: &obj::Addr) -> boolean {
    if a == nil {
        return false
    }
    return a.name == obj::NAME_EXTERN and not a.sym.attribute.local()
}

function prog_uses_global(mutable p: &obj::Prog) -> boolean {
    if p.as == obj::ACALL or p.as == obj::ATEXT or p.as == obj::AFUNCDATA or p.as == obj::ARET or p.as == obj::AJMP {
        return false
    }
    if p.as == ALEAQ {
        return false
    }
    return addr_uses_global(&p.from) or addr_uses_global(&p.to) or addr_uses_global(p.get_from3())
}

type RwMask = integer

const READ_FROM: RwMask = 1

const READ_TO: RwMask = 2

const READ_REG: RwMask = 4

const READ_FROM3: RwMask = 8

const WRITE_FROM: RwMask = 16

const WRITE_TO: RwMask = 32

const WRITE_REG: RwMask = 64

const WRITE_FROM3: RwMask = 128

// prog_rw returns a mask describing the effects of the instruction p.
// Note: this isn't exhaustively accurate. It is only currently used for detecting
// reads/writes to R15, so SSE register behavior isn't fully correct, and
// other weird cases (e.g. writes to DX by CLD) also aren't captured.
function prog_rw(mutable p: &obj::Prog) -> RwMask {
    let mutable m: RwMask = 0
    if p.from.type != obj::TYPE_NONE {
        m |= READ_FROM
    }
    if p.to.type != obj::TYPE_NONE {
        m |= READ_TO | WRITE_TO
    }
    if p.reg != 0 {
        m |= READ_REG
    }
    if p.get_from3() != nil {
        m |= READ_FROM3
    }
    let name = p.as.string()
    if strings::has_prefix(name, "MOV") or strings::has_prefix(name, "PMOV") {
        m &= ~READ_TO
    }
    when p.as is {
        APOPW | APOPL | APOPQ | ALEAL | ALEAQ | AIMUL3_W | AIMUL3_L | AIMUL3_Q | APEXTRB | APEXTRW | APEXTRD | APEXTRQ | AVPEXTRB | AVPEXTRW | AVPEXTRD | AVPEXTRQ | AEXTRACTPS | ABSFW | ABSFL | ABSFQ | ABSRW | ABSRL | ABSRQ | APOPCNTW | APOPCNTL | APOPCNTQ | ALZCNTW | ALZCNTL | ALZCNTQ | ASHLXL | ASHLXQ | ASHRXL | ASHRXQ | ASARXL | ASARXQ => {
            m &= ~READ_TO
        }
        AXORL | AXORQ => {
            if p.from.type == obj::TYPE_REG and p.to.type == obj::TYPE_REG and p.from.reg == p.to.reg {
                m &= ~(READ_FROM | READ_TO)
            }
        }
        AMULXL | AMULXQ => {
            m &= ~(READ_TO | READ_FROM3)
            m |= WRITE_FROM3
        }
    }
    return m
}

// prog_reads_r15 reports whether p reads the register R15.
function prog_reads_r15(mutable p: &obj::Prog) -> boolean {
    let m = prog_rw(p)
    if m & READ_FROM != 0 and p.from.type == obj::TYPE_REG and is_r15(p.from.reg) {
        return true
    }
    if m & READ_TO != 0 and p.to.type == obj::TYPE_REG and is_r15(p.to.reg) {
        return true
    }
    if m & READ_REG != 0 and is_r15(p.reg) {
        return true
    }
    if m & READ_FROM3 != 0 and p.get_from3().type == obj::TYPE_REG and is_r15(p.get_from3().reg) {
        return true
    }
    if p.from.type == obj::TYPE_MEM and (is_r15(p.from.reg) or is_r15(p.from.index)) {
        return true
    }
    if p.to.type == obj::TYPE_MEM and (is_r15(p.to.reg) or is_r15(p.to.index)) {
        return true
    }
    {
        let f3 = p.get_from3()
        if f3 != nil and f3.type == obj::TYPE_MEM and (is_r15(f3.reg) or is_r15(f3.index)) {
            return true
        }
    }
    return false
}

// prog_writes_r15 reports whether p writes the register R15.
function prog_writes_r15(mutable p: &obj::Prog) -> boolean {
    let m = prog_rw(p)
    if m & WRITE_FROM != 0 and p.from.type == obj::TYPE_REG and is_r15(p.from.reg) {
        return true
    }
    if m & WRITE_TO != 0 and p.to.type == obj::TYPE_REG and is_r15(p.to.reg) {
        return true
    }
    if m & WRITE_REG != 0 and is_r15(p.reg) {
        return true
    }
    if m & WRITE_FROM3 != 0 and p.get_from3().type == obj::TYPE_REG and is_r15(p.get_from3().reg) {
        return true
    }
    return false
}

function error_check(mutable ctxt: &obj::Link, mutable s: &obj::LSym) {
    if not ctxt.flag_dynlink {
        return
    }
    let mutable work: [&obj::Prog] = nil
    let mutable mentions_r15: boolean = false
    {
        let mutable p = s.func().text
        while p != nil {
            if prog_uses_global(p) {
                work = work.appending(p)
                p.mark |= MARK_BIT
            }
            if prog_mentions_r15(p) {
                mentions_r15 = true
            }
            p = p.link
        }
    }
    if mentions_r15 {
        while work.length() > 0 {
            let mutable p = work[work.length() - 1]
            work = work[..<work.length() - 1]
            if prog_reads_r15(p) {
                let pos = ctxt.pos_table.pos(p.pos)
                ctxt.diag("%s:%s: when dynamic linking, R15 is clobbered by a global variable access and is used here: %v", path::base(pos.filename()), pos.line_number(), p)
                break
            }
            if prog_writes_r15(p) {
                continue
            }
            {
                let mutable q = p.to.target()
                if q != nil and q.mark & MARK_BIT == 0 {
                    q.mark |= MARK_BIT
                    work = work.appending(q)
                }
            }
            if p.as == obj::AJMP or p.as == obj::ARET {
                continue
            }
            {
                let mutable q = p.link
                if q != nil and q.mark & MARK_BIT == 0 {
                    q.mark |= MARK_BIT
                    work = work.appending(q)
                }
            }
        }
    }
    {
        let mutable p = s.func().text
        while p != nil {
            p.mark &= ~(MARK_BIT as uint16)
            p = p.link
        }
    }
}

let unary_dst: {obj::As: boolean} = {
    ABSWAPL: true,
    ABSWAPQ: true,
    ACLDEMOTE: true,
    ACLFLUSH: true,
    ACLFLUSHOPT: true,
    ACLWB: true,
    ACMPXCHG16_B: true,
    ACMPXCHG8_B: true,
    ADECB: true,
    ADECL: true,
    ADECQ: true,
    ADECW: true,
    AFBSTP: true,
    AFFREE: true,
    AFLDENV: true,
    AFSAVE: true,
    AFSTCW: true,
    AFSTENV: true,
    AFSTSW: true,
    AFXSAVE64: true,
    AFXSAVE: true,
    AINCB: true,
    AINCL: true,
    AINCQ: true,
    AINCW: true,
    ANEGB: true,
    ANEGL: true,
    ANEGQ: true,
    ANEGW: true,
    ANOTB: true,
    ANOTL: true,
    ANOTQ: true,
    ANOTW: true,
    APOPL: true,
    APOPQ: true,
    APOPW: true,
    ARDFSBASEL: true,
    ARDFSBASEQ: true,
    ARDGSBASEL: true,
    ARDGSBASEQ: true,
    ARDPID: true,
    ARDRANDL: true,
    ARDRANDQ: true,
    ARDRANDW: true,
    ARDSEEDL: true,
    ARDSEEDQ: true,
    ARDSEEDW: true,
    ASETCC: true,
    ASETCS: true,
    ASETEQ: true,
    ASETGE: true,
    ASETGT: true,
    ASETHI: true,
    ASETLE: true,
    ASETLS: true,
    ASETLT: true,
    ASETMI: true,
    ASETNE: true,
    ASETOC: true,
    ASETOS: true,
    ASETPC: true,
    ASETPL: true,
    ASETPS: true,
    ASGDT: true,
    ASIDT: true,
    ASLDTL: true,
    ASLDTQ: true,
    ASLDTW: true,
    ASMSWL: true,
    ASMSWQ: true,
    ASMSWW: true,
    ASTMXCSR: true,
    ASTRL: true,
    ASTRQ: true,
    ASTRW: true,
    AXSAVE64: true,
    AXSAVE: true,
    AXSAVEC64: true,
    AXSAVEC: true,
    AXSAVEOPT64: true,
    AXSAVEOPT: true,
    AXSAVES64: true,
    AXSAVES: true,
}

export let linkamd64 = obj::LinkArch {
    arch: sys::arch_amd64,
    init: instinit,
    error_check: error_check,
    preprocess: preprocess,
    assemble: span6,
    progedit: progedit,
    seh: populate_seh,
    unary_dst: unary_dst,
    dwarf_registers: amd64_dwarf_registers,
}

export let link386 = obj::LinkArch {
    arch: sys::arch386,
    init: instinit,
    preprocess: preprocess,
    assemble: span6,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: x86_dwarf_registers,
}
