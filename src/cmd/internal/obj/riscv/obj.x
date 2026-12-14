// Copyright © 2015 The Go Authors.  All rights reserved.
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

// Translated from go1.27.5 src/cmd/internal/obj/riscv/obj.go
module riscv

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys
import fmt
import internal.abi
import internal.buildcfg
import log
import math
import math.bits
import strings

function buildop(ctxt: &obj::Link) {
}

function jal_to_sym(mutable ctxt: &obj::Link, mutable p: &obj::Prog, lr: int16) {
    when p.as is {
        obj::ACALL | obj::AJMP | obj::ARET => {
        }
        _ => {
            ctxt.diag("unexpected Prog in jalToSym: %v", p)
            return
        }
    }
    p.as = AJAL
    p.mark |= NEED_JAL_RELOC
    p.from.type = obj::TYPE_REG
    p.from.reg = lr
    p.reg = obj::REG_NONE
}

// progedit is called individually for each *obj.Prog. It normalizes instruction
// formats and eliminates as many pseudo-instructions as possible.
function progedit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    let (ins_data, err) = instruction_data_for_as(p.as)
    if err != nil {
        panic(fmt::sprintf("failed to lookup instruction data for %v: %v", p.as, err))
    }
    if p.reg == obj::REG_NONE {
        if ins_data.ternary {
            p.reg = p.to.reg
        }
    }
    if p.from.type == obj::TYPE_CONST {
        when p.as is {
            ACSUB => {
                (p.as, p.from.offset) = (ACADDI, -p.from.offset)
            }
            ACSUBW => {
                (p.as, p.from.offset) = (ACADDIW, -p.from.offset)
            }
            ASUB => {
                (p.as, p.from.offset) = (AADDI, -p.from.offset)
            }
            ASUBW => {
                (p.as, p.from.offset) = (AADDIW, -p.from.offset)
            }
            _ => {
                if ins_data.imm_form != obj::AXXX {
                    p.as = ins_data.imm_form
                }
            }
        }
    }
    when p.as is {
        obj::AJMP => {
            p.from.type = obj::TYPE_REG
            p.from.reg = REG_ZERO
            when p.to.type is {
                obj::TYPE_BRANCH => {
                    p.as = AJAL
                }
                obj::TYPE_MEM => {
                    when p.to.name is {
                        obj::NAME_NONE => {
                            p.as = AJALR
                        }
                        obj::NAME_EXTERN | obj::NAME_STATIC => {
                        }
                        _ => {
                            ctxt.diag("unsupported name %d for %v", p.to.name, p)
                        }
                    }
                }
                _ => {
                    panic(fmt::sprintf("unhandled type %+v", p.to.type))
                }
            }
        }
        obj::ACALL => {
            when p.to.type is {
                obj::TYPE_MEM => {
                }
                obj::TYPE_REG => {
                    p.as = AJALR
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REG_LR
                }
                _ => {
                    ctxt.diag("unknown destination type %+v in CALL: %v", p.to.type, p)
                }
            }
        }
        obj::AUNDEF => {
            p.as = AEBREAK
        }
        AFMVXS => {
            p.as = AFMVXW
        }
        AFMVSX => {
            p.as = AFMVWX
        }
        ASCALL => {
            p.as = AECALL
        }
        ASBREAK => {
            p.as = AEBREAK
        }
        AMOV => {
            if p.from.type == obj::TYPE_CONST and p.from.name == obj::NAME_NONE and p.from.reg == obj::REG_NONE {
                if is_materialisable_const(p.from.offset) {
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.int64_sym(p.from.offset)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AMOVF => {
            if p.from.type == obj::TYPE_FCONST and p.from.name == obj::NAME_NONE and p.from.reg == obj::REG_NONE {
                let f64 = assert_as<float>(p.from.val)
                let f32 = f64 as float32
                if math::float32bits(f32) == 0 {
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REG_ZERO
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float32_sym(f32)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
        AMOVD => {
            if p.from.type == obj::TYPE_FCONST and p.from.name == obj::NAME_NONE and p.from.reg == obj::REG_NONE {
                let f64 = assert_as<float>(p.from.val)
                if math::float64bits(f64) == 0 {
                    p.from.type = obj::TYPE_REG
                    p.from.reg = REG_ZERO
                    break
                }
                p.from.type = obj::TYPE_MEM
                p.from.sym = ctxt.float64_sym(f64)
                p.from.name = obj::NAME_EXTERN
                p.from.offset = 0
            }
        }
    }
    if ctxt.flag_dynlink {
        rewrite_to_use_got(ctxt, p, newprog)
    }
}

// Rewrite p, if necessary, to access global data via the global offset table.
function rewrite_to_use_got(mutable ctxt: &obj::Link, mutable p: &obj::Prog, newprog: obj::ProgAlloc) {
    if p.from.type == obj::TYPE_ADDR and p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.as != AMOV {
            ctxt.diag("don't know how to handle TYPE_ADDR in %v with -dynlink", p)
        }
        if p.to.type != obj::TYPE_REG {
            ctxt.diag("don't know how to handle LD instruction to non-register in %v with -dynlink", p)
        }
        p.from.type = obj::TYPE_MEM
        p.from.name = obj::NAME_GOTREF
        if p.from.offset != 0 {
            let mutable q = obj::appendp(p, newprog)
            q.as = AADD
            q.from.type = obj::TYPE_CONST
            q.from.offset = p.from.offset
            q.to = p.to
            p.from.offset = 0
        }
    }
    if p.get_from3() != nil and p.get_from3().name == obj::NAME_EXTERN {
        ctxt.diag("don't know how to handle %v with -dynlink", p)
    }
    let mutable source: &obj::Addr = nil
    if p.from.name == obj::NAME_EXTERN and not p.from.sym.attribute.local() {
        if p.to.name == obj::NAME_EXTERN and not p.to.sym.attribute.local() {
            ctxt.diag("cannot handle NAME_EXTERN on both sides in %v with -dynlink", p)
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
        ctxt.diag("don't know how to handle %v with -dynlink", p)
    }
    let mutable p1 = obj::appendp(p, newprog)
    p1.as = AMOV
    p1.from.type = obj::TYPE_MEM
    p1.from.sym = source.sym
    p1.from.name = obj::NAME_GOTREF
    p1.to.type = obj::TYPE_REG
    p1.to.reg = REG_TMP
    let mutable p2 = obj::appendp(p1, newprog)
    p2.as = p.as
    p2.from = p.from
    p2.to = p.to
    if p.from.name == obj::NAME_EXTERN {
        p2.from.reg = REG_TMP
        p2.from.name = obj::NAME_NONE
        p2.from.sym = nil
    } else if p.to.name == obj::NAME_EXTERN {
        p2.to.reg = REG_TMP
        p2.to.name = obj::NAME_NONE
        p2.to.sym = nil
    } else {
        return
    }
    obj::nopout(p)
}

// addr_to_reg extracts the register from an Addr, handling special Addr.Names.
function addr_to_reg(a: obj::Addr) -> int16 {
    when a.name is {
        obj::NAME_PARAM | obj::NAME_AUTO => {
            return REG_SP
        }
    }
    return a.reg
}

// mov_to_load converts a MOV mnemonic into the corresponding load instruction.
function mov_to_load(mnemonic: obj::As) -> obj::As {
    when mnemonic is {
        AMOV => {
            return ALD
        }
        AMOVB => {
            return ALB
        }
        AMOVH => {
            return ALH
        }
        AMOVW => {
            return ALW
        }
        AMOVBU => {
            return ALBU
        }
        AMOVHU => {
            return ALHU
        }
        AMOVWU => {
            return ALWU
        }
        AMOVF => {
            return AFLW
        }
        AMOVD => {
            return AFLD
        }
        _ => {
            panic(fmt::sprintf("%+v is not a MOV", mnemonic))
        }
    }
}

// mov_to_store converts a MOV mnemonic into the corresponding store instruction.
function mov_to_store(mnemonic: obj::As) -> obj::As {
    when mnemonic is {
        AMOV => {
            return ASD
        }
        AMOVB => {
            return ASB
        }
        AMOVH => {
            return ASH
        }
        AMOVW => {
            return ASW
        }
        AMOVF => {
            return AFSW
        }
        AMOVD => {
            return AFSD
        }
        _ => {
            panic(fmt::sprintf("%+v is not a MOV", mnemonic))
        }
    }
}

// mark_relocs marks an obj.Prog that specifies a MOV pseudo-instruction and
// requires relocation.
function mark_relocs(mutable p: &obj::Prog) {
    when p.as is {
        AMOV | AMOVB | AMOVH | AMOVW | AMOVBU | AMOVHU | AMOVWU | AMOVF | AMOVD => {
            when {
                p.from.type == obj::TYPE_ADDR and p.to.type == obj::TYPE_REG => {
                    when p.from.name is {
                        obj::NAME_EXTERN | obj::NAME_STATIC => {
                            p.mark |= NEED_PCREL_ITYPE_RELOC
                        }
                        obj::NAME_GOTREF => {
                            p.mark |= NEED_GOT_PCREL_ITYPE_RELOC
                        }
                    }
                }
                p.from.type == obj::TYPE_MEM and p.to.type == obj::TYPE_REG => {
                    when p.from.name is {
                        obj::NAME_EXTERN | obj::NAME_STATIC => {
                            p.mark |= NEED_PCREL_ITYPE_RELOC
                        }
                        obj::NAME_GOTREF => {
                            p.mark |= NEED_GOT_PCREL_ITYPE_RELOC
                        }
                    }
                }
                p.from.type == obj::TYPE_REG and p.to.type == obj::TYPE_MEM => {
                    when p.to.name is {
                        obj::NAME_EXTERN | obj::NAME_STATIC => {
                            p.mark |= NEED_PCREL_STYPE_RELOC
                        }
                    }
                }
            }
        }
    }
}

// invert_branch inverts the condition of a conditional branch.
export function invert_branch(as: obj::As) -> obj::As {
    when as is {
        ABEQ => {
            return ABNE
        }
        ABEQZ => {
            return ABNEZ
        }
        ABGE => {
            return ABLT
        }
        ABGEU => {
            return ABLTU
        }
        ABGEZ => {
            return ABLTZ
        }
        ABGT => {
            return ABLE
        }
        ABGTU => {
            return ABLEU
        }
        ABGTZ => {
            return ABLEZ
        }
        ABLE => {
            return ABGT
        }
        ABLEU => {
            return ABGTU
        }
        ABLEZ => {
            return ABGTZ
        }
        ABLT => {
            return ABGE
        }
        ABLTU => {
            return ABGEU
        }
        ABLTZ => {
            return ABGEZ
        }
        ABNE => {
            return ABEQ
        }
        ABNEZ => {
            return ABEQZ
        }
        ACBEQZ => {
            return ACBNEZ
        }
        ACBNEZ => {
            return ACBEQZ
        }
        _ => {
            panic("InvertBranch: not a branch")
        }
    }
}

// contains_call reports whether the symbol contains a CALL (or equivalent)
// instruction. Must be called after progedit.
function contains_call(mutable sym: &obj::LSym) -> boolean {
    {
        let mutable p = sym.func().text
        while p != nil {
            when p.as is {
                obj::ACALL => {
                    return true
                }
                ACJALR | AJAL | AJALR => {
                    if p.from.type == obj::TYPE_REG and p.from.reg == REG_LR {
                        return true
                    }
                }
            }
            p = p.link
        }
    }
    return false
}

// set_p_cs sets the Pc field in all instructions reachable from p.
// It uses pc as the initial value and returns the next available pc.
function set_p_cs(mutable p: &obj::Prog, mutable pc: int64, compress: boolean) -> int64 {
    while p != nil {
        p.pc = pc
        for ins in instructions_for_prog(p, compress) {
            pc += ins.length() as int64
        }
        if p.as == obj::APCALIGN {
            let aligned_value = p.from.offset
            let v = pc_align_pad_length(pc, aligned_value)
            pc += v as int64
        }
        p = p.link
    }
    return pc
}

// stack_offset updates Addr offsets based on the current stack size.
// The stack looks like:
// -------------------
// |                 |
// |      PARAMs     |
// |                 |
// |                 |
// -------------------
// |    Parent RA    |   SP on function entry
// -------------------
// |                 |
// |                 |
// |       AUTOs     |
// |                 |
// |                 |
// -------------------
// |        RA       |   SP during function execution
// -------------------
// FixedFrameSize makes other packages aware of the space allocated for RA.
// A nicer version of this diagram can be found on slide 21 of the presentation
// attached to https://golang.org/issue/16922#issuecomment-243748180.
function stack_offset(mutable a: &obj::Addr, stacksize: int64) {
    when a.name is {
        obj::NAME_AUTO => {
            a.offset += stacksize
        }
        obj::NAME_PARAM => {
            a.offset += stacksize + 8
        }
    }
}

// preprocess generates prologue and epilogue code, computes PC-relative branch
// and jump offsets, and resolves pseudo-registers.
// preprocess is called once per linker symbol.
// When preprocess finishes, all instructions in the symbol are either
// concrete, real RISC-V instructions or directive pseudo-ops like TEXT,
// PCDATA, and FUNCDATA.
function preprocess(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if cursym.func().text == nil or cursym.func().text.link == nil {
        return
    }
    let mutable text = cursym.func().text
    if text.as != obj::ATEXT {
        ctxt.diag("preprocess: found symbol that does not start with TEXT directive")
        return
    }
    let mutable stacksize = text.to.offset
    if stacksize == -8 {
        text.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
        stacksize = 0
    }
    if stacksize < 0 {
        ctxt.diag("negative frame size %d - did you mean NOFRAME?", stacksize)
    }
    if text.from.sym.attribute.no_frame() {
        if stacksize != 0 {
            ctxt.diag("NOFRAME functions must have a frame size of 0, not %d", stacksize)
        }
    }
    if not contains_call(cursym) {
        text.from.sym.attribute.set(obj::ATTR_LEAF, true)
        if stacksize == 0 {
            text.from.sym.attribute.set(obj::ATTR_NO_FRAME, true)
        }
    }
    if not text.from.sym.attribute.no_frame() {
        stacksize += ctxt.arch.arch.fixed_frame_size
    }
    cursym.func().args = assert_as<int32>(text.to.val)
    cursym.func().locals = stacksize as int32
    let mutable prologue = text
    if not cursym.func().text.from.sym.attribute.no_split() {
        prologue = stacksplit(ctxt, prologue, cursym, newprog, stacksize)
    }
    let q = prologue
    if stacksize != 0 {
        prologue = ctxt.start_unsafe_point(prologue, newprog)
        prologue = obj::appendp(prologue, newprog)
        prologue.as = AMOV
        prologue.pos = q.pos
        prologue.from = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
        prologue.to = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: -stacksize }
        prologue = obj::appendp(prologue, newprog)
        prologue.as = AADDI
        prologue.pos = q.pos
        prologue.pos = prologue.pos.with_xlogue(src::POS_PROLOGUE_END)
        prologue.from = obj::Addr { type: obj::TYPE_CONST, offset: -stacksize }
        prologue.reg = REG_SP
        prologue.to = obj::Addr { type: obj::TYPE_REG, reg: REG_SP }
        prologue.spadj = stacksize as int32
        prologue = ctxt.end_unsafe_point(prologue, newprog, -1)
        prologue = obj::appendp(prologue, newprog)
        prologue.as = AMOV
        prologue.from = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
        prologue.to = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: 0 }
    }
    {
        let mutable p = cursym.func().text
        while p != nil {
            stack_offset(&p.from, stacksize)
            stack_offset(&p.to, stacksize)
            p = p.link
        }
    }
    {
        let mutable p = cursym.func().text
        while p != nil {
            when p.as is {
                obj::AGETCALLERPC => {
                    if cursym.attribute.leaf() {
                        p.as = AMOV
                        p.from.type = obj::TYPE_REG
                        p.from.reg = REG_LR
                    } else {
                        p.as = AMOV
                        p.from.type = obj::TYPE_MEM
                        p.from.reg = REG_SP
                    }
                }
                obj::ACALL => {
                    when p.to.type is {
                        obj::TYPE_MEM => {
                            jal_to_sym(ctxt, p, REG_LR)
                        }
                    }
                }
                obj::AJMP => {
                    when p.to.type is {
                        obj::TYPE_MEM => {
                            when p.to.name is {
                                obj::NAME_EXTERN | obj::NAME_STATIC => {
                                    jal_to_sym(ctxt, p, REG_ZERO)
                                }
                            }
                        }
                    }
                }
                obj::ARET => {
                    let ret_jmp = p.to.sym
                    let mutable ret_reg = p.to.reg
                    if ret_reg == obj::REG_NONE {
                        ret_reg = REG_LR
                    }
                    if stacksize != 0 {
                        p.as = AMOV
                        p.from = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: 0 }
                        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
                        p = obj::appendp(p, newprog)
                        p.as = AADDI
                        p.from = obj::Addr { type: obj::TYPE_CONST, offset: stacksize }
                        p.reg = REG_SP
                        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_SP }
                        p.spadj = (-stacksize) as int32
                        p = obj::appendp(p, newprog)
                    }
                    if ret_jmp != nil {
                        p.as = obj::ARET
                        p.to.sym = ret_jmp
                        jal_to_sym(ctxt, p, REG_ZERO)
                    } else {
                        p.as = AJALR
                        p.from = obj::Addr { type: obj::TYPE_REG, reg: REG_ZERO }
                        p.reg = obj::REG_NONE
                        p.to = obj::Addr { type: obj::TYPE_REG, reg: ret_reg }
                    }
                    p.spadj = stacksize as int32
                }
                AADDI => {
                    if p.to.type == obj::TYPE_REG and p.to.reg == REG_SP and p.from.type == obj::TYPE_CONST {
                        p.spadj = (-p.from.offset) as int32
                    }
                }
            }
            if p.to.type == obj::TYPE_REG and p.to.reg == REGSP and p.spadj == 0 {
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
        }
    }
    let mutable call_count: integer = 0
    {
        let mutable p = cursym.func().text
        while p != nil {
            mark_relocs(p)
            if p.mark & NEED_JAL_RELOC == NEED_JAL_RELOC {
                call_count += 1
            }
            p = p.link
        }
    }
    const CALL_TRAMP_SIZE = 8
    let max_tramp_size = (call_count * CALL_TRAMP_SIZE) as int64
    loop {
        let mutable big = false
        let mutable rescan = false
        let max_pc = set_p_cs(cursym.func().text, 0, ctxt.compress_instructions)
        if max_pc + max_tramp_size > 1 << 20 {
            big = true
        }
        {
            let mutable p = cursym.func().text
            while p != nil {
                when p.as is {
                    ABEQ | ABEQZ | ABGE | ABGEU | ABGEZ | ABGT | ABGTU | ABGTZ | ABLE | ABLEU | ABLEZ | ABLT | ABLTU | ABLTZ | ABNE | ABNEZ | ACBEQZ | ACBNEZ | ACJ => {
                        if p.to.type != obj::TYPE_BRANCH {
                            ctxt.diag("%v: instruction with branch-like opcode lacks destination", p)
                            break
                        }
                        let offset = p.to.target().pc - p.pc
                        if offset < -4096 or 4096 <= offset {
                            let mutable jmp = obj::appendp(p, newprog)
                            jmp.as = AJAL
                            jmp.from = obj::Addr { type: obj::TYPE_REG, reg: REG_ZERO }
                            jmp.to = obj::Addr { type: obj::TYPE_BRANCH }
                            jmp.to.set_target(p.to.target())
                            p.as = invert_branch(p.as)
                            p.to.set_target(jmp.link)
                            rescan = true
                        }
                    }
                    AJAL => {
                        if p.to.target() == nil {
                            if not big {
                                break
                            }
                            let mutable jmp = obj::appendp(p, newprog)
                            jmp.as = AJALR
                            jmp.from = p.from
                            jmp.to = obj::Addr { type: obj::TYPE_REG, reg: REG_TMP }
                            p.as = AAUIPC
                            p.mark = (p.mark & ~(NEED_JAL_RELOC as uint16)) | NEED_CALL_RELOC
                            p.add_rest_source(obj::Addr { type: obj::TYPE_CONST, offset: p.to.offset, sym: p.to.sym })
                            p.from = obj::Addr { type: obj::TYPE_CONST, offset: 0 }
                            p.reg = obj::REG_NONE
                            p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_TMP }
                            rescan = true
                            break
                        }
                        let offset = p.to.target().pc - p.pc
                        if offset < -(1 << 20) or 1 << 20 <= offset {
                            let mutable jmp = obj::appendp(p, newprog)
                            jmp.as = AJALR
                            jmp.from = p.from
                            jmp.to = obj::Addr { type: obj::TYPE_REG, reg: REG_TMP }
                            p.as = AAUIPC
                            p.from = obj::Addr { type: obj::TYPE_BRANCH, sym: p.from.sym }
                            p.from.set_target(p.to.target())
                            p.reg = obj::REG_NONE
                            p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_TMP }
                            rescan = true
                        }
                    }
                }
                p = p.link
            }
        }
        if ctxt.errors > 0 {
            return
        }
        if not rescan {
            break
        }
    }
    {
        let mutable p = cursym.func().text
        while p != nil {
            when p.as is {
                ABEQ | ABEQZ | ABGE | ABGEU | ABGEZ | ABGT | ABGTU | ABGTZ | ABLE | ABLEU | ABLEZ | ABLT | ABLTU | ABLTZ | ABNE | ABNEZ | ACBEQZ | ACBNEZ | ACJ => {
                    when p.to.type is {
                        obj::TYPE_BRANCH => {
                            (p.to.type, p.to.offset) = (obj::TYPE_CONST, p.to.target().pc - p.pc)
                        }
                        obj::TYPE_MEM => {
                            if ctxt.errors == 0 {
                                panic("unhandled type")
                            }
                        }
                    }
                }
                AJAL => {
                    if p.to.target() != nil {
                        (p.to.type, p.to.offset) = (obj::TYPE_CONST, p.to.target().pc - p.pc)
                    }
                }
                AAUIPC => {
                    if p.from.type == obj::TYPE_BRANCH {
                        let (low, high, err) = split32_bit_immediate(p.from.target().pc - p.pc)
                        if err != nil {
                            ctxt.diag("%v: jump displacement %d too large", p, p.to.target().pc - p.pc)
                        }
                        p.from = obj::Addr { type: obj::TYPE_CONST, offset: high, sym: cursym }
                        p.link.to.offset = low
                    }
                }
                obj::APCALIGN => {
                    let aligned_value = p.from.offset
                    if aligned_value & (aligned_value - 1) != 0 or 4 > aligned_value or aligned_value > 2048 {
                        ctxt.diag("alignment value of an instruction must be a power of two and in the range [4, 2048], got %d\n", aligned_value)
                    }
                    if aligned_value as int16 > cursym.align {
                        cursym.align = aligned_value as int16
                    }
                }
            }
            p = p.link
        }
    }
    {
        let mutable p = cursym.func().text
        while p != nil {
            for ins in instructions_for_prog(p, ctxt.compress_instructions) {
                ins.validate(ctxt)
            }
            p = p.link
        }
    }
}

function pc_align_pad_length(pc: int64, aligned_value: int64) -> integer {
    return (-pc & (aligned_value - 1)) as integer
}

function stacksplit(mutable ctxt: &obj::Link, mutable p: &obj::Prog, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc, framesize: int64) -> &obj::Prog {
    if framesize == 0 {
        return p
    }
    if ctxt.flag_maymorestack != "" {
        // Save LR and REGCTXT
        const FRAME_SIZE = 16
        p = ctxt.start_unsafe_point(p, newprog)
        p = cursym.func().spill_register_args(p, newprog)
        p = obj::appendp(p, newprog)
        p.as = AMOV
        p.from = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
        p.to = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: -FRAME_SIZE }
        p = obj::appendp(p, newprog)
        p.as = AADDI
        p.from = obj::Addr { type: obj::TYPE_CONST, offset: -FRAME_SIZE }
        p.reg = REG_SP
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_SP }
        p.spadj = FRAME_SIZE
        p = obj::appendp(p, newprog)
        p.as = AMOV
        p.from = obj::Addr { type: obj::TYPE_REG, reg: REG_CTXT }
        p.to = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: 8 }
        p = obj::appendp(p, newprog)
        p.as = obj::ACALL
        p.to.type = obj::TYPE_BRANCH
        p.to.sym = ctxt.lookup_abi(ctxt.flag_maymorestack, cursym.attribute.abi())
        jal_to_sym(ctxt, p, REG_X5)
        p = obj::appendp(p, newprog)
        p.as = AMOV
        p.from = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: 8 }
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_CTXT }
        p = obj::appendp(p, newprog)
        p.as = AMOV
        p.from = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: 0 }
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_LR }
        p = obj::appendp(p, newprog)
        p.as = AADDI
        p.from = obj::Addr { type: obj::TYPE_CONST, offset: FRAME_SIZE }
        p.reg = REG_SP
        p.to = obj::Addr { type: obj::TYPE_REG, reg: REG_SP }
        p.spadj = -FRAME_SIZE
        p = cursym.func().unspill_register_args(p, newprog)
        p = ctxt.end_unsafe_point(p, newprog, -1)
    }
    let start_pred = p
    p = obj::appendp(p, newprog)
    p.as = AMOV
    p.from.type = obj::TYPE_MEM
    p.from.reg = REGG
    p.from.offset = 2 * (ctxt.arch.arch.ptr_size as int64)
    if cursym.attribute.c_func() {
        p.from.offset = 3 * (ctxt.arch.arch.ptr_size as int64)
    }
    p.to.type = obj::TYPE_REG
    p.to.reg = REG_X6
    p = ctxt.start_unsafe_point(p, newprog)
    let mutable to_done: &obj::Prog = nil
    let mutable to_more: &obj::Prog = nil
    if framesize <= abi::STACK_SMALL {
        p = obj::appendp(p, newprog)
        p.as = ABLTU
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_X6
        p.reg = REG_SP
        p.to.type = obj::TYPE_BRANCH
        to_done = p
    } else {
        let offset = framesize - abi::STACK_SMALL
        if framesize > abi::STACK_BIG {
            p = obj::appendp(p, newprog)
            p.as = AMOV
            p.from.type = obj::TYPE_CONST
            p.from.offset = offset
            p.to.type = obj::TYPE_REG
            p.to.reg = REG_X7
            p = obj::appendp(p, newprog)
            p.as = ABLTU
            p.from.type = obj::TYPE_REG
            p.from.reg = REG_SP
            p.reg = REG_X7
            p.to.type = obj::TYPE_BRANCH
            to_more = p
        }
        p = obj::appendp(p, newprog)
        p.as = AADDI
        p.from.type = obj::TYPE_CONST
        p.from.offset = -offset
        p.reg = REG_SP
        p.to.type = obj::TYPE_REG
        p.to.reg = REG_X7
        p = obj::appendp(p, newprog)
        p.as = ABLTU
        p.from.type = obj::TYPE_REG
        p.from.reg = REG_X6
        p.reg = REG_X7
        p.to.type = obj::TYPE_BRANCH
        to_done = p
    }
    p = ctxt.emit_entry_stack_map(cursym, p, newprog)
    p = cursym.func().spill_register_args(p, newprog)
    p = obj::appendp(p, newprog)
    p.as = obj::ACALL
    p.to.type = obj::TYPE_BRANCH
    if cursym.attribute.c_func() {
        p.to.sym = ctxt.lookup("runtime.morestackc")
    } else if not cursym.func().text.from.sym.attribute.need_ctxt() {
        p.to.sym = ctxt.lookup("runtime.morestack_noctxt")
    } else {
        p.to.sym = ctxt.lookup("runtime.morestack")
    }
    if to_more != nil {
        to_more.to.set_target(p)
    }
    jal_to_sym(ctxt, p, REG_X5)
    p = ctxt.end_unsafe_point(p, newprog, -1)
    p = cursym.func().unspill_register_args(p, newprog)
    p = obj::appendp(p, newprog)
    p.as = AJAL
    p.to = obj::Addr { type: obj::TYPE_BRANCH }
    p.from = obj::Addr { type: obj::TYPE_REG, reg: REG_ZERO }
    p.to.set_target(start_pred.link)
    p = obj::appendp(p, newprog)
    p.as = obj::ANOP
    to_done.to.set_target(p)
    return p
}

// sign_extend sign extends val starting at bit bit.
function sign_extend(val: int64, bit: uint) -> int64 {
    return (val << (64 - bit)) >> (64 - bit)
}

// split32_bit_immediate splits a signed 32-bit immediate into a signed 20-bit
// upper immediate and a signed 12-bit lower immediate to be added to the upper
// result. For example, high may be used in LUI and low in a following ADDI to
// generate a full 32-bit constant.
export function split32_bit_immediate(imm: int64) -> (int64, int64, Error) {
    let mutable low: int64 = 0
    let mutable high: int64 = 0
    {
        let err = imm_i_fits(imm, 32)
        if err != nil {
            return (0, 0, err)
        }
    }
    {
        let err = imm_i_fits(imm, 12)
        if err == nil {
            return (imm, 0, nil)
        }
    }
    high = imm >> 12
    if imm & (1 << 11) != 0 {
        high += 1
    }
    low = sign_extend(imm, 12)
    high = sign_extend(high, 20)
    return (low, high, nil)
}

function reg_val(r: uint32, min: uint32, max: uint32) -> uint32 {
    if r < min or r > max {
        panic(fmt::sprintf("register out of range, want %d <= %d <= %d", min, r, max))
    }
    return r - min
}

// reg_ci returns an integer register for use in a compressed instruction.
function reg_ci(r: uint32) -> uint32 {
    return reg_val(r, REG_X8, REG_X15)
}

// reg_cf returns a float register for use in a compressed instruction.
function reg_cf(r: uint32) -> uint32 {
    return reg_val(r, REG_F8, REG_F15)
}

// reg_i returns an integer register.
function reg_i(r: uint32) -> uint32 {
    return reg_val(r, REG_X0, REG_X31)
}

// reg_f returns a float register.
function reg_f(r: uint32) -> uint32 {
    return reg_val(r, REG_F0, REG_F31)
}

// reg_v returns a vector register.
function reg_v(r: uint32) -> uint32 {
    return reg_val(r, REG_V0, REG_V31)
}

// imm_even checks that the immediate is a multiple of two. If it
// is not, an error is returned.
function imm_even(x: int64) -> Error {
    if x & 1 != 0 {
        return fmt::errorf("immediate %#x is not a multiple of two", x)
    }
    return nil
}

function imm_fits(x: int64, nbits: uint, signed: boolean) -> Error {
    let mutable label = "unsigned"
    let mutable min = 0 as int64
    let mutable max = ((1 as int64) << nbits) - 1
    if signed {
        label = "signed"
        let sbits = nbits - 1
        (min, max) = (((-1) as int64) << sbits, ((1 as int64) << sbits) - 1)
    }
    if x < min or x > max {
        if nbits <= 16 {
            return fmt::errorf("%s immediate %d must be in range [%d, %d] (%d bits)", label, x, min, max, nbits)
        }
        return fmt::errorf("%s immediate %#x must be in range [%#x, %#x] (%d bits)", label, x, min, max, nbits)
    }
    return nil
}

// imm_i_fits checks whether the immediate value x fits in nbits bits
// as a signed integer. If it does not, an error is returned.
function imm_i_fits(x: int64, nbits: uint) -> Error {
    return imm_fits(x, nbits, true)
}

// imm_i extracts the signed integer of the specified size from an immediate.
function imm_i(as: obj::As, imm: int64, nbits: uint) -> uint32 {
    {
        let err = imm_i_fits(imm, nbits)
        if err != nil {
            panic(fmt::sprintf("%v: %v", as, err))
        }
    }
    return (imm as uint32) & ((1 << nbits) - 1)
}

function want_imm_i(mutable ctxt: &obj::Link, ins: &Instruction, imm: int64, nbits: uint) {
    {
        let err = imm_i_fits(imm, nbits)
        if err != nil {
            ctxt.diag("%v: %v", ins, err)
        }
    }
}

// imm_u_fits checks whether the immediate value x fits in nbits bits
// as an unsigned integer. If it does not, an error is returned.
function imm_u_fits(x: int64, nbits: uint) -> Error {
    return imm_fits(x, nbits, false)
}

// imm_u extracts the unsigned integer of the specified size from an immediate.
function imm_u(as: obj::As, imm: int64, nbits: uint) -> uint32 {
    {
        let err = imm_u_fits(imm, nbits)
        if err != nil {
            panic(fmt::sprintf("%v: %v", as, err))
        }
    }
    return (imm as uint32) & ((1 << nbits) - 1)
}

function want_imm_u(mutable ctxt: &obj::Link, ins: &Instruction, imm: int64, nbits: uint) {
    {
        let err = imm_u_fits(imm, nbits)
        if err != nil {
            ctxt.diag("%v: %v", ins, err)
        }
    }
}

function is_scaled_imm_i(imm: int64, nbits: uint, scale: int64) -> boolean {
    return imm_fits(imm, nbits, true) == nil and imm % scale == 0
}

function is_scaled_imm_u(imm: int64, nbits: uint, scale: int64) -> boolean {
    return imm_fits(imm, nbits, false) == nil and imm % scale == 0
}

function want_scaled_imm(mutable ctxt: &obj::Link, ins: &Instruction, imm: int64, nbits: uint, scale: int64, signed: boolean) {
    {
        let err = imm_fits(imm, nbits, signed)
        if err != nil {
            ctxt.diag("%v: %v", ins, err)
            return
        }
    }
    if imm % scale != 0 {
        ctxt.diag("%v: unsigned immediate %d must be a multiple of %d", ins, imm, scale)
    }
}

function want_scaled_imm_i(ctxt: &obj::Link, ins: &Instruction, imm: int64, nbits: uint, scale: int64) {
    want_scaled_imm(ctxt, ins, imm, nbits, scale, true)
}

function want_scaled_imm_u(ctxt: &obj::Link, ins: &Instruction, imm: int64, nbits: uint, scale: int64) {
    want_scaled_imm(ctxt, ins, imm, nbits, scale, false)
}

function want_reg(mutable ctxt: &obj::Link, ins: &Instruction, pos: string, descr: string, r: uint32, min: uint32, max: uint32) {
    if r < min or r > max {
        let mutable suffix: string = ""
        if r != obj::REG_NONE {
            suffix = fmt::sprintf(" but got non-%s register %s", descr, reg_name(r as integer))
        }
        ctxt.diag("%v: expected %s register in %s position%s", ins, descr, pos, suffix)
    }
}

function want_none_reg(mutable ctxt: &obj::Link, ins: &Instruction, pos: string, r: uint32) {
    if r != obj::REG_NONE {
        ctxt.diag("%v: expected no register in %s but got register %s", ins, pos, reg_name(r as integer))
    }
}

// want_int_reg checks that r is an integer register.
function want_int_reg(ctxt: &obj::Link, ins: &Instruction, pos: string, r: uint32) {
    want_reg(ctxt, ins, pos, "integer", r, REG_X0, REG_X31)
}

function is_int_prime_reg(r: uint32) -> boolean {
    return r >= REG_X8 and r <= REG_X15
}

// want_int_prime_reg checks that r is an integer register that can be used
// in a prime register field of a compressed instruction.
function want_int_prime_reg(ctxt: &obj::Link, ins: &Instruction, pos: string, r: uint32) {
    want_reg(ctxt, ins, pos, "integer prime", r, REG_X8, REG_X15)
}

// want_float_reg checks that r is a floating-point register.
function want_float_reg(ctxt: &obj::Link, ins: &Instruction, pos: string, r: uint32) {
    want_reg(ctxt, ins, pos, "float", r, REG_F0, REG_F31)
}

function is_float_prime_reg(r: uint32) -> boolean {
    return r >= REG_F8 and r <= REG_F15
}

// want_float_prime_reg checks that r is an floating-point register that can
// be used in a prime register field of a compressed instruction.
function want_float_prime_reg(ctxt: &obj::Link, ins: &Instruction, pos: string, r: uint32) {
    want_reg(ctxt, ins, pos, "float prime", r, REG_F8, REG_F15)
}

// want_vector_reg checks that r is a vector register.
function want_vector_reg(ctxt: &obj::Link, ins: &Instruction, pos: string, r: uint32) {
    want_reg(ctxt, ins, pos, "vector", r, REG_V0, REG_V31)
}

// want_even_offset checks that the offset is a multiple of two.
function want_even_offset(mutable ctxt: &obj::Link, ins: &Instruction, offset: int64) {
    {
        let err = imm_even(offset)
        if err != nil {
            ctxt.diag("%v: %v", ins, err)
        }
    }
}

function validate_ca(mutable ctxt: &obj::Link, ins: &Instruction) {
    want_int_prime_reg(ctxt, ins, "rd", ins.rd)
    if ins.rd != ins.rs1 {
        ctxt.diag("%v: rd must be the same as rs1", ins)
    }
    want_int_prime_reg(ctxt, ins, "rs2", ins.rs2)
}

function validate_cb(mutable ctxt: &obj::Link, ins: &Instruction) {
    if (ins.as == ACSRAI or ins.as == ACSRLI) and ins.imm == 0 {
        ctxt.diag("%v: immediate cannot be zero", ins)
    } else if ins.as == ACSRAI or ins.as == ACSRLI {
        want_imm_u(ctxt, ins, ins.imm, 6)
    } else if ins.as == ACBEQZ or ins.as == ACBNEZ {
        want_imm_i(ctxt, ins, ins.imm, 9)
    } else {
        want_imm_i(ctxt, ins, ins.imm, 6)
    }
    if ins.as == ACBEQZ or ins.as == ACBNEZ {
        want_none_reg(ctxt, ins, "rd", ins.rd)
        want_int_prime_reg(ctxt, ins, "rs1", ins.rs1)
    } else {
        want_int_prime_reg(ctxt, ins, "rd", ins.rd)
        if ins.rd != ins.rs1 {
            ctxt.diag("%v: rd must be the same as rs1", ins)
        }
    }
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
}

function validate_ci(mutable ctxt: &obj::Link, ins: &Instruction) {
    if ins.as != ACNOP and ins.rd == REG_X0 {
        ctxt.diag("%v: cannot use register X0 in rd", ins)
    }
    if ins.as == ACLUI and ins.rd == REG_X2 {
        ctxt.diag("%v: cannot use register SP/X2 in rd", ins)
    }
    if ins.as != ACLI and ins.as != ACLUI and ins.as != ACLWSP and ins.as != ACLDSP and ins.as != ACFLDSP and ins.rd != ins.rs1 {
        ctxt.diag("%v: rd must be the same as rs1", ins)
    }
    if ins.as == ACADDI16_SP and ins.rd != REG_SP {
        ctxt.diag("%v: rd must be SP/X2", ins)
    }
    if (ins.as == ACLWSP or ins.as == ACLDSP or ins.as == ACFLDSP) and ins.rs2 != REG_SP {
        ctxt.diag("%v: rs2 must be SP/X2", ins)
    }
    if (ins.as == ACADDI or ins.as == ACADDI16_SP or ins.as == ACLUI or ins.as == ACSLLI) and ins.imm == 0 {
        ctxt.diag("%v: immediate cannot be zero", ins)
    } else if ins.as == ACSLLI {
        want_imm_u(ctxt, ins, ins.imm, 6)
    } else if ins.as == ACLWSP {
        want_scaled_imm_u(ctxt, ins, ins.imm, 8, 4)
    } else if ins.as == ACLDSP or ins.as == ACFLDSP {
        want_scaled_imm_u(ctxt, ins, ins.imm, 9, 8)
    } else if ins.as == ACADDI16_SP {
        want_scaled_imm_i(ctxt, ins, ins.imm, 10, 16)
    } else {
        want_imm_i(ctxt, ins, ins.imm, 6)
    }
    when ins.as is {
        ACNOP | ACADDI | ACADDIW | ACSLLI => {
            want_int_reg(ctxt, ins, "rd", ins.rd)
            want_int_reg(ctxt, ins, "rs1", ins.rs1)
            want_none_reg(ctxt, ins, "rs2", ins.rs2)
        }
        ACLWSP | ACLDSP => {
            want_int_reg(ctxt, ins, "rd", ins.rd)
            want_none_reg(ctxt, ins, "rs1", ins.rs1)
            want_int_reg(ctxt, ins, "rs2", ins.rs2)
        }
        ACFLDSP => {
            want_float_reg(ctxt, ins, "rd", ins.rd)
            want_none_reg(ctxt, ins, "rs1", ins.rs1)
            want_int_reg(ctxt, ins, "rs2", ins.rs2)
        }
        ACADDI16_SP => {
            want_int_reg(ctxt, ins, "rd", ins.rd)
            want_int_reg(ctxt, ins, "rs1", ins.rs1)
            want_none_reg(ctxt, ins, "rs2", ins.rs2)
        }
        _ => {
            want_int_reg(ctxt, ins, "rd", ins.rd)
            want_none_reg(ctxt, ins, "rs1", ins.rs1)
            want_none_reg(ctxt, ins, "rs2", ins.rs2)
        }
    }
}

function validate_ciw(mutable ctxt: &obj::Link, ins: &Instruction) {
    want_scaled_imm_u(ctxt, ins, ins.imm, 10, 4)
    want_int_prime_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    if ins.imm == 0 {
        ctxt.diag("%v: immediate cannot be zero", ins)
    }
    if ins.rs1 != REG_SP {
        ctxt.diag("%v: SP/X2 must be in rs1", ins)
    }
}

function validate_cj(mutable ctxt: &obj::Link, ins: &Instruction) {
    want_even_offset(ctxt, ins, ins.imm)
    want_imm_i(ctxt, ins, ins.imm, 12)
    if ins.as != ACJ {
        want_none_reg(ctxt, ins, "rd", ins.rd)
        want_int_reg(ctxt, ins, "rs1", ins.rs1)
        want_int_reg(ctxt, ins, "rs2", ins.rs2)
        if ins.rs1 == REG_X0 {
            ctxt.diag("%v: cannot use register X0 in rs1", ins)
        }
    }
}

function validate_cl(ctxt: &obj::Link, ins: &Instruction) {
    if ins.as == ACLW {
        want_scaled_imm_u(ctxt, ins, ins.imm, 7, 4)
    } else if ins.as == ACLD or ins.as == ACFLD {
        want_scaled_imm_u(ctxt, ins, ins.imm, 8, 8)
    } else {
        want_imm_i(ctxt, ins, ins.imm, 5)
    }
    if ins.as == ACFLD {
        want_float_prime_reg(ctxt, ins, "rd", ins.rd)
    } else {
        want_int_prime_reg(ctxt, ins, "rd", ins.rd)
    }
    want_int_prime_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
}

function validate_cr(mutable ctxt: &obj::Link, ins: &Instruction) {
    when ins.as is {
        ACJR | ACJALR => {
            want_none_reg(ctxt, ins, "rd", ins.rd)
            want_int_reg(ctxt, ins, "rs1", ins.rs1)
            want_none_reg(ctxt, ins, "rs2", ins.rs2)
            if ins.rs1 == REG_X0 {
                ctxt.diag("%v: cannot use register X0 in rs1", ins)
            }
        }
        ACMV => {
            want_int_reg(ctxt, ins, "rd", ins.rd)
            want_none_reg(ctxt, ins, "rs1", ins.rs1)
            want_int_reg(ctxt, ins, "rs2", ins.rs2)
            if ins.rd == REG_X0 {
                ctxt.diag("%v: cannot use register X0 in rd", ins)
            }
            if ins.rs2 == REG_X0 {
                ctxt.diag("%v: cannot use register X0 in rs2", ins)
            }
        }
        ACEBREAK => {
            want_none_reg(ctxt, ins, "rd", ins.rd)
            want_none_reg(ctxt, ins, "rs1", ins.rs1)
            want_none_reg(ctxt, ins, "rs2", ins.rs2)
        }
        ACADD => {
            want_int_reg(ctxt, ins, "rd", ins.rd)
            if ins.rd == REG_X0 {
                ctxt.diag("%v: cannot use register X0 in rd", ins)
            }
            if ins.rd != ins.rs1 {
                ctxt.diag("%v: rd must be the same as rs1", ins)
            }
            want_int_reg(ctxt, ins, "rs2", ins.rs2)
            if ins.rs2 == REG_X0 {
                ctxt.diag("%v: cannot use register X0 in rs2", ins)
            }
        }
    }
}

function validate_cs(ctxt: &obj::Link, ins: &Instruction) {
    if ins.as == ACSW {
        want_scaled_imm_u(ctxt, ins, ins.imm, 7, 4)
    } else if ins.as == ACSD or ins.as == ACFSD {
        want_scaled_imm_u(ctxt, ins, ins.imm, 8, 8)
    } else {
        want_imm_i(ctxt, ins, ins.imm, 5)
    }
    want_none_reg(ctxt, ins, "rd", ins.rd)
    want_int_prime_reg(ctxt, ins, "rs1", ins.rs1)
    if ins.as == ACFSD {
        want_float_prime_reg(ctxt, ins, "rs2", ins.rs2)
    } else {
        want_int_prime_reg(ctxt, ins, "rs2", ins.rs2)
    }
}

function validate_css(mutable ctxt: &obj::Link, ins: &Instruction) {
    if ins.rd != REG_SP {
        ctxt.diag("%v: rd must be SP/X2", ins)
    }
    if ins.as == ACSWSP {
        want_scaled_imm_u(ctxt, ins, ins.imm, 8, 4)
    } else if ins.as == ACSDSP or ins.as == ACFSDSP {
        want_scaled_imm_u(ctxt, ins, ins.imm, 9, 8)
    } else {
        want_imm_i(ctxt, ins, ins.imm, 6)
    }
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    if ins.as == ACFSDSP {
        want_float_reg(ctxt, ins, "rs2", ins.rs2)
    } else {
        want_int_reg(ctxt, ins, "rs2", ins.rs2)
    }
}

function validate_rii(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_riii(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rfff(ctxt: &obj::Link, ins: &Instruction) {
    want_float_reg(ctxt, ins, "rd", ins.rd)
    want_float_reg(ctxt, ins, "rs1", ins.rs1)
    want_float_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rffff(ctxt: &obj::Link, ins: &Instruction) {
    want_float_reg(ctxt, ins, "rd", ins.rd)
    want_float_reg(ctxt, ins, "rs1", ins.rs1)
    want_float_reg(ctxt, ins, "rs2", ins.rs2)
    want_float_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rffi(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_float_reg(ctxt, ins, "rs1", ins.rs1)
    want_float_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rfi(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_float_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rfv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_float_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rff(ctxt: &obj::Link, ins: &Instruction) {
    want_float_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_float_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rif(ctxt: &obj::Link, ins: &Instruction) {
    want_float_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_riv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rvf(ctxt: &obj::Link, ins: &Instruction) {
    want_float_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rvfv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_float_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rvi(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rviv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rvv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rv_vi(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_i(ctxt, ins, ins.imm, 5)
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rv_vu(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_u(ctxt, ins, ins.imm, 5)
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_rvvv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_vector_reg(ctxt, ins, "vs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_iii(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_i(ctxt, ins, ins.imm, 12)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_if(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_i(ctxt, ins, ins.imm, 12)
    want_float_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_iv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_iiiv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_iviv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_si(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_i(ctxt, ins, ins.imm, 12)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_sf(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_i(ctxt, ins, ins.imm, 12)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_float_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_sv(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_vector_reg(ctxt, ins, "vs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_svii(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_sviv(ctxt: &obj::Link, ins: &Instruction) {
    want_vector_reg(ctxt, ins, "vd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_vector_reg(ctxt, ins, "vs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_b(ctxt: &obj::Link, ins: &Instruction) {
    want_even_offset(ctxt, ins, ins.imm)
    want_imm_i(ctxt, ins, ins.imm, 13)
    want_none_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_u(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_i(ctxt, ins, ins.imm, 20)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_j(ctxt: &obj::Link, ins: &Instruction) {
    want_even_offset(ctxt, ins, ins.imm)
    want_imm_i(ctxt, ins, ins.imm, 21)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_none_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_vsetvli(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_u(ctxt, ins, ins.imm, 11)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_vsetivli(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_u(ctxt, ins, ins.imm, 10)
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_imm_u(ctxt, ins, ins.rs1 as int64, 5)
    want_none_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_vsetvl(ctxt: &obj::Link, ins: &Instruction) {
    want_int_reg(ctxt, ins, "rd", ins.rd)
    want_int_reg(ctxt, ins, "rs1", ins.rs1)
    want_int_reg(ctxt, ins, "rs2", ins.rs2)
    want_none_reg(ctxt, ins, "rs3", ins.rs3)
}

function validate_raw(ctxt: &obj::Link, ins: &Instruction) {
    want_imm_u(ctxt, ins, ins.imm, 32)
}

// compressed_encoding returns the fixed instruction encoding for a compressed
// instruction.
function compressed_encoding(as: obj::As) -> uint32 {
    let enc = encode(as)
    if enc == nil {
        panic("compressedEncoding: could not encode instruction")
    }
    let mutable op = 0 as uint32
    when as is {
        ACSUB => {
            op = (0b100011 << 10) | (0b00 << 5)
        }
        ACXOR => {
            op = (0b100011 << 10) | (0b01 << 5)
        }
        ACOR => {
            op = (0b100011 << 10) | (0b10 << 5)
        }
        ACAND => {
            op = (0b100011 << 10) | (0b11 << 5)
        }
        ACSUBW => {
            op = (0b100111 << 10) | (0b00 << 5)
        }
        ACADDW => {
            op = (0b100111 << 10) | (0b01 << 5)
        }
        ACBEQZ => {
            op = 0b110 << 13
        }
        ACBNEZ => {
            op = 0b111 << 13
        }
        ACANDI => {
            op = (0b100 << 13) | (0b10 << 10)
        }
        ACSRAI => {
            op = (0b100 << 13) | (0b01 << 10)
        }
        ACSRLI => {
            op = (0b100 << 13) | (0b00 << 10)
        }
        ACLI => {
            op = 0b010 << 13
        }
        ACLUI => {
            op = 0b011 << 13
        }
        ACLWSP => {
            op = 0b010 << 13
        }
        ACLDSP => {
            op = 0b011 << 13
        }
        ACFLDSP => {
            op = 0b001 << 13
        }
        ACADDIW => {
            op = 0b001 << 13
        }
        ACADDI16_SP => {
            op = 0b011 << 13
        }
        ACADDI4_SPN => {
            op = 0b000 << 13
        }
        ACJ => {
            op = 0b101 << 13
        }
        ACLW => {
            op = 0b010 << 13
        }
        ACLD => {
            op = 0b011 << 13
        }
        ACFLD => {
            op = 0b001 << 13
        }
        ACJR => {
            op = 0b1000 << 12
        }
        ACMV => {
            op = 0b1000 << 12
        }
        ACEBREAK => {
            op = 0b1001 << 12
        }
        ACJALR => {
            op = 0b1001 << 12
        }
        ACADD => {
            op = 0b1001 << 12
        }
        ACSW => {
            op = 0b110 << 13
        }
        ACSD => {
            op = 0b111 << 13
        }
        ACFSD => {
            op = 0b101 << 13
        }
        ACSWSP => {
            op = 0b110 << 13
        }
        ACSDSP => {
            op = 0b111 << 13
        }
        ACFSDSP => {
            op = 0b101 << 13
        }
    }
    return op | enc.opcode
}

// encode_bit_pattern encodes an immediate value by extracting the specified
// bit pattern from the given immediate. Each value in the pattern specifies
// the position of the bit to extract from the immediate, which are then
// encoded in sequence.
function encode_bit_pattern(imm: uint32, pattern: [integer]) -> uint32 {
    let mutable out_imm = 0 as uint32
    for bit in pattern {
        out_imm = (out_imm << 1) | ((imm >> bit) & 1)
    }
    return out_imm
}

// encode_ca encodes a compressed arithmetic (CA-type) instruction.
function encode_ca(ins: &Instruction) -> uint32 {
    return compressed_encoding(ins.as) | (reg_ci(ins.rd) << 7) | (reg_ci(ins.rs2) << 2)
}

// encode_cb_immediate_inner encodes an immediate for a CB-type RISC-V instruction.
function encode_cb_immediate_inner(imm: uint32) -> uint32 {
    let bits = encode_bit_pattern(imm, [8, 4, 3, 7, 6, 2, 1, 5])
    return ((bits >> 5) << 10) | ((bits & 0x1f) << 2)
}

// encode_cb encodes a compressed branch (CB-type) instruction.
function encode_cb(ins: &Instruction) -> uint32 {
    let mutable imm = 0 as uint32
    if ins.as == ACBEQZ or ins.as == ACBNEZ {
        imm = imm_i(ins.as, ins.imm, 9)
        imm = encode_bit_pattern(imm, [8, 4, 3, 7, 6, 2, 1, 5])
    } else if ins.as == ACANDI {
        imm = imm_i(ins.as, ins.imm, 6)
        imm = ((imm >> 5) << 7) | (imm & 0x1f)
    } else if ins.as == ACSRAI or ins.as == ACSRLI {
        imm = imm_u(ins.as, ins.imm, 6)
        imm = ((imm >> 5) << 7) | (imm & 0x1f)
    }
    return compressed_encoding(ins.as) | ((imm >> 5) << 10) | (reg_ci(ins.rs1) << 7) | ((imm & 0x1f) << 2)
}

// encode_ci encodes a compressed immediate (CI-type) instruction.
function encode_ci(ins: &Instruction) -> uint32 {
    let mutable imm = ins.imm as uint32
    if ins.as == ACLWSP {
        imm = encode_bit_pattern(imm, [5, 4, 3, 2, 7, 6])
    } else if ins.as == ACLDSP or ins.as == ACFLDSP {
        imm = encode_bit_pattern(imm, [5, 4, 3, 8, 7, 6])
    } else if ins.as == ACADDI16_SP {
        imm = encode_bit_pattern(imm, [9, 4, 6, 8, 7, 5])
    }
    let mutable rd = 0 as uint32
    if ins.as == ACFLDSP {
        rd = reg_f(ins.rd)
    } else {
        rd = reg_i(ins.rd)
    }
    return compressed_encoding(ins.as) | (((imm >> 5) & 0x1) << 12) | (rd << 7) | ((imm & 0x1f) << 2)
}

// encode_ciw encodes a compressed immediate wide (CIW-type) instruction.
function encode_ciw(ins: &Instruction) -> uint32 {
    let mutable imm = ins.imm as uint32
    if ins.as == ACADDI4_SPN {
        imm = encode_bit_pattern(imm, [5, 4, 9, 8, 7, 6, 2, 3])
    }
    return compressed_encoding(ins.as) | (imm << 5) | (reg_ci(ins.rd) << 2)
}

// encode_cj_immediate_inner encodes an immediate for a CJ-type RISC-V instruction.
function encode_cj_immediate_inner(imm: uint32) -> uint32 {
    let bits = encode_bit_pattern(imm, [11, 4, 9, 8, 10, 6, 7, 3, 2, 1, 5])
    return bits << 2
}

// encode_cj encodes a compressed jump (CJ-type) instruction.
function encode_cj(ins: &Instruction) -> uint32 {
    return compressed_encoding(ins.as) | encode_cj_immediate_inner(ins.imm as uint32)
}

// encode_cl encodes a compressed load (CL-type) instruction.
function encode_cl(ins: &Instruction) -> uint32 {
    let mutable imm = ins.imm as uint32
    if ins.as == ACLW {
        imm = encode_bit_pattern(imm, [5, 4, 3, 2, 6])
    } else if ins.as == ACLD or ins.as == ACFLD {
        imm = encode_bit_pattern(imm, [5, 4, 3, 7, 6])
    }
    let mutable rd = 0 as uint32
    if ins.as == ACFLD {
        rd = reg_cf(ins.rd)
    } else {
        rd = reg_ci(ins.rd)
    }
    return compressed_encoding(ins.as) | ((imm >> 2) << 10) | (reg_ci(ins.rs1) << 7) | ((imm & 0x3) << 5) | (rd << 2)
}

// encode_cr encodes a compressed register (CR-type) instruction.
function encode_cr(ins: &Instruction) -> uint32 {
    let mutable rs1 = 0 as uint32
    let mutable rs2 = 0 as uint32
    when ins.as is {
        ACJR | ACJALR => {
            rs1 = reg_i(ins.rs1)
        }
        ACMV => {
            (rs1, rs2) = (reg_i(ins.rd), reg_i(ins.rs2))
        }
        ACADD => {
            (rs1, rs2) = (reg_i(ins.rs1), reg_i(ins.rs2))
        }
    }
    return compressed_encoding(ins.as) | (rs1 << 7) | (rs2 << 2)
}

// encode_cs encodes a compressed store (CS-type) instruction.
function encode_cs(ins: &Instruction) -> uint32 {
    let mutable imm = ins.imm as uint32
    if ins.as == ACSW {
        imm = encode_bit_pattern(imm, [5, 4, 3, 2, 6])
    } else if ins.as == ACSD or ins.as == ACFSD {
        imm = encode_bit_pattern(imm, [5, 4, 3, 7, 6])
    }
    let mutable rs2 = 0 as uint32
    if ins.as == ACFSD {
        rs2 = reg_cf(ins.rs2)
    } else {
        rs2 = reg_ci(ins.rs2)
    }
    return compressed_encoding(ins.as) | (((imm >> 2) & 0x7) << 10) | (reg_ci(ins.rs1) << 7) | ((imm & 3) << 5) | (rs2 << 2)
}

// encode_css encodes a compressed stack-relative store (CSS-type) instruction.
function encode_css(ins: &Instruction) -> uint32 {
    let mutable imm = ins.imm as uint32
    if ins.as == ACSWSP {
        imm = encode_bit_pattern(imm, [5, 4, 3, 2, 7, 6])
    } else if ins.as == ACSDSP or ins.as == ACFSDSP {
        imm = encode_bit_pattern(imm, [5, 4, 3, 8, 7, 6])
    }
    let mutable rs2 = 0 as uint32
    if ins.as == ACFSDSP {
        rs2 = reg_f(ins.rs2)
    } else {
        rs2 = reg_i(ins.rs2)
    }
    return compressed_encoding(ins.as) | (imm << 7) | (rs2 << 2)
}

// encode_r encodes an R-type RISC-V instruction.
function encode_r(as: obj::As, mutable rs1: uint32, mutable rs2: uint32, rd: uint32, mutable funct3: uint32, mutable funct7: uint32) -> uint32 {
    let enc = encode(as)
    if enc == nil {
        panic("encodeR: could not encode instruction")
    }
    if enc.rs1 != 0 and rs1 != 0 {
        panic("encodeR: instruction uses rs1, but rs1 is nonzero")
    }
    if enc.rs2 != 0 and rs2 != 0 {
        panic("encodeR: instruction uses rs2, but rs2 is nonzero")
    }
    funct3 |= enc.funct3
    funct7 |= enc.funct7
    rs1 |= enc.rs1
    rs2 |= enc.rs2
    return (funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | enc.opcode
}

// encode_r4 encodes an R4-type RISC-V instruction.
function encode_r4(as: obj::As, rs1: uint32, rs2: uint32, rs3: uint32, rd: uint32, funct3: uint32, mutable funct2: uint32) -> uint32 {
    let enc = encode(as)
    if enc == nil {
        panic("encodeR4: could not encode instruction")
    }
    if enc.rs2 != 0 {
        panic("encodeR4: instruction uses rs2")
    }
    funct2 |= enc.funct7
    if funct2 & ~(3 as uint32) != 0 {
        panic("encodeR4: funct2 requires more than 2 bits")
    }
    return (rs3 << 27) | (funct2 << 25) | (rs2 << 20) | (rs1 << 15) | (enc.funct3 << 12) | (funct3 << 12) | (rd << 7) | enc.opcode
}

function encode_rii(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_i(ins.rs1), 0, reg_i(ins.rd), ins.funct3, ins.funct7)
}

function encode_riii(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_i(ins.rs1), reg_i(ins.rs2), reg_i(ins.rd), ins.funct3, ins.funct7)
}

function encode_rfff(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_f(ins.rs1), reg_f(ins.rs2), reg_f(ins.rd), ins.funct3, ins.funct7)
}

function encode_rffff(ins: &Instruction) -> uint32 {
    return encode_r4(ins.as, reg_f(ins.rs1), reg_f(ins.rs2), reg_f(ins.rs3), reg_f(ins.rd), ins.funct3, ins.funct7)
}

function encode_rffi(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_f(ins.rs1), reg_f(ins.rs2), reg_i(ins.rd), ins.funct3, ins.funct7)
}

function encode_rfi(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_f(ins.rs2), 0, reg_i(ins.rd), ins.funct3, ins.funct7)
}

function encode_rff(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_f(ins.rs2), 0, reg_f(ins.rd), ins.funct3, ins.funct7)
}

function encode_rfv(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_f(ins.rs2), 0, reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rif(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_i(ins.rs2), 0, reg_f(ins.rd), ins.funct3, ins.funct7)
}

function encode_riv(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_i(ins.rs2), 0, reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rvf(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, 0, reg_v(ins.rs2), reg_f(ins.rd), ins.funct3, ins.funct7)
}

function encode_rvfv(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_f(ins.rs1), reg_v(ins.rs2), reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rvi(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, 0, reg_v(ins.rs2), reg_i(ins.rd), ins.funct3, ins.funct7)
}

function encode_rviv(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_i(ins.rs1), reg_v(ins.rs2), reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rvv(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, 0, reg_v(ins.rs2), reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rv_vi(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, imm_i(ins.as, ins.imm, 5), reg_v(ins.rs2), reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rv_vu(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, imm_u(ins.as, ins.imm, 5), reg_v(ins.rs2), reg_v(ins.rd), ins.funct3, ins.funct7)
}

function encode_rvvv(ins: &Instruction) -> uint32 {
    return encode_r(ins.as, reg_v(ins.rs1), reg_v(ins.rs2), reg_v(ins.rd), ins.funct3, ins.funct7)
}

// encode_i encodes an I-type RISC-V instruction.
function encode_i(as: obj::As, rs1: uint32, rd: uint32, mutable imm: uint32, funct7: uint32) -> uint32 {
    let enc = encode(as)
    if enc == nil {
        panic("encodeI: could not encode instruction")
    }
    imm |= enc.csr as uint32
    return (funct7 << 25) | (imm << 20) | (rs1 << 15) | (enc.funct3 << 12) | (rd << 7) | enc.opcode
}

function encode_iii(ins: &Instruction) -> uint32 {
    return encode_i(ins.as, reg_i(ins.rs1), reg_i(ins.rd), ins.imm as uint32, 0)
}

function encode_if(ins: &Instruction) -> uint32 {
    return encode_i(ins.as, reg_i(ins.rs1), reg_f(ins.rd), ins.imm as uint32, 0)
}

function encode_iv(ins: &Instruction) -> uint32 {
    return encode_i(ins.as, reg_i(ins.rs1), reg_v(ins.rd), ins.imm as uint32, ins.funct7)
}

function encode_iiiv(ins: &Instruction) -> uint32 {
    return encode_i(ins.as, reg_i(ins.rs1), reg_v(ins.rd), reg_i(ins.rs2), ins.funct7)
}

function encode_iviv(ins: &Instruction) -> uint32 {
    return encode_i(ins.as, reg_i(ins.rs1), reg_v(ins.rd), reg_v(ins.rs2), ins.funct7)
}

// encode_s encodes an S-type RISC-V instruction.
function encode_s(as: obj::As, rs1: uint32, mutable rs2: uint32, mutable imm: uint32, funct7: uint32) -> uint32 {
    let enc = encode(as)
    if enc == nil {
        panic("encodeS: could not encode instruction")
    }
    if enc.rs2 != 0 and rs2 != 0 {
        panic("encodeS: instruction uses rs2, but rs2 was nonzero")
    }
    rs2 |= enc.rs2
    imm |= (enc.csr as uint32) & ~(0x1f as uint32)
    return (funct7 << 25) | ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (enc.funct3 << 12) | ((imm & 0x1f) << 7) | enc.opcode
}

function encode_si(ins: &Instruction) -> uint32 {
    return encode_s(ins.as, reg_i(ins.rd), reg_i(ins.rs1), ins.imm as uint32, 0)
}

function encode_sf(ins: &Instruction) -> uint32 {
    return encode_s(ins.as, reg_i(ins.rd), reg_f(ins.rs1), ins.imm as uint32, 0)
}

function encode_sv(ins: &Instruction) -> uint32 {
    return encode_s(ins.as, reg_i(ins.rd), 0, reg_v(ins.rs1), ins.funct7)
}

function encode_svii(ins: &Instruction) -> uint32 {
    return encode_s(ins.as, reg_i(ins.rs1), reg_i(ins.rs2), reg_v(ins.rd), ins.funct7)
}

function encode_sviv(ins: &Instruction) -> uint32 {
    return encode_s(ins.as, reg_i(ins.rs1), reg_v(ins.rs2), reg_v(ins.rd), ins.funct7)
}

// encode_b_immediate_inner encodes an immediate for a B-type RISC-V instruction.
function encode_b_immediate_inner(imm: uint32) -> uint32 {
    return ((imm >> 12) << 31) | (((imm >> 5) & 0x3f) << 25) | (((imm >> 1) & 0xf) << 8) | (((imm >> 11) & 0x1) << 7)
}

// encode_b encodes a B-type RISC-V instruction.
function encode_b(ins: &Instruction) -> uint32 {
    let imm = imm_i(ins.as, ins.imm, 13)
    let rs2 = reg_i(ins.rs1)
    let rs1 = reg_i(ins.rs2)
    let enc = encode(ins.as)
    if enc == nil {
        panic("encodeB: could not encode instruction")
    }
    return encode_b_immediate_inner(imm) | (rs2 << 20) | (rs1 << 15) | (enc.funct3 << 12) | enc.opcode
}

// encode_u encodes a U-type RISC-V instruction.
function encode_u(ins: &Instruction) -> uint32 {
    let imm = imm_i(ins.as, ins.imm, 20)
    let rd = reg_i(ins.rd)
    let enc = encode(ins.as)
    if enc == nil {
        panic("encodeU: could not encode instruction")
    }
    return (imm << 12) | (rd << 7) | enc.opcode
}

// encode_j_immediate_inner encodes an immediate for a J-type RISC-V instruction.
function encode_j_immediate_inner(imm: uint32) -> uint32 {
    return ((imm >> 20) << 31) | (((imm >> 1) & 0x3ff) << 21) | (((imm >> 11) & 0x1) << 20) | (((imm >> 12) & 0xff) << 12)
}

// encode_j encodes a J-type RISC-V instruction.
function encode_j(ins: &Instruction) -> uint32 {
    let imm = imm_i(ins.as, ins.imm, 21)
    let rd = reg_i(ins.rd)
    let enc = encode(ins.as)
    if enc == nil {
        panic("encodeJ: could not encode instruction")
    }
    return encode_j_immediate_inner(imm) | (rd << 7) | enc.opcode
}

function encode_vset(as: obj::As, rs1: uint32, rs2: uint32, rd: uint32) -> uint32 {
    let enc = encode(as)
    if enc == nil {
        panic("encodeVset: could not encode instruction")
    }
    return (enc.funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (enc.funct3 << 12) | (rd << 7) | enc.opcode
}

function encode_vsetvli(ins: &Instruction) -> uint32 {
    let vtype = imm_u(ins.as, ins.imm, 11)
    return encode_vset(ins.as, reg_i(ins.rs1), vtype, reg_i(ins.rd))
}

function encode_vsetivli(ins: &Instruction) -> uint32 {
    let vtype = imm_u(ins.as, ins.imm, 10)
    let avl = imm_u(ins.as, ins.rs1 as int64, 5)
    return encode_vset(ins.as, avl, vtype, reg_i(ins.rd))
}

function encode_vsetvl(ins: &Instruction) -> uint32 {
    return encode_vset(ins.as, reg_i(ins.rs1), reg_i(ins.rs2), reg_i(ins.rd))
}

function encode_raw_ins(ins: &Instruction) -> uint32 {
    return imm_u(ins.as, ins.imm, 32)
}

export function encode_b_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 13)
        if err != nil {
            return (0, err)
        }
    }
    {
        let err = imm_even(imm)
        if err != nil {
            return (0, err)
        }
    }
    return (encode_b_immediate_inner(imm as uint32) as int64, nil)
}

export function encode_cb_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 9)
        if err != nil {
            return (0, err)
        }
    }
    {
        let err = imm_even(imm)
        if err != nil {
            return (0, err)
        }
    }
    return (encode_cb_immediate_inner(imm as uint32) as int64, nil)
}

export function encode_cj_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 12)
        if err != nil {
            return (0, err)
        }
    }
    {
        let err = imm_even(imm)
        if err != nil {
            return (0, err)
        }
    }
    return (encode_cj_immediate_inner(imm as uint32) as int64, nil)
}

export function encode_i_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 12)
        if err != nil {
            return (0, err)
        }
    }
    return (imm << 20, nil)
}

export function encode_j_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 21)
        if err != nil {
            return (0, err)
        }
    }
    {
        let err = imm_even(imm)
        if err != nil {
            return (0, err)
        }
    }
    return (encode_j_immediate_inner(imm as uint32) as int64, nil)
}

export function encode_s_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 12)
        if err != nil {
            return (0, err)
        }
    }
    return (((imm >> 5) << 25) | ((imm & 0x1f) << 7), nil)
}

export function encode_u_immediate(imm: int64) -> (int64, Error) {
    {
        let err = imm_i_fits(imm, 20)
        if err != nil {
            return (0, err)
        }
    }
    return (imm << 12, nil)
}

export function encode_vector_type(vsew: int64, vlmul: int64, vtail: int64, vmask: int64) -> (int64, Error) {
    let vsew_so = vsew as SpecialOperand
    if vsew_so < SPOP_E8 or vsew_so > SPOP_E64 {
        return (-1, fmt::errorf("invalid vector selected element width %q", vsew_so))
    }
    let vlmul_so = vlmul as SpecialOperand
    if vlmul_so < SPOP_M1 or vlmul_so > SPOP_MF8 {
        return (-1, fmt::errorf("invalid vector register group multiplier %q", vlmul_so))
    }
    let vtail_so = vtail as SpecialOperand
    if vtail_so != SPOP_TA and vtail_so != SPOP_TU {
        return (-1, fmt::errorf("invalid vector tail policy %q", vtail_so))
    }
    let vmask_so = vmask as SpecialOperand
    if vmask_so != SPOP_MA and vmask_so != SPOP_MU {
        return (-1, fmt::errorf("invalid vector mask policy %q", vmask_so))
    }
    let vtype = (vmask_so.encode() << 7) | (vtail_so.encode() << 6) | (vsew_so.encode() << 3) | vlmul_so.encode()
    return (vtype as int64, nil)
}

struct Encoding {
    encode: (&Instruction) -> uint32,
    validate: (&obj::Link, &Instruction) -> unit,
    length: integer,
}

let r_iii_encoding = Encoding { encode: encode_riii, validate: validate_riii, length: 4 }

let r_ii_encoding = Encoding { encode: encode_rii, validate: validate_rii, length: 4 }

let r_fff_encoding = Encoding { encode: encode_rfff, validate: validate_rfff, length: 4 }

let r_ffff_encoding = Encoding { encode: encode_rffff, validate: validate_rffff, length: 4 }

let r_ffi_encoding = Encoding { encode: encode_rffi, validate: validate_rffi, length: 4 }

let r_fi_encoding = Encoding { encode: encode_rfi, validate: validate_rfi, length: 4 }

let r_fv_encoding = Encoding { encode: encode_rfv, validate: validate_rfv, length: 4 }

let r_if_encoding = Encoding { encode: encode_rif, validate: validate_rif, length: 4 }

let r_iv_encoding = Encoding { encode: encode_riv, validate: validate_riv, length: 4 }

let r_ff_encoding = Encoding { encode: encode_rff, validate: validate_rff, length: 4 }

let r_vf_encoding = Encoding { encode: encode_rvf, validate: validate_rvf, length: 4 }

let r_vfv_encoding = Encoding { encode: encode_rvfv, validate: validate_rvfv, length: 4 }

let r_vi_encoding = Encoding { encode: encode_rvi, validate: validate_rvi, length: 4 }

let r_viv_encoding = Encoding { encode: encode_rviv, validate: validate_rviv, length: 4 }

let r_vv_encoding = Encoding { encode: encode_rvv, validate: validate_rvv, length: 4 }

let r_v_vi_encoding = Encoding { encode: encode_rv_vi, validate: validate_rv_vi, length: 4 }

let r_v_vu_encoding = Encoding { encode: encode_rv_vu, validate: validate_rv_vu, length: 4 }

let r_vvv_encoding = Encoding { encode: encode_rvvv, validate: validate_rvvv, length: 4 }

let i_ii_encoding = Encoding { encode: encode_iii, validate: validate_iii, length: 4 }

let i_f_encoding = Encoding { encode: encode_if, validate: validate_if, length: 4 }

let i_v_encoding = Encoding { encode: encode_iv, validate: validate_iv, length: 4 }

let i_iiv_encoding = Encoding { encode: encode_iiiv, validate: validate_iiiv, length: 4 }

let i_viv_encoding = Encoding { encode: encode_iviv, validate: validate_iviv, length: 4 }

let s_i_encoding = Encoding { encode: encode_si, validate: validate_si, length: 4 }

let s_f_encoding = Encoding { encode: encode_sf, validate: validate_sf, length: 4 }

let s_v_encoding = Encoding { encode: encode_sv, validate: validate_sv, length: 4 }

let s_vii_encoding = Encoding { encode: encode_svii, validate: validate_svii, length: 4 }

let s_viv_encoding = Encoding { encode: encode_sviv, validate: validate_sviv, length: 4 }

let b_encoding = Encoding { encode: encode_b, validate: validate_b, length: 4 }

let u_encoding = Encoding { encode: encode_u, validate: validate_u, length: 4 }

let j_encoding = Encoding { encode: encode_j, validate: validate_j, length: 4 }

// Compressed encodings.
let ca_encoding = Encoding { encode: encode_ca, validate: validate_ca, length: 2 }

let cb_encoding = Encoding { encode: encode_cb, validate: validate_cb, length: 2 }

let ci_encoding = Encoding { encode: encode_ci, validate: validate_ci, length: 2 }

let ciw_encoding = Encoding { encode: encode_ciw, validate: validate_ciw, length: 2 }

let cj_encoding = Encoding { encode: encode_cj, validate: validate_cj, length: 2 }

let cl_encoding = Encoding { encode: encode_cl, validate: validate_cl, length: 2 }

let cr_encoding = Encoding { encode: encode_cr, validate: validate_cr, length: 2 }

let cs_encoding = Encoding { encode: encode_cs, validate: validate_cs, length: 2 }

let css_encoding = Encoding { encode: encode_css, validate: validate_css, length: 2 }

// Encodings for vector configuration setting instruction.
let vsetvli_encoding = Encoding { encode: encode_vsetvli, validate: validate_vsetvli, length: 4 }

let vsetivli_encoding = Encoding { encode: encode_vsetivli, validate: validate_vsetivli, length: 4 }

let vsetvl_encoding = Encoding { encode: encode_vsetvl, validate: validate_vsetvl, length: 4 }

// raw_encoding encodes a raw instruction byte sequence.
let raw_encoding = Encoding { encode: encode_raw_ins, validate: validate_raw, length: 4 }

// pseudo_op_encoding panics if encoding is attempted, but does no validation.
let pseudo_op_encoding = Encoding { encode: nil, validate: function(_: &obj::Link, _: &Instruction) {
}, length: 0 }

// bad_encoding is used when an invalid op is encountered.
// An error has already been generated, so let anything else through.
let mutable bad_encoding = Encoding { encode: function(_: &Instruction) -> uint32 {
    return 0
}, validate: function(_: &obj::Link, _: &Instruction) {
}, length: 0 }

// InstructionData specifies details relating to a RISC-V instruction.
struct InstructionData {
    enc: Encoding,
    imm_form: obj::As,
    ternary: boolean,
}

// instructions contains details of RISC-V instructions, including
// their encoding type. Entries are masked with obj.AMask to keep
// indices small.
let mutable instructions: [InstructionData; 1007] = [
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData { enc: pseudo_op_encoding }, InstructionData {},
    InstructionData { enc: pseudo_op_encoding }, InstructionData { enc: pseudo_op_encoding },
    InstructionData {}, InstructionData { enc: pseudo_op_encoding }, InstructionData {},
    InstructionData {}, InstructionData { enc: pseudo_op_encoding }, InstructionData {},
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true }, InstructionData { enc: u_encoding },
    InstructionData { enc: u_encoding },
    InstructionData { enc: r_iii_encoding, imm_form: AADDI, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASLTI, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASLTIU, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: AANDI, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: AORI, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: AXORI, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASLLI, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASRLI, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASRAI, ternary: true },
    InstructionData { enc: j_encoding }, InstructionData { enc: i_ii_encoding },
    InstructionData { enc: b_encoding }, InstructionData { enc: b_encoding },
    InstructionData { enc: b_encoding }, InstructionData { enc: b_encoding },
    InstructionData { enc: b_encoding }, InstructionData { enc: b_encoding },
    InstructionData { enc: i_ii_encoding }, InstructionData { enc: i_ii_encoding },
    InstructionData { enc: i_ii_encoding }, InstructionData { enc: i_ii_encoding },
    InstructionData { enc: i_ii_encoding }, InstructionData { enc: i_ii_encoding },
    InstructionData { enc: s_i_encoding }, InstructionData { enc: s_i_encoding },
    InstructionData { enc: s_i_encoding }, InstructionData { enc: i_ii_encoding },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: AADDIW, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASLLIW, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASRLIW, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ASRAIW, ternary: true },
    InstructionData { enc: i_ii_encoding }, InstructionData { enc: s_i_encoding },
    InstructionData { enc: i_ii_encoding, imm_form: ACSRRWI },
    InstructionData { enc: i_ii_encoding, imm_form: ACSRRSI },
    InstructionData { enc: i_ii_encoding, imm_form: ACSRRCI },
    InstructionData { enc: i_ii_encoding }, InstructionData { enc: i_ii_encoding },
    InstructionData { enc: i_ii_encoding },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: r_iii_encoding }, InstructionData { enc: r_iii_encoding },
    InstructionData { enc: i_f_encoding }, InstructionData { enc: s_f_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_ffff_encoding },
    InstructionData { enc: r_ffff_encoding }, InstructionData { enc: r_ffff_encoding },
    InstructionData { enc: r_ffff_encoding }, InstructionData { enc: r_fi_encoding },
    InstructionData { enc: r_fi_encoding }, InstructionData { enc: r_if_encoding },
    InstructionData { enc: r_if_encoding }, InstructionData { enc: r_fi_encoding },
    InstructionData { enc: r_fi_encoding }, InstructionData { enc: r_if_encoding },
    InstructionData { enc: r_if_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData {}, InstructionData {}, InstructionData { enc: r_fi_encoding },
    InstructionData { enc: r_if_encoding }, InstructionData { enc: r_ffi_encoding },
    InstructionData { enc: r_ffi_encoding }, InstructionData { enc: r_ffi_encoding },
    InstructionData { enc: r_fi_encoding }, InstructionData { enc: i_f_encoding },
    InstructionData { enc: s_f_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_ffff_encoding }, InstructionData { enc: r_ffff_encoding },
    InstructionData { enc: r_ffff_encoding }, InstructionData { enc: r_ffff_encoding },
    InstructionData { enc: r_fi_encoding }, InstructionData { enc: r_fi_encoding },
    InstructionData { enc: r_if_encoding }, InstructionData { enc: r_if_encoding },
    InstructionData { enc: r_fi_encoding }, InstructionData { enc: r_fi_encoding },
    InstructionData { enc: r_if_encoding }, InstructionData { enc: r_if_encoding },
    InstructionData { enc: r_ff_encoding }, InstructionData { enc: r_ff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fff_encoding },
    InstructionData { enc: r_fff_encoding }, InstructionData { enc: r_fi_encoding },
    InstructionData { enc: r_if_encoding }, InstructionData { enc: r_ffi_encoding },
    InstructionData { enc: r_ffi_encoding }, InstructionData { enc: r_ffi_encoding },
    InstructionData { enc: r_fi_encoding }, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData { enc: ci_encoding },
    InstructionData { enc: ci_encoding }, InstructionData { enc: ci_encoding },
    InstructionData { enc: css_encoding }, InstructionData { enc: css_encoding },
    InstructionData { enc: css_encoding }, InstructionData { enc: cl_encoding },
    InstructionData { enc: cl_encoding }, InstructionData { enc: cl_encoding },
    InstructionData { enc: cs_encoding }, InstructionData { enc: cs_encoding },
    InstructionData { enc: cs_encoding }, InstructionData { enc: cj_encoding },
    InstructionData { enc: cr_encoding }, InstructionData { enc: cr_encoding },
    InstructionData { enc: cb_encoding }, InstructionData { enc: cb_encoding },
    InstructionData { enc: ci_encoding }, InstructionData { enc: ci_encoding },
    InstructionData { enc: ci_encoding, ternary: true },
    InstructionData { enc: ci_encoding, ternary: true },
    InstructionData { enc: ci_encoding, ternary: true },
    InstructionData { enc: ciw_encoding, ternary: true },
    InstructionData { enc: ci_encoding, ternary: true },
    InstructionData { enc: cb_encoding, ternary: true },
    InstructionData { enc: cb_encoding, ternary: true },
    InstructionData { enc: cb_encoding, ternary: true }, InstructionData { enc: cr_encoding },
    InstructionData { enc: cr_encoding, imm_form: ACADDI, ternary: true },
    InstructionData { enc: ca_encoding, imm_form: ACANDI, ternary: true },
    InstructionData { enc: ca_encoding, ternary: true },
    InstructionData { enc: ca_encoding, ternary: true },
    InstructionData { enc: ca_encoding, ternary: true },
    InstructionData { enc: ca_encoding, imm_form: ACADDIW, ternary: true },
    InstructionData { enc: ca_encoding, ternary: true }, InstructionData { enc: ci_encoding },
    InstructionData { enc: cr_encoding },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_ii_encoding }, InstructionData { enc: r_ii_encoding },
    InstructionData { enc: r_ii_encoding }, InstructionData { enc: r_ii_encoding },
    InstructionData { enc: r_ii_encoding }, InstructionData { enc: r_ii_encoding },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_ii_encoding }, InstructionData { enc: r_ii_encoding },
    InstructionData { enc: r_ii_encoding },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ARORI, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ARORIW, ternary: true },
    InstructionData { enc: r_ii_encoding }, InstructionData { enc: r_ii_encoding },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ABCLRI, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ABEXTI, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ABINVI, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: r_iii_encoding, imm_form: ABSETI, ternary: true },
    InstructionData { enc: i_ii_encoding, ternary: true },
    InstructionData { enc: vsetvli_encoding, imm_form: AVSETIVLI },
    InstructionData { enc: vsetivli_encoding }, InstructionData { enc: vsetvl_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: i_iiv_encoding }, InstructionData { enc: i_iiv_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: s_vii_encoding }, InstructionData { enc: s_vii_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: i_viv_encoding }, InstructionData { enc: i_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: s_viv_encoding }, InstructionData { enc: s_viv_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: i_v_encoding }, InstructionData { enc: i_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: s_v_encoding }, InstructionData { enc: s_v_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vu_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vu_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vu_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vi_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vi_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vu_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vu_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vfv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vi_encoding }, InstructionData { enc: r_vi_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vi_encoding },
    InstructionData { enc: r_iv_encoding }, InstructionData { enc: r_vf_encoding },
    InstructionData { enc: r_fv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vfv_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vv_encoding }, InstructionData { enc: r_vv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_v_vu_encoding }, InstructionData { enc: r_vvv_encoding },
    InstructionData { enc: r_viv_encoding }, InstructionData { enc: r_v_vu_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: r_vvv_encoding }, InstructionData { enc: r_viv_encoding },
    InstructionData { enc: i_ii_encoding }, InstructionData {},
    InstructionData { enc: i_ii_encoding }, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData { enc: raw_encoding }, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {},
    InstructionData {}, InstructionData {}, InstructionData {}, InstructionData {}
]

// instruction_data_for_as returns the instruction data for an obj.As.
function instruction_data_for_as(as: obj::As) -> (&InstructionData, Error) {
    {
        let base = as & ~obj::A_MASK
        if base != obj::A_BASE_RISCV and base != 0 {
            return (nil, fmt::errorf("%v is not a RISC-V instruction", as))
        }
    }
    let asi = as & obj::A_MASK
    if asi as integer >= instructions.length() {
        return (nil, fmt::errorf("bad RISC-V instruction %v", as))
    }
    return (&instructions[asi], nil)
}

// encoding_for_as returns the encoding for an obj.As.
function encoding_for_as(as: obj::As) -> (&Encoding, Error) {
    let (mutable ins_data, err) = instruction_data_for_as(as)
    if err != nil {
        return (&bad_encoding, err)
    }
    if ins_data.enc.validate == nil {
        return (&bad_encoding, fmt::errorf("no encoding for instruction %s", as))
    }
    return (&ins_data.enc, nil)
}

// split_shift_const attempts to split a constant into a signed 12 bit or
// 32 bit integer, with corresponding logical right shift and/or left shift.
function split_shift_const(v: int64) -> (int64, integer, integer, boolean) {
    let mutable lsh: integer = 0
    let mutable rsh: integer = 0
    lsh = bits::trailing_zeros64(v as uint64)
    let mutable c = v >> lsh
    if c as int32 as int64 == c {
        return (c, lsh, 0, true)
    }
    rsh = bits::leading_zeros64(v as uint64)
    let ones = bits::ones_count64((v as uint64) >> lsh >> 11)
    if rsh + ones + lsh + 11 == 64 {
        c = sign_extend((1 << 11) | ((v >> lsh) & 0x7ff), 12)
        if lsh > 0 or c != -1 {
            lsh += rsh
        }
        return (c, lsh, rsh, true)
    }
    if c as uint32 as int64 == c {
        c = c as int32 as int64
        (lsh, rsh) = (32, 32 - lsh)
        return (c, lsh, rsh, true)
    }
    return (0, 0, 0, false)
}

// is_shift_const indicates whether a constant can be represented as a signed
// 32 bit integer that is left and/or right shifted.
function is_shift_const(v: int64) -> boolean {
    let (_, lsh, rsh, ok) = split_shift_const(v)
    return ok and (lsh > 0 or rsh > 0)
}

// is_materialisable_const indicates whether a constant can be materialised
// via a small sequence of instructions.
function is_materialisable_const(v: int64) -> boolean {
    if v as int32 as int64 == v {
        return true
    }
    return is_shift_const(v)
}

struct Instruction {
    p: &obj::Prog,
    as: obj::As,
    rd: uint32,
    rs1: uint32,
    rs2: uint32,
    rs3: uint32,
    imm: int64,
    funct3: uint32,
    funct7: uint32,
}

export function (ins: &Instruction).string() -> string {
    if ins.p == nil {
        return ins.as.string()
    }
    let mutable suffix: string = ""
    if ins.p.as != ins.as {
        suffix = fmt::sprintf(" (%v)", ins.as)
    }
    return fmt::sprintf("%v%v", ins.p, suffix)
}

function (ins: &Instruction).encode() -> (uint32, Error) {
    let (enc, err) = encoding_for_as(ins.as)
    if err != nil {
        return (0, err)
    }
    if enc.length <= 0 {
        return (0, fmt::errorf("%v: encoding called for a pseudo instruction", ins.as))
    }
    return (enc.encode(ins), nil)
}

function (ins: &Instruction).length() -> integer {
    let (enc, err) = encoding_for_as(ins.as)
    if err != nil {
        return 0
    }
    return enc.length
}

function (ins: &Instruction).validate(mutable ctxt: &obj::Link) {
    let (enc, err) = encoding_for_as(ins.as)
    if err != nil {
        ctxt.diag("%v", err)
        return
    }
    enc.validate(ctxt, ins)
}

function (ins: &Instruction).uses_reg_tmp() -> boolean {
    return ins.rd == REG_TMP or ins.rs1 == REG_TMP or ins.rs2 == REG_TMP
}

function (mutable ins: &Instruction).compress() {
    when ins.as is {
        ALW => {
            if ins.rd != REG_X0 and ins.rs1 == REG_SP and is_scaled_imm_u(ins.imm, 8, 4) {
                (ins.as, ins.rs1, ins.rs2) = (ACLWSP, obj::REG_NONE, ins.rs1)
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and is_scaled_imm_u(ins.imm, 7, 4) {
                ins.as = ACLW
            }
        }
        ALD => {
            if ins.rs1 == REG_SP and ins.rd != REG_X0 and is_scaled_imm_u(ins.imm, 9, 8) {
                (ins.as, ins.rs1, ins.rs2) = (ACLDSP, obj::REG_NONE, ins.rs1)
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and is_scaled_imm_u(ins.imm, 8, 8) {
                ins.as = ACLD
            }
        }
        AFLD => {
            if ins.rs1 == REG_SP and is_scaled_imm_u(ins.imm, 9, 8) {
                (ins.as, ins.rs1, ins.rs2) = (ACFLDSP, obj::REG_NONE, ins.rs1)
            } else if is_float_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and is_scaled_imm_u(ins.imm, 8, 8) {
                ins.as = ACFLD
            }
        }
        ASW => {
            if ins.rd == REG_SP and is_scaled_imm_u(ins.imm, 8, 4) {
                (ins.as, ins.rs1, ins.rs2) = (ACSWSP, obj::REG_NONE, ins.rs1)
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and is_scaled_imm_u(ins.imm, 7, 4) {
                (ins.as, ins.rd, ins.rs1, ins.rs2) = (ACSW, obj::REG_NONE, ins.rd, ins.rs1)
            }
        }
        ASD => {
            if ins.rd == REG_SP and is_scaled_imm_u(ins.imm, 9, 8) {
                (ins.as, ins.rs1, ins.rs2) = (ACSDSP, obj::REG_NONE, ins.rs1)
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and is_scaled_imm_u(ins.imm, 8, 8) {
                (ins.as, ins.rd, ins.rs1, ins.rs2) = (ACSD, obj::REG_NONE, ins.rd, ins.rs1)
            }
        }
        AFSD => {
            if ins.rd == REG_SP and is_scaled_imm_u(ins.imm, 9, 8) {
                (ins.as, ins.rs1, ins.rs2) = (ACFSDSP, obj::REG_NONE, ins.rs1)
            } else if is_int_prime_reg(ins.rd) and is_float_prime_reg(ins.rs1) and is_scaled_imm_u(ins.imm, 8, 8) {
                (ins.as, ins.rd, ins.rs1, ins.rs2) = (ACFSD, obj::REG_NONE, ins.rd, ins.rs1)
            }
        }
        AADDI => {
            if ins.rd == REG_SP and ins.rs1 == REG_SP and ins.imm != 0 and is_scaled_imm_i(ins.imm, 10, 16) {
                ins.as = ACADDI16_SP
            } else if ins.rd != REG_X0 and ins.rd == ins.rs1 and ins.imm != 0 and imm_i_fits(ins.imm, 6) == nil {
                ins.as = ACADDI
            } else if is_int_prime_reg(ins.rd) and ins.rs1 == REG_SP and ins.imm != 0 and is_scaled_imm_u(ins.imm, 10, 4) {
                ins.as = ACADDI4_SPN
            } else if ins.rd != REG_X0 and ins.rs1 == REG_X0 and imm_i_fits(ins.imm, 6) == nil {
                (ins.as, ins.rs1) = (ACLI, obj::REG_NONE)
            } else if ins.rd != REG_X0 and ins.rs1 != REG_X0 and ins.imm == 0 {
                (ins.as, ins.rs1, ins.rs2) = (ACMV, obj::REG_NONE, ins.rs1)
            } else if ins.rd == REG_X0 and ins.rs1 == REG_X0 and ins.imm == 0 {
                (ins.as, ins.rs1) = (ACNOP, ins.rd)
            }
        }
        AADDIW => {
            if ins.rd == ins.rs1 and imm_i_fits(ins.imm, 6) == nil {
                ins.as = ACADDIW
            }
        }
        ALUI => {
            if ins.rd != REG_X0 and ins.rd != REG_SP and ins.imm != 0 and imm_i_fits(ins.imm, 6) == nil {
                ins.as = ACLUI
            }
        }
        ASLLI => {
            if ins.rd != REG_X0 and ins.rd == ins.rs1 and ins.imm != 0 {
                ins.as = ACSLLI
            }
        }
        ASRLI => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and ins.imm != 0 {
                ins.as = ACSRLI
            }
        }
        ASRAI => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and ins.imm != 0 {
                ins.as = ACSRAI
            }
        }
        AANDI => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and imm_i_fits(ins.imm, 6) == nil {
                ins.as = ACANDI
            }
        }
        AADD => {
            if ins.rd != REG_X0 and ins.rd == ins.rs1 and ins.rs2 != REG_X0 {
                ins.as = ACADD
            } else if ins.rd != REG_X0 and ins.rd == ins.rs2 and ins.rs1 != REG_X0 {
                (ins.as, ins.rs1, ins.rs2) = (ACADD, ins.rs2, ins.rs1)
            } else if ins.rd != REG_X0 and ins.rs1 == REG_X0 and ins.rs2 != REG_X0 {
                ins.as = ACMV
            }
        }
        AADDW => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and is_int_prime_reg(ins.rs2) {
                ins.as = ACADDW
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and ins.rd == ins.rs2 {
                (ins.as, ins.rs1, ins.rs2) = (ACADDW, ins.rs2, ins.rs1)
            }
        }
        ASUB => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and is_int_prime_reg(ins.rs2) {
                ins.as = ACSUB
            }
        }
        ASUBW => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and is_int_prime_reg(ins.rs2) {
                ins.as = ACSUBW
            }
        }
        AAND => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and is_int_prime_reg(ins.rs2) {
                ins.as = ACAND
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and ins.rd == ins.rs2 {
                (ins.as, ins.rs1, ins.rs2) = (ACAND, ins.rs2, ins.rs1)
            }
        }
        AOR => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and is_int_prime_reg(ins.rs2) {
                ins.as = ACOR
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and ins.rd == ins.rs2 {
                (ins.as, ins.rs1, ins.rs2) = (ACOR, ins.rs2, ins.rs1)
            }
        }
        AXOR => {
            if is_int_prime_reg(ins.rd) and ins.rd == ins.rs1 and is_int_prime_reg(ins.rs2) {
                ins.as = ACXOR
            } else if is_int_prime_reg(ins.rd) and is_int_prime_reg(ins.rs1) and ins.rd == ins.rs2 {
                (ins.as, ins.rs1, ins.rs2) = (ACXOR, ins.rs2, ins.rs1)
            }
        }
        AEBREAK => {
            (ins.as, ins.rd, ins.rs1) = (ACEBREAK, obj::REG_NONE, obj::REG_NONE)
        }
    }
}

function encode_fence_operand(a: &obj::Addr) -> (uint32, boolean) {
    if a.type == obj::TYPE_SPECIAL and a.offset > SPOP_FENCE_BEGIN as int64 and a.offset < SPOP_FENCE_END as int64 {
        return ((a.offset as SpecialOperand).encode(), true)
    }
    if a.type == obj::TYPE_NONE {
        return (SPOP_FENCE_IORW.encode(), true)
    }
    return (0, false)
}

// instruction_for_prog returns the default *obj.Prog to instruction mapping.
function instruction_for_prog(p: &obj::Prog) -> &Instruction {
    let mutable ins = &Instruction { as: p.as, rd: p.to.reg as uint32, rs1: p.reg as uint32, rs2: p.from.reg as uint32, imm: p.from.offset }
    if p.rest_args.length() == 1 {
        ins.rs3 = p.rest_args[0].addr.reg as uint32
    }
    return ins
}

// instructions_for_op_immediate returns the machine instructions for an immediate
// operand. The instruction is specified by as and the source register is
// specified by rs, instead of the obj.Prog.
function instructions_for_op_immediate(mutable p: &obj::Prog, as: obj::As, rs: int16) -> [&Instruction] {
    let mutable ins = instruction_for_prog(p)
    (ins.as, ins.rs1, ins.rs2) = (as, rs as uint32, obj::REG_NONE)
    let (low, high, err) = split32_bit_immediate(ins.imm)
    if err != nil {
        p.ctxt.diag("%v: constant %d too large: %v", p, ins.imm, err)
        return nil
    }
    if high == 0 {
        return [ins]
    }
    if p.spadj == 0 and ins.as == AADDI and ins.imm >= -(1 << 12) and ins.imm < (1 << 12) - 1 {
        let imm0 = ins.imm / 2
        let imm1 = ins.imm - imm0
        ins.imm = imm0
        let ins_addi = &Instruction { as: AADDI, rd: ins.rd, rs1: ins.rd, imm: imm1 }
        return [ins, ins_addi]
    }
    let ins_lui = &Instruction { as: ALUI, rd: REG_TMP, imm: high }
    let ins_addiw = &Instruction { as: AADDIW, rd: REG_TMP, rs1: REG_TMP, imm: low }
    when ins.as is {
        AADDI => {
            ins.as = AADD
        }
        AANDI => {
            ins.as = AAND
        }
        AORI => {
            ins.as = AOR
        }
        AXORI => {
            ins.as = AXOR
        }
        _ => {
            p.ctxt.diag("unsupported immediate instruction %v for splitting", p)
            return nil
        }
    }
    ins.rs2 = REG_TMP
    if low == 0 {
        return [ins_lui, ins]
    }
    return [ins_lui, ins_addiw, ins]
}

// instructions_for_load returns the machine instructions for a load. The load
// instruction is specified by as and the base/source register is specified
// by rs, instead of the obj.Prog.
function instructions_for_load(mutable p: &obj::Prog, as: obj::As, rs: int16) -> [&Instruction] {
    if p.from.type != obj::TYPE_MEM {
        p.ctxt.diag("%v requires memory for source", p)
        return nil
    }
    when as is {
        ALD | ALB | ALH | ALW | ALBU | ALHU | ALWU | AFLW | AFLD => {
        }
        _ => {
            p.ctxt.diag("%v: unknown load instruction %v", p, as)
            return nil
        }
    }
    let mutable ins = instruction_for_prog(p)
    (ins.as, ins.rs1, ins.rs2) = (as, rs as uint32, obj::REG_NONE)
    ins.imm = p.from.offset
    let (low, high, err) = split32_bit_immediate(ins.imm)
    if err != nil {
        p.ctxt.diag("%v: constant %d too large", p, ins.imm)
        return nil
    }
    if high == 0 {
        return [ins]
    }
    let ins_lui = &Instruction { as: ALUI, rd: REG_TMP, imm: high }
    let ins_add = &Instruction { as: AADD, rd: REG_TMP, rs1: REG_TMP, rs2: ins.rs1 }
    (ins.rs1, ins.imm) = (REG_TMP, low)
    return [ins_lui, ins_add, ins]
}

// instructions_for_store returns the machine instructions for a store. The store
// instruction is specified by as and the target/source register is specified
// by rd, instead of the obj.Prog.
function instructions_for_store(mutable p: &obj::Prog, as: obj::As, rd: int16) -> [&Instruction] {
    if p.to.type != obj::TYPE_MEM {
        p.ctxt.diag("%v requires memory for destination", p)
        return nil
    }
    when as is {
        ASW | ASH | ASB | ASD | AFSW | AFSD => {
        }
        _ => {
            p.ctxt.diag("%v: unknown store instruction %v", p, as)
            return nil
        }
    }
    let mutable ins = instruction_for_prog(p)
    (ins.as, ins.rd, ins.rs1, ins.rs2) = (as, rd as uint32, p.from.reg as uint32, obj::REG_NONE)
    ins.imm = p.to.offset
    let (low, high, err) = split32_bit_immediate(ins.imm)
    if err != nil {
        p.ctxt.diag("%v: constant %d too large", p, ins.imm)
        return nil
    }
    if high == 0 {
        return [ins]
    }
    let ins_lui = &Instruction { as: ALUI, rd: REG_TMP, imm: high }
    let ins_add = &Instruction { as: AADD, rd: REG_TMP, rs1: REG_TMP, rs2: ins.rd }
    (ins.rd, ins.imm) = (REG_TMP, low)
    return [ins_lui, ins_add, ins]
}

function instructions_for_tls(p: &obj::Prog, ins: &Instruction) -> [&Instruction] {
    let ins_add_tp = &Instruction { as: AADD, rd: REG_TMP, rs1: REG_TMP, rs2: REG_TP }
    let mutable inss: [&Instruction] = nil
    if p.ctxt.flag_shared {
        let ins_auipc = &Instruction { as: AAUIPC, rd: REG_TMP }
        let ins_load_tls_offset = &Instruction { as: ALD, rd: REG_TMP, rs1: REG_TMP }
        inss = [ins_auipc, ins_load_tls_offset, ins_add_tp, ins]
    } else {
        let ins_lui = &Instruction { as: ALUI, rd: REG_TMP }
        let ins_addiw = &Instruction { as: AADDIW, rd: REG_TMP, rs1: REG_TMP }
        inss = [ins_lui, ins_addiw, ins_add_tp, ins]
    }
    return inss
}

function instructions_for_tls_load(mutable p: &obj::Prog) -> [&Instruction] {
    if p.from.sym.type != objabi::STLSBSS {
        p.ctxt.diag("%v: %v is not a TLS symbol", p, p.from.sym)
        return nil
    }
    let mutable ins = instruction_for_prog(p)
    (ins.as, ins.rs1, ins.rs2, ins.imm) = (mov_to_load(p.as), REG_TMP, obj::REG_NONE, 0)
    return instructions_for_tls(p, ins)
}

function instructions_for_tls_store(mutable p: &obj::Prog) -> [&Instruction] {
    if p.to.sym.type != objabi::STLSBSS {
        p.ctxt.diag("%v: %v is not a TLS symbol", p, p.to.sym)
        return nil
    }
    let mutable ins = instruction_for_prog(p)
    (ins.as, ins.rd, ins.rs1, ins.rs2, ins.imm) = (mov_to_store(p.as), REG_TMP, p.from.reg as uint32, obj::REG_NONE, 0)
    return instructions_for_tls(p, ins)
}

function instructions_for_mov_const(mutable p: &obj::Prog) -> [&Instruction] {
    let mutable ins = instruction_for_prog(p)
    let mutable inss: [&Instruction] = [ins]
    let mutable ins_slli: &Instruction = nil
    let mutable ins_srli: &Instruction = nil
    let mutable ins_movwu: &Instruction = nil
    {
        let err = imm_i_fits(ins.imm, 32)
        if err != nil {
            {
                let (c, mutable lsh, mutable rsh, ok) = split_shift_const(ins.imm)
                if ok {
                    ins.imm = c
                    if buildcfg::goriscv64 >= 22 and lsh == 32 and rsh == 32 {
                        ins_movwu = &Instruction { as: AADDUW, rd: ins.rd, rs1: ins.rd, rs2: REG_ZERO }
                        (lsh, rsh) = (0, 0)
                    }
                    if lsh > 0 {
                        ins_slli = &Instruction { as: ASLLI, rd: ins.rd, rs1: ins.rd, imm: lsh as int64 }
                    }
                    if rsh > 0 {
                        ins_srli = &Instruction { as: ASRLI, rd: ins.rd, rs1: ins.rd, imm: rsh as int64 }
                    }
                }
            }
        }
    }
    let (low, high, err) = split32_bit_immediate(ins.imm)
    if err != nil {
        p.ctxt.diag("%v: constant %d too large: %v", p, ins.imm, err)
        return nil
    }
    (ins.as, ins.rs1, ins.rs2, ins.imm) = (AADDI, REG_ZERO, obj::REG_NONE, low)
    if high != 0 {
        let ins_lui = &Instruction { as: ALUI, rd: ins.rd, imm: high }
        inss = [ins_lui]
        if low != 0 {
            (ins.as, ins.rs1) = (AADDIW, ins.rd)
            inss = inss.appending(ins)
        }
    }
    if ins_movwu != nil {
        inss = inss.appending(ins_movwu)
    }
    if ins_slli != nil {
        inss = inss.appending(ins_slli)
    }
    if ins_srli != nil {
        inss = inss.appending(ins_srli)
    }
    return inss
}

// instructions_for_mov returns the machine instructions for an *obj.Prog that
// uses a MOV pseudo-instruction.
function instructions_for_mov(mutable p: &obj::Prog) -> [&Instruction] {
    let mutable ins = instruction_for_prog(p)
    let mutable inss: [&Instruction] = [ins]
    if p.reg != 0 {
        p.ctxt.diag("%v: illegal MOV instruction", p)
        return nil
    }
    when {
        p.from.type == obj::TYPE_CONST and p.to.type == obj::TYPE_REG => {
            if p.as != AMOV {
                p.ctxt.diag("%v: unsupported constant load", p)
                return nil
            }
            return instructions_for_mov_const(p)
        }
        p.from.type == obj::TYPE_CONST and p.to.type != obj::TYPE_REG => {
            p.ctxt.diag("%v: constant load must target register", p)
            return nil
        }
        p.from.type == obj::TYPE_REG and p.to.type == obj::TYPE_REG => {
            when p.as is {
                AMOV => {
                    (ins.as, ins.rs1, ins.rs2, ins.imm) = (AADDI, p.from.reg as uint32, obj::REG_NONE, 0)
                }
                AMOVW => {
                    (ins.as, ins.rs1, ins.rs2, ins.imm) = (AADDIW, p.from.reg as uint32, obj::REG_NONE, 0)
                }
                AMOVBU => {
                    (ins.as, ins.rs1, ins.rs2, ins.imm) = (AANDI, p.from.reg as uint32, obj::REG_NONE, 255)
                }
                AMOVF => {
                    if ins.rs2 >= REG_X0 and ins.rs2 <= REG_X31 and ins.rd >= REG_F0 and ins.rd <= REG_F31 {
                        ins.as = AFMVWX
                    } else if ins.rs2 >= REG_F0 and ins.rs2 <= REG_F31 and ins.rd >= REG_X0 and ins.rd <= REG_X31 {
                        ins.as = AFMVXW
                    } else {
                        (ins.as, ins.rs1) = (AFSGNJS, p.from.reg as uint32)
                    }
                }
                AMOVD => {
                    if ins.rs2 >= REG_X0 and ins.rs2 <= REG_X31 and ins.rd >= REG_F0 and ins.rd <= REG_F31 {
                        ins.as = AFMVDX
                    } else if ins.rs2 >= REG_F0 and ins.rs2 <= REG_F31 and ins.rd >= REG_X0 and ins.rd <= REG_X31 {
                        ins.as = AFMVXD
                    } else {
                        (ins.as, ins.rs1) = (AFSGNJD, p.from.reg as uint32)
                    }
                }
                AMOVB | AMOVH => {
                    if buildcfg::goriscv64 >= 22 {
                        (ins.as, ins.rs1, ins.rs2) = (ASEXTB, p.from.reg as uint32, obj::REG_NONE)
                        if p.as == AMOVH {
                            ins.as = ASEXTH
                        }
                    } else {
                        (ins.as, ins.rs1, ins.rs2) = (ASLLI, p.from.reg as uint32, obj::REG_NONE)
                        if p.as == AMOVB {
                            ins.imm = 56
                        } else if p.as == AMOVH {
                            ins.imm = 48
                        }
                        let ins2 = &Instruction { as: ASRAI, rd: ins.rd, rs1: ins.rd, imm: ins.imm }
                        inss = inss.appending(ins2)
                    }
                }
                AMOVHU | AMOVWU => {
                    if buildcfg::goriscv64 >= 22 {
                        (ins.as, ins.rs1, ins.rs2, ins.imm) = (AZEXTH, p.from.reg as uint32, obj::REG_NONE, 0)
                        if p.as == AMOVWU {
                            (ins.as, ins.rs2) = (AADDUW, REG_ZERO)
                        }
                    } else {
                        (ins.as, ins.rs1, ins.rs2) = (ASLLI, p.from.reg as uint32, obj::REG_NONE)
                        if p.as == AMOVHU {
                            ins.imm = 48
                        } else if p.as == AMOVWU {
                            ins.imm = 32
                        }
                        let ins2 = &Instruction { as: ASRLI, rd: ins.rd, rs1: ins.rd, imm: ins.imm }
                        inss = inss.appending(ins2)
                    }
                }
            }
        }
        p.from.type == obj::TYPE_MEM and p.to.type == obj::TYPE_REG => {
            when p.from.name is {
                obj::NAME_AUTO | obj::NAME_PARAM | obj::NAME_NONE => {
                    inss = instructions_for_load(p, mov_to_load(p.as), addr_to_reg(p.from))
                }
                obj::NAME_EXTERN | obj::NAME_STATIC | obj::NAME_GOTREF => {
                    if p.from.sym.type == objabi::STLSBSS {
                        return instructions_for_tls_load(p)
                    }
                    let mutable addr_reg = ins.rd
                    if addr_reg < REG_X0 or addr_reg > REG_X31 {
                        addr_reg = REG_TMP
                    }
                    let ins_auipc = &Instruction { as: AAUIPC, rd: addr_reg }
                    (ins.as, ins.rs1, ins.rs2, ins.imm) = (mov_to_load(p.as), addr_reg, obj::REG_NONE, 0)
                    inss = [ins_auipc, ins]
                }
                _ => {
                    p.ctxt.diag("unsupported name %d for %v", p.from.name, p)
                    return nil
                }
            }
        }
        p.from.type == obj::TYPE_REG and p.to.type == obj::TYPE_MEM => {
            when p.as is {
                AMOVBU | AMOVHU | AMOVWU => {
                    p.ctxt.diag("%v: unsupported unsigned store", p)
                    return nil
                }
            }
            when p.to.name is {
                obj::NAME_AUTO | obj::NAME_PARAM | obj::NAME_NONE => {
                    inss = instructions_for_store(p, mov_to_store(p.as), addr_to_reg(p.to))
                }
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    if p.to.sym.type == objabi::STLSBSS {
                        return instructions_for_tls_store(p)
                    }
                    let ins_auipc = &Instruction { as: AAUIPC, rd: REG_TMP }
                    (ins.as, ins.rd, ins.rs1, ins.rs2, ins.imm) = (mov_to_store(p.as), REG_TMP, p.from.reg as uint32, obj::REG_NONE, 0)
                    inss = [ins_auipc, ins]
                }
                _ => {
                    p.ctxt.diag("unsupported name %d for %v", p.from.name, p)
                    return nil
                }
            }
        }
        p.from.type == obj::TYPE_ADDR and p.to.type == obj::TYPE_REG => {
            if p.as != AMOV {
                p.ctxt.diag("%v: unsupported address load", p)
                return nil
            }
            when p.from.name is {
                obj::NAME_AUTO | obj::NAME_PARAM | obj::NAME_NONE => {
                    inss = instructions_for_op_immediate(p, AADDI, addr_to_reg(p.from))
                }
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    let ins_auipc = &Instruction { as: AAUIPC, rd: ins.rd }
                    (ins.as, ins.rs1, ins.rs2, ins.imm) = (AADDI, ins.rd, obj::REG_NONE, 0)
                    inss = [ins_auipc, ins]
                }
                _ => {
                    p.ctxt.diag("unsupported name %d for %v", p.from.name, p)
                    return nil
                }
            }
        }
        p.from.type == obj::TYPE_ADDR and p.to.type != obj::TYPE_REG => {
            p.ctxt.diag("%v: address load must target register", p)
            return nil
        }
        _ => {
            p.ctxt.diag("%v: unsupported MOV", p)
            return nil
        }
    }
    return inss
}

// instructions_for_rotate returns the machine instructions for a bitwise rotation.
function instructions_for_rotate(mutable p: &obj::Prog, ins: &Instruction) -> [&Instruction] {
    if buildcfg::goriscv64 >= 22 {
        return [ins]
    }
    when ins.as is {
        AROL | AROLW | AROR | ARORW => {
            let mutable sll_op = ASLL
            let mutable srl_op = ASRL
            if ins.as == AROLW or ins.as == ARORW {
                (sll_op, srl_op) = (ASLLW, ASRLW)
            }
            let mutable shift1 = sll_op
            let mutable shift2 = srl_op
            if ins.as == AROR or ins.as == ARORW {
                (shift1, shift2) = (shift2, shift1)
            }
            return [&Instruction { as: ASUB, rs1: REG_ZERO, rs2: ins.rs2, rd: REG_TMP }, &Instruction { as: shift2, rs1: ins.rs1, rs2: REG_TMP, rd: REG_TMP }, &Instruction { as: shift1, rs1: ins.rs1, rs2: ins.rs2, rd: ins.rd }, &Instruction { as: AOR, rs1: REG_TMP, rs2: ins.rd, rd: ins.rd }]
        }
        ARORI | ARORIW => {
            let mutable sll_op = ASLLI
            let mutable srl_op = ASRLI
            let mutable sll_imm = (((-ins.imm) as int8) & 63) as int64
            if ins.as == ARORIW {
                (sll_op, srl_op) = (ASLLIW, ASRLIW)
                sll_imm = (((-ins.imm) as int8) & 31) as int64
            }
            return [&Instruction { as: srl_op, rs1: ins.rs1, rd: REG_TMP, imm: ins.imm }, &Instruction { as: sll_op, rs1: ins.rs1, rd: ins.rd, imm: sll_imm }, &Instruction { as: AOR, rs1: REG_TMP, rs2: ins.rd, rd: ins.rd }]
        }
        _ => {
            p.ctxt.diag("%v: unknown rotation", p)
            return nil
        }
    }
}

// instructions_for_min_max returns the machine instructions for an integer minimum or maximum.
function instructions_for_min_max(p: &obj::Prog, mutable ins: &Instruction) -> [&Instruction] {
    if buildcfg::goriscv64 >= 22 {
        return [ins]
    }
    if ins.rs1 == ins.rs2 {
        (ins.as, ins.rs2, ins.imm) = (AADDI, obj::REG_NONE, 0)
        return [ins]
    }
    if ins.rs1 == ins.rd {
        (ins.rs1, ins.rs2) = (ins.rs2, ins.rs1)
    }
    let mutable slt_reg1 = ins.rs2
    let mutable slt_reg2 = ins.rs1
    when ins.as is {
        AMIN => {
            ins.as = ASLT
        }
        AMAX => {
            (ins.as, slt_reg1, slt_reg2) = (ASLT, slt_reg2, slt_reg1)
        }
        AMINU => {
            ins.as = ASLTU
        }
        AMAXU => {
            (ins.as, slt_reg1, slt_reg2) = (ASLTU, slt_reg2, slt_reg1)
        }
    }
    return [
        &Instruction { as: ins.as, rs1: slt_reg1, rs2: slt_reg2, rd: REG_TMP },
        &Instruction { as: ASUB, rs1: REG_ZERO, rs2: REG_TMP, rd: REG_TMP },
        &Instruction { as: AXOR, rs1: ins.rs1, rs2: ins.rs2, rd: ins.rd },
        &Instruction { as: AAND, rs1: REG_TMP, rs2: ins.rd, rd: ins.rd },
        &Instruction { as: AXOR, rs1: ins.rs1, rs2: ins.rd, rd: ins.rd }
    ]
}

// instructions_for_prog returns the machine instructions for an *obj.Prog.
function instructions_for_prog(mutable p: &obj::Prog, compress: boolean) -> [&Instruction] {
    let mutable ins = instruction_for_prog(p)
    let mutable inss: [&Instruction] = [ins]
    if ins.as == AVSETVLI or ins.as == AVSETIVLI {
        if p.rest_args.length() != 4 {
            p.ctxt.diag("incorrect number of arguments for instruction")
            return nil
        }
    } else if p.rest_args.length() > 1 {
        p.ctxt.diag("too many source registers")
        return nil
    }
    when ins.as is {
        ACJALR | AJAL | AJALR => {
            (ins.rd, ins.rs1, ins.rs2) = (p.from.reg as uint32, p.to.reg as uint32, obj::REG_NONE)
            ins.imm = p.to.offset
        }
        ABEQ | ABEQZ | ABGE | ABGEU | ABGEZ | ABGT | ABGTU | ABGTZ | ABLE | ABLEU | ABLEZ | ABLT | ABLTU | ABLTZ | ABNE | ABNEZ => {
            when ins.as is {
                ABEQZ => {
                    (ins.as, ins.rs1, ins.rs2) = (ABEQ, REG_ZERO, p.from.reg as uint32)
                }
                ABGEZ => {
                    (ins.as, ins.rs1, ins.rs2) = (ABGE, REG_ZERO, p.from.reg as uint32)
                }
                ABGT => {
                    (ins.as, ins.rs1, ins.rs2) = (ABLT, p.from.reg as uint32, p.reg as uint32)
                }
                ABGTU => {
                    (ins.as, ins.rs1, ins.rs2) = (ABLTU, p.from.reg as uint32, p.reg as uint32)
                }
                ABGTZ => {
                    (ins.as, ins.rs1, ins.rs2) = (ABLT, p.from.reg as uint32, REG_ZERO)
                }
                ABLE => {
                    (ins.as, ins.rs1, ins.rs2) = (ABGE, p.from.reg as uint32, p.reg as uint32)
                }
                ABLEU => {
                    (ins.as, ins.rs1, ins.rs2) = (ABGEU, p.from.reg as uint32, p.reg as uint32)
                }
                ABLEZ => {
                    (ins.as, ins.rs1, ins.rs2) = (ABGE, p.from.reg as uint32, REG_ZERO)
                }
                ABLTZ => {
                    (ins.as, ins.rs1, ins.rs2) = (ABLT, REG_ZERO, p.from.reg as uint32)
                }
                ABNEZ => {
                    (ins.as, ins.rs1, ins.rs2) = (ABNE, REG_ZERO, p.from.reg as uint32)
                }
            }
            ins.imm = p.to.offset
        }
        AMOV | AMOVB | AMOVH | AMOVW | AMOVBU | AMOVHU | AMOVWU | AMOVF | AMOVD => {
            inss = instructions_for_mov(p)
        }
        ALW | ALWU | ALH | ALHU | ALB | ALBU | ALD | AFLW | AFLD => {
            inss = instructions_for_load(p, ins.as, p.from.reg)
        }
        ASW | ASH | ASB | ASD | AFSW | AFSD => {
            inss = instructions_for_store(p, ins.as, p.to.reg)
        }
        ALRW | ALRD => {
            ins.funct7 = 2
            (ins.rs1, ins.rs2) = (p.from.reg as uint32, REG_ZERO)
        }
        AADDI | AANDI | AORI | AXORI => {
            inss = instructions_for_op_immediate(p, ins.as, p.reg)
        }
        ASCW | ASCD => {
            ins.funct7 = 1
            (ins.rd, ins.rs1, ins.rs2) = (p.reg_to2 as uint32, p.to.reg as uint32, p.from.reg as uint32)
        }
        AAMOSWAPW | AAMOSWAPD | AAMOADDW | AAMOADDD | AAMOANDW | AAMOANDD | AAMOORW | AAMOORD | AAMOXORW | AAMOXORD | AAMOMINW | AAMOMIND | AAMOMINUW | AAMOMINUD | AAMOMAXW | AAMOMAXD | AAMOMAXUW | AAMOMAXUD => {
            ins.funct7 = 3
            (ins.rd, ins.rs1, ins.rs2) = (p.reg_to2 as uint32, p.to.reg as uint32, p.from.reg as uint32)
        }
        AECALL | AEBREAK => {
            let ins_enc = encode(p.as)
            if p.to.type == obj::TYPE_NONE {
                ins.rd = REG_ZERO
            }
            ins.rs1 = REG_ZERO
            ins.imm = ins_enc.csr
        }
        ARDCYCLE | ARDTIME | ARDINSTRET => {
            ins.as = ACSRRS
            if p.to.type == obj::TYPE_NONE {
                ins.rd = REG_ZERO
            }
            ins.rs1 = REG_ZERO
            when p.as is {
                ARDCYCLE => {
                    ins.imm = -1024
                }
                ARDTIME => {
                    ins.imm = -1023
                }
                ARDINSTRET => {
                    ins.imm = -1022
                }
            }
        }
        ACSRC | ACSRRC | ACSRCI | ACSRRCI | ACSRR | ACSRS | ACSRSI | ACSRRS | ACSRRSI | ACSRRW | ACSRRWI | ACSRW | ACSRWI => {
            when {
                ins.as == ACSRCI or (ins.as == ACSRC and p.from.type == obj::TYPE_CONST) => {
                    ins.as = ACSRRCI
                    ins.rd = REG_ZERO
                }
                ins.as == ACSRC => {
                    ins.as = ACSRRC
                    ins.rd = REG_ZERO
                }
                ins.as == ACSRSI or (ins.as == ACSRS and p.from.type == obj::TYPE_CONST) => {
                    ins.as = ACSRRSI
                    ins.rd = REG_ZERO
                }
                ins.as == ACSRS => {
                    ins.as = ACSRRS
                    ins.rd = REG_ZERO
                }
                ins.as == ACSRWI or (ins.as == ACSRW and p.from.type == obj::TYPE_CONST) => {
                    ins.as = ACSRRWI
                    ins.rd = REG_ZERO
                }
                ins.as == ACSRW => {
                    ins.as = ACSRRW
                    ins.rd = REG_ZERO
                }
                _ => {
                    if p.to.type != obj::TYPE_REG {
                        p.ctxt.diag("%v: needs an integer register output", p)
                        return nil
                    }
                }
            }
            if p.rest_args.length() == 0 or p.rest_args[0].addr.type != obj::TYPE_SPECIAL {
                p.ctxt.diag("%v: missing CSR name", p)
                return nil
            }
            if ins.as == ACSRR {
                ins.as = ACSRRS
                ins.rs1 = REG_ZERO
            } else if p.from.type == obj::TYPE_CONST {
                let imm = p.from.offset
                if imm < 0 or imm >= 32 {
                    p.ctxt.diag("%v: immediate out of range 0 to 31", p)
                    return nil
                }
                ins.rs1 = (imm as uint32) + REG_ZERO
            } else if p.from.type == obj::TYPE_REG {
                ins.rs1 = p.from.reg as uint32
            } else {
                p.ctxt.diag("%v: integer register or immediate expected for 1st operand", p)
                return nil
            }
            let csr_num = (p.rest_args[0].addr.offset as SpecialOperand).encode()
            if csr_num >= 1 << 12 {
                p.ctxt.diag("%v: unknown CSR", p)
                return nil
            }
            {
                let (_, ok) = cs_rs[csr_num as uint16]
                if not ok {
                    p.ctxt.diag("%v: unknown CSR", p)
                    return nil
                }
            }
            ins.imm = csr_num as int64
            if ins.imm > 2047 {
                ins.imm -= 4096
            }
            ins.rs2 = obj::REG_NONE
        }
        AFENCE => {
            (ins.rd, ins.rs1, ins.rs2) = (REG_ZERO, REG_ZERO, obj::REG_NONE)
            if p.scond == FENCE_TSO_SUFFIX_BIT {
                if p.from.type != obj::TYPE_NONE or p.to.type != obj::TYPE_NONE {
                    p.ctxt.diag("FENCE.TSO must not have operands: %v", p)
                }
                ins.imm = sign_extend((8 << 8) | (3 << 4) | 3, 12)
            } else {
                let (pred, mutable ok) = encode_fence_operand(&p.from)
                if not ok {
                    p.ctxt.diag("invalid FENCE predecessor operand: %v", p)
                }
                let mutable succ: uint32 = 0
                (succ, ok) = encode_fence_operand(&p.to)
                if not ok {
                    p.ctxt.diag("invalid FENCE successor operand: %v", p)
                }
                ins.imm = ((pred << 4) | succ) as int64
            }
        }
        APAUSE => {
            (ins.as, ins.rd, ins.rs1, ins.rs2) = (AFENCE, REG_ZERO, REG_ZERO, obj::REG_NONE)
            ins.imm = 0x010
        }
        AFCVTWS | AFCVTLS | AFCVTWUS | AFCVTLUS | AFCVTWD | AFCVTLD | AFCVTWUD | AFCVTLUD => {
            if p.scond & RM_SUFFIX_BIT == 0 {
                ins.funct3 = RM_RTZ as uint32
            } else {
                ins.funct3 = (p.scond & ~(RM_SUFFIX_BIT as byte)) as uint32
            }
        }
        AFNES | AFNED => {
            if p.to.type != obj::TYPE_REG {
                p.ctxt.diag("%v needs an integer register output", p)
                return nil
            }
            if ins.as == AFNES {
                ins.as = AFEQS
            } else {
                ins.as = AFEQD
            }
            let ins2 = &Instruction { as: AXORI, rd: ins.rd, rs1: ins.rd, imm: 1 }
            inss = inss.appending(ins2)
        }
        AFSQRTS | AFSQRTD => {
            ins.rs1 = p.from.reg as uint32
            ins.rs2 = REG_F0
        }
        AFMADDS | AFMSUBS | AFNMADDS | AFNMSUBS | AFMADDD | AFMSUBD | AFNMADDD | AFNMSUBD => {
            (ins.rs1, ins.rs2) = (ins.rs2, ins.rs1)
        }
        ANEG | ANEGW => {
            ins.as = ASUB
            if p.as == ANEGW {
                ins.as = ASUBW
            }
            ins.rs1 = REG_ZERO
            if ins.rd == obj::REG_NONE {
                ins.rd = ins.rs2
            }
        }
        ANOT => {
            ins.as = AXORI
            (ins.rs1, ins.rs2) = (p.from.reg as uint32, obj::REG_NONE)
            if ins.rd == obj::REG_NONE {
                ins.rd = ins.rs1
            }
            ins.imm = -1
        }
        ASEQZ => {
            ins.as = ASLTIU
            (ins.rs1, ins.rs2) = (p.from.reg as uint32, obj::REG_NONE)
            ins.imm = 1
        }
        ASNEZ => {
            ins.as = ASLTU
            ins.rs1 = REG_ZERO
        }
        AFABSS => {
            ins.as = AFSGNJXS
            ins.rs1 = p.from.reg as uint32
        }
        AFABSD => {
            ins.as = AFSGNJXD
            ins.rs1 = p.from.reg as uint32
        }
        AFNEGS => {
            ins.as = AFSGNJNS
            ins.rs1 = p.from.reg as uint32
        }
        AFNEGD => {
            ins.as = AFSGNJND
            ins.rs1 = p.from.reg as uint32
        }
        ACLW | ACLD | ACFLD => {
            (ins.rs1, ins.rs2) = (ins.rs2, obj::REG_NONE)
        }
        ACSW | ACSD | ACFSD => {
            (ins.rs1, ins.rd) = (ins.rd, obj::REG_NONE)
            ins.imm = p.to.offset
        }
        ACSWSP | ACSDSP | ACFSDSP => {
            ins.imm = p.to.offset
        }
        ACANDI | ACSRLI | ACSRAI => {
            (ins.rs1, ins.rd) = (ins.rd, ins.rs1)
        }
        ACBEQZ | ACBNEZ => {
            (ins.rd, ins.rs1, ins.rs2) = (obj::REG_NONE, p.from.reg as uint32, obj::REG_NONE)
            ins.imm = p.to.offset
        }
        ACJR => {
            (ins.rd, ins.rs1) = (obj::REG_NONE, p.to.reg as uint32)
        }
        ACJ => {
            ins.imm = p.to.offset
        }
        ACNOP => {
            (ins.rd, ins.rs1) = (REG_ZERO, REG_ZERO)
        }
        AROL | AROLW | AROR | ARORW => {
            inss = instructions_for_rotate(p, ins)
        }
        ARORI => {
            if ins.imm < 0 or ins.imm > 63 {
                p.ctxt.diag("%v: immediate out of range 0 to 63", p)
            }
            inss = instructions_for_rotate(p, ins)
        }
        ARORIW => {
            if ins.imm < 0 or ins.imm > 31 {
                p.ctxt.diag("%v: immediate out of range 0 to 31", p)
            }
            inss = instructions_for_rotate(p, ins)
        }
        ASLLI | ASRLI | ASRAI => {
            if ins.imm < 0 or ins.imm > 63 {
                p.ctxt.diag("%v: immediate out of range 0 to 63", p)
            }
        }
        ASLLIW | ASRLIW | ASRAIW => {
            if ins.imm < 0 or ins.imm > 31 {
                p.ctxt.diag("%v: immediate out of range 0 to 31", p)
            }
        }
        ACLZ | ACLZW | ACTZ | ACTZW | ACPOP | ACPOPW | ASEXTB | ASEXTH | AZEXTH => {
            (ins.rs1, ins.rs2) = (p.from.reg as uint32, obj::REG_NONE)
        }
        AORCB | AREV8 => {
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, obj::REG_NONE)
        }
        AANDN | AORN => {
            if buildcfg::goriscv64 >= 22 {
                break
            }
            let mutable bitwise_op = AAND
            let mutable not_reg = ins.rd
            if ins.as == AORN {
                bitwise_op = AOR
            }
            if ins.rs1 == not_reg {
                not_reg = REG_TMP
            }
            inss = [&Instruction { as: AXORI, rs1: ins.rs2, rs2: obj::REG_NONE, rd: not_reg, imm: -1 }, &Instruction { as: bitwise_op, rs1: ins.rs1, rs2: not_reg, rd: ins.rd }]
        }
        AXNOR => {
            if buildcfg::goriscv64 >= 22 {
                break
            }
            ins.as = AXOR
            inss = inss.appending(&Instruction { as: AXORI, rs1: ins.rd, rs2: obj::REG_NONE, rd: ins.rd, imm: -1 })
        }
        AMIN | AMAX | AMINU | AMAXU => {
            inss = instructions_for_min_max(p, ins)
        }
        AVSETVLI | AVSETIVLI => {
            (ins.rs1, ins.rs2) = (ins.rs2, obj::REG_NONE)
            let (vtype, err) = encode_vector_type(p.rest_args[0].addr.offset, p.rest_args[1].addr.offset, p.rest_args[2].addr.offset, p.rest_args[3].addr.offset)
            if err != nil {
                p.ctxt.diag("%v: %v", p, err)
            }
            ins.imm = vtype
            if ins.as == AVSETIVLI {
                if p.from.type != obj::TYPE_CONST {
                    p.ctxt.diag("%v: expected immediate value", p)
                }
                ins.rs1 = p.from.offset as uint32
            }
        }
        AVLE8_V | AVLE16_V | AVLE32_V | AVLE64_V | AVSE8_V | AVSE16_V | AVSE32_V | AVSE64_V | AVLE8_FFV | AVLE16_FFV | AVLE32_FFV | AVLE64_FFV | AVLMV | AVSMV | AVLSEG2_E8_V | AVLSEG3_E8_V | AVLSEG4_E8_V | AVLSEG5_E8_V | AVLSEG6_E8_V | AVLSEG7_E8_V | AVLSEG8_E8_V | AVLSEG2_E16_V | AVLSEG3_E16_V | AVLSEG4_E16_V | AVLSEG5_E16_V | AVLSEG6_E16_V | AVLSEG7_E16_V | AVLSEG8_E16_V | AVLSEG2_E32_V | AVLSEG3_E32_V | AVLSEG4_E32_V | AVLSEG5_E32_V | AVLSEG6_E32_V | AVLSEG7_E32_V | AVLSEG8_E32_V | AVLSEG2_E64_V | AVLSEG3_E64_V | AVLSEG4_E64_V | AVLSEG5_E64_V | AVLSEG6_E64_V | AVLSEG7_E64_V | AVLSEG8_E64_V | AVSSEG2_E8_V | AVSSEG3_E8_V | AVSSEG4_E8_V | AVSSEG5_E8_V | AVSSEG6_E8_V | AVSSEG7_E8_V | AVSSEG8_E8_V | AVSSEG2_E16_V | AVSSEG3_E16_V | AVSSEG4_E16_V | AVSSEG5_E16_V | AVSSEG6_E16_V | AVSSEG7_E16_V | AVSSEG8_E16_V | AVSSEG2_E32_V | AVSSEG3_E32_V | AVSSEG4_E32_V | AVSSEG5_E32_V | AVSSEG6_E32_V | AVSSEG7_E32_V | AVSSEG8_E32_V | AVSSEG2_E64_V | AVSSEG3_E64_V | AVSSEG4_E64_V | AVSSEG5_E64_V | AVSSEG6_E64_V | AVSSEG7_E64_V | AVSSEG8_E64_V | AVLSEG2_E8_FFV | AVLSEG3_E8_FFV | AVLSEG4_E8_FFV | AVLSEG5_E8_FFV | AVLSEG6_E8_FFV | AVLSEG7_E8_FFV | AVLSEG8_E8_FFV | AVLSEG2_E16_FFV | AVLSEG3_E16_FFV | AVLSEG4_E16_FFV | AVLSEG5_E16_FFV | AVLSEG6_E16_FFV | AVLSEG7_E16_FFV | AVLSEG8_E16_FFV | AVLSEG2_E32_FFV | AVLSEG3_E32_FFV | AVLSEG4_E32_FFV | AVLSEG5_E32_FFV | AVLSEG6_E32_FFV | AVLSEG7_E32_FFV | AVLSEG8_E32_FFV | AVLSEG2_E64_FFV | AVLSEG3_E64_FFV | AVLSEG4_E64_FFV | AVLSEG5_E64_FFV | AVLSEG6_E64_FFV | AVLSEG7_E64_FFV | AVLSEG8_E64_FFV => {
            when {
                ins.rs1 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs1 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, obj::REG_NONE)
        }
        AVLSE8_V | AVLSE16_V | AVLSE32_V | AVLSE64_V | AVLUXEI8_V | AVLUXEI16_V | AVLUXEI32_V | AVLUXEI64_V | AVLOXEI8_V | AVLOXEI16_V | AVLOXEI32_V | AVLOXEI64_V | AVLSSEG2_E8_V | AVLSSEG3_E8_V | AVLSSEG4_E8_V | AVLSSEG5_E8_V | AVLSSEG6_E8_V | AVLSSEG7_E8_V | AVLSSEG8_E8_V | AVLSSEG2_E16_V | AVLSSEG3_E16_V | AVLSSEG4_E16_V | AVLSSEG5_E16_V | AVLSSEG6_E16_V | AVLSSEG7_E16_V | AVLSSEG8_E16_V | AVLSSEG2_E32_V | AVLSSEG3_E32_V | AVLSSEG4_E32_V | AVLSSEG5_E32_V | AVLSSEG6_E32_V | AVLSSEG7_E32_V | AVLSSEG8_E32_V | AVLSSEG2_E64_V | AVLSSEG3_E64_V | AVLSSEG4_E64_V | AVLSSEG5_E64_V | AVLSSEG6_E64_V | AVLSSEG7_E64_V | AVLSSEG8_E64_V | AVLOXSEG2_EI8_V | AVLOXSEG3_EI8_V | AVLOXSEG4_EI8_V | AVLOXSEG5_EI8_V | AVLOXSEG6_EI8_V | AVLOXSEG7_EI8_V | AVLOXSEG8_EI8_V | AVLOXSEG2_EI16_V | AVLOXSEG3_EI16_V | AVLOXSEG4_EI16_V | AVLOXSEG5_EI16_V | AVLOXSEG6_EI16_V | AVLOXSEG7_EI16_V | AVLOXSEG8_EI16_V | AVLOXSEG2_EI32_V | AVLOXSEG3_EI32_V | AVLOXSEG4_EI32_V | AVLOXSEG5_EI32_V | AVLOXSEG6_EI32_V | AVLOXSEG7_EI32_V | AVLOXSEG8_EI32_V | AVLOXSEG2_EI64_V | AVLOXSEG3_EI64_V | AVLOXSEG4_EI64_V | AVLOXSEG5_EI64_V | AVLOXSEG6_EI64_V | AVLOXSEG7_EI64_V | AVLOXSEG8_EI64_V | AVLUXSEG2_EI8_V | AVLUXSEG3_EI8_V | AVLUXSEG4_EI8_V | AVLUXSEG5_EI8_V | AVLUXSEG6_EI8_V | AVLUXSEG7_EI8_V | AVLUXSEG8_EI8_V | AVLUXSEG2_EI16_V | AVLUXSEG3_EI16_V | AVLUXSEG4_EI16_V | AVLUXSEG5_EI16_V | AVLUXSEG6_EI16_V | AVLUXSEG7_EI16_V | AVLUXSEG8_EI16_V | AVLUXSEG2_EI32_V | AVLUXSEG3_EI32_V | AVLUXSEG4_EI32_V | AVLUXSEG5_EI32_V | AVLUXSEG6_EI32_V | AVLUXSEG7_EI32_V | AVLUXSEG8_EI32_V | AVLUXSEG2_EI64_V | AVLUXSEG3_EI64_V | AVLUXSEG4_EI64_V | AVLUXSEG5_EI64_V | AVLUXSEG6_EI64_V | AVLUXSEG7_EI64_V | AVLUXSEG8_EI64_V => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            (ins.rs1, ins.rs2, ins.rs3) = (ins.rs2, ins.rs1, obj::REG_NONE)
        }
        AVSSE8_V | AVSSE16_V | AVSSE32_V | AVSSE64_V | AVSUXEI8_V | AVSUXEI16_V | AVSUXEI32_V | AVSUXEI64_V | AVSOXEI8_V | AVSOXEI16_V | AVSOXEI32_V | AVSOXEI64_V | AVSSSEG2_E8_V | AVSSSEG3_E8_V | AVSSSEG4_E8_V | AVSSSEG5_E8_V | AVSSSEG6_E8_V | AVSSSEG7_E8_V | AVSSSEG8_E8_V | AVSSSEG2_E16_V | AVSSSEG3_E16_V | AVSSSEG4_E16_V | AVSSSEG5_E16_V | AVSSSEG6_E16_V | AVSSSEG7_E16_V | AVSSSEG8_E16_V | AVSSSEG2_E32_V | AVSSSEG3_E32_V | AVSSSEG4_E32_V | AVSSSEG5_E32_V | AVSSSEG6_E32_V | AVSSSEG7_E32_V | AVSSSEG8_E32_V | AVSSSEG2_E64_V | AVSSSEG3_E64_V | AVSSSEG4_E64_V | AVSSSEG5_E64_V | AVSSSEG6_E64_V | AVSSSEG7_E64_V | AVSSSEG8_E64_V | AVSOXSEG2_EI8_V | AVSOXSEG3_EI8_V | AVSOXSEG4_EI8_V | AVSOXSEG5_EI8_V | AVSOXSEG6_EI8_V | AVSOXSEG7_EI8_V | AVSOXSEG8_EI8_V | AVSOXSEG2_EI16_V | AVSOXSEG3_EI16_V | AVSOXSEG4_EI16_V | AVSOXSEG5_EI16_V | AVSOXSEG6_EI16_V | AVSOXSEG7_EI16_V | AVSOXSEG8_EI16_V | AVSOXSEG2_EI32_V | AVSOXSEG3_EI32_V | AVSOXSEG4_EI32_V | AVSOXSEG5_EI32_V | AVSOXSEG6_EI32_V | AVSOXSEG7_EI32_V | AVSOXSEG8_EI32_V | AVSOXSEG2_EI64_V | AVSOXSEG3_EI64_V | AVSOXSEG4_EI64_V | AVSOXSEG5_EI64_V | AVSOXSEG6_EI64_V | AVSOXSEG7_EI64_V | AVSOXSEG8_EI64_V | AVSUXSEG2_EI8_V | AVSUXSEG3_EI8_V | AVSUXSEG4_EI8_V | AVSUXSEG5_EI8_V | AVSUXSEG6_EI8_V | AVSUXSEG7_EI8_V | AVSUXSEG8_EI8_V | AVSUXSEG2_EI16_V | AVSUXSEG3_EI16_V | AVSUXSEG4_EI16_V | AVSUXSEG5_EI16_V | AVSUXSEG6_EI16_V | AVSUXSEG7_EI16_V | AVSUXSEG8_EI16_V | AVSUXSEG2_EI32_V | AVSUXSEG3_EI32_V | AVSUXSEG4_EI32_V | AVSUXSEG5_EI32_V | AVSUXSEG6_EI32_V | AVSUXSEG7_EI32_V | AVSUXSEG8_EI32_V | AVSUXSEG2_EI64_V | AVSUXSEG3_EI64_V | AVSUXSEG4_EI64_V | AVSUXSEG5_EI64_V | AVSUXSEG6_EI64_V | AVSUXSEG7_EI64_V | AVSUXSEG8_EI64_V => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (ins.rs2, ins.rd, ins.rs1, obj::REG_NONE)
        }
        AVL1_RV | AVL1_RE8_V | AVL1_RE16_V | AVL1_RE32_V | AVL1_RE64_V | AVL2_RV | AVL2_RE8_V | AVL2_RE16_V | AVL2_RE32_V | AVL2_RE64_V | AVL4_RV | AVL4_RE8_V | AVL4_RE16_V | AVL4_RE32_V | AVL4_RE64_V | AVL8_RV | AVL8_RE8_V | AVL8_RE16_V | AVL8_RE32_V | AVL8_RE64_V => {
            when ins.as is {
                AVL1_RV => {
                    ins.as = AVL1_RE8_V
                }
                AVL2_RV => {
                    ins.as = AVL2_RE8_V
                }
                AVL4_RV => {
                    ins.as = AVL4_RE8_V
                }
                AVL8_RV => {
                    ins.as = AVL8_RE8_V
                }
            }
            if ins.rs1 != obj::REG_NONE {
                p.ctxt.diag("%v: too many operands for instruction", p)
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, obj::REG_NONE)
        }
        AVS1_RV | AVS2_RV | AVS4_RV | AVS8_RV => {
            if ins.rs1 != obj::REG_NONE {
                p.ctxt.diag("%v: too many operands for instruction", p)
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, obj::REG_NONE)
        }
        AVADDVV | AVADDVX | AVSUBVV | AVSUBVX | AVRSUBVX | AVWADDUVV | AVWADDUVX | AVWSUBUVV | AVWSUBUVX | AVWADDVV | AVWADDVX | AVWSUBVV | AVWSUBVX | AVWADDUWV | AVWADDUWX | AVWSUBUWV | AVWSUBUWX | AVWADDWV | AVWADDWX | AVWSUBWV | AVWSUBWX | AVANDVV | AVANDVX | AVORVV | AVORVX | AVXORVV | AVXORVX | AVSLLVV | AVSLLVX | AVSRLVV | AVSRLVX | AVSRAVV | AVSRAVX | AVMSEQVV | AVMSEQVX | AVMSNEVV | AVMSNEVX | AVMSLTUVV | AVMSLTUVX | AVMSLTVV | AVMSLTVX | AVMSLEUVV | AVMSLEUVX | AVMSLEVV | AVMSLEVX | AVMSGTUVX | AVMSGTVX | AVMINUVV | AVMINUVX | AVMINVV | AVMINVX | AVMAXUVV | AVMAXUVX | AVMAXVV | AVMAXVX | AVMULVV | AVMULVX | AVMULHVV | AVMULHVX | AVMULHUVV | AVMULHUVX | AVMULHSUVV | AVMULHSUVX | AVDIVUVV | AVDIVUVX | AVDIVVV | AVDIVVX | AVREMUVV | AVREMUVX | AVREMVV | AVREMVX | AVWMULVV | AVWMULVX | AVWMULUVV | AVWMULUVX | AVWMULSUVV | AVWMULSUVX | AVNSRLWV | AVNSRLWX | AVNSRAWV | AVNSRAWX | AVSADDUVV | AVSADDUVX | AVSADDUVI | AVSADDVV | AVSADDVX | AVSADDVI | AVSSUBUVV | AVSSUBUVX | AVSSUBVV | AVSSUBVX | AVAADDUVV | AVAADDUVX | AVAADDVV | AVAADDVX | AVASUBUVV | AVASUBUVX | AVASUBVV | AVASUBVX | AVSMULVV | AVSMULVX | AVSSRLVV | AVSSRLVX | AVSSRLVI | AVSSRAVV | AVSSRAVX | AVSSRAVI | AVNCLIPUWV | AVNCLIPUWX | AVNCLIPUWI | AVNCLIPWV | AVNCLIPWX | AVNCLIPWI | AVFADDVV | AVFADDVF | AVFSUBVV | AVFSUBVF | AVFRSUBVF | AVFWADDVV | AVFWADDVF | AVFWSUBVV | AVFWSUBVF | AVFWADDWV | AVFWADDWF | AVFWSUBWV | AVFWSUBWF | AVFMULVV | AVFMULVF | AVFDIVVV | AVFDIVVF | AVFRDIVVF | AVFWMULVV | AVFWMULVF | AVFMINVV | AVFMINVF | AVFMAXVV | AVFMAXVF | AVFSGNJVV | AVFSGNJVF | AVFSGNJNVV | AVFSGNJNVF | AVFSGNJXVV | AVFSGNJXVF | AVMFEQVV | AVMFEQVF | AVMFNEVV | AVMFNEVF | AVMFLTVV | AVMFLTVF | AVMFLEVV | AVMFLEVF | AVMFGTVF | AVMFGEVF | AVREDSUMVS | AVREDMAXUVS | AVREDMAXVS | AVREDMINUVS | AVREDMINVS | AVREDANDVS | AVREDORVS | AVREDXORVS | AVWREDSUMUVS | AVWREDSUMVS | AVFREDOSUMVS | AVFREDUSUMVS | AVFREDMAXVS | AVFREDMINVS | AVFWREDOSUMVS | AVFWREDUSUMVS | AVSLIDEUPVX | AVSLIDEDOWNVX | AVSLIDE1_UPVX | AVFSLIDE1_UPVF | AVSLIDE1_DOWNVX | AVFSLIDE1_DOWNVF | AVRGATHERVV | AVRGATHEREI16_VV | AVRGATHERVX | AVANDNVV | AVANDNVX | AVROLVV | AVROLVX | AVRORVV | AVRORVX | AVWSLLVV | AVWSLLVX | AVCLMULVV | AVCLMULVX | AVCLMULHVV | AVCLMULHVX => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, obj::REG_NONE)
        }
        AVFMACCVV | AVFMACCVF | AVFNMACCVV | AVFNMACCVF | AVFMSACVV | AVFMSACVF | AVFNMSACVV | AVFNMSACVF | AVFMADDVV | AVFMADDVF | AVFNMADDVV | AVFNMADDVF | AVFMSUBVV | AVFMSUBVF | AVFNMSUBVV | AVFNMSUBVF | AVFWMACCVV | AVFWMACCVF | AVFWNMACCVV | AVFWNMACCVF | AVFWMSACVV | AVFWMSACVF | AVFWNMSACVV | AVFWNMSACVF | AVMACCVV | AVMACCVX | AVNMSACVV | AVNMSACVX | AVMADDVV | AVMADDVX | AVNMSUBVV | AVNMSUBVX | AVWMACCUVV | AVWMACCUVX | AVWMACCVV | AVWMACCVX | AVWMACCSUVV | AVWMACCSUVX | AVWMACCUSVX => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (p.to.reg as uint32, p.reg as uint32, p.from.reg as uint32, obj::REG_NONE)
        }
        AVADDVI | AVRSUBVI | AVANDVI | AVORVI | AVXORVI | AVMSEQVI | AVMSNEVI | AVMSLEUVI | AVMSLEVI | AVMSGTUVI | AVMSGTVI | AVSLLVI | AVSRLVI | AVSRAVI | AVNSRLWI | AVNSRAWI | AVRGATHERVI | AVSLIDEUPVI | AVSLIDEDOWNVI | AVRORVI | AVWSLLVI => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (p.to.reg as uint32, obj::REG_NONE, p.reg as uint32, obj::REG_NONE)
        }
        AVZEXTVF2 | AVSEXTVF2 | AVZEXTVF4 | AVSEXTVF4 | AVZEXTVF8 | AVSEXTVF8 | AVFSQRTV | AVFRSQRT7_V | AVFREC7_V | AVFCLASSV | AVFCVTXUFV | AVFCVTXFV | AVFCVTRTZXUFV | AVFCVTRTZXFV | AVFCVTFXUV | AVFCVTFXV | AVFWCVTXUFV | AVFWCVTXFV | AVFWCVTRTZXUFV | AVFWCVTRTZXFV | AVFWCVTFXUV | AVFWCVTFXV | AVFWCVTFFV | AVFNCVTXUFW | AVFNCVTXFW | AVFNCVTRTZXUFW | AVFNCVTRTZXFW | AVFNCVTFXUW | AVFNCVTFXW | AVFNCVTFFW | AVFNCVTRODFFW | AVBREVV | AVBREV8_V | AVREV8_V | AVCLZV | AVCTZV | AVCPOPV => {
            when {
                ins.rs1 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs1 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            ins.rs1 = obj::REG_NONE
        }
        AVMVVV | AVMVVX => {
            if ins.rs1 != obj::REG_NONE {
                p.ctxt.diag("%v: too many operands for instruction", p)
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, REG_V0)
        }
        AVMVVI => {
            if ins.rs1 != obj::REG_NONE {
                p.ctxt.diag("%v: too many operands for instruction", p)
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, obj::REG_NONE, REG_V0)
        }
        AVFMVVF => {
            ins.funct7 |= 1
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, REG_V0)
        }
        AVADCVIM | AVADCVVM | AVADCVXM | AVSBCVVM | AVSBCVXM => {
            if ins.rd == REG_V0 {
                p.ctxt.diag("%v: invalid destination register V0", p)
            }
            {
                if ins.rs3 != REG_V0 {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
                (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, obj::REG_NONE)
            }
        }
        AVMADCVVM | AVMADCVXM | AVMSBCVVM | AVMSBCVXM | AVMADCVIM | AVMERGEVVM | AVMERGEVXM | AVMERGEVIM | AVFMERGEVFM => {
            if ins.rs3 != REG_V0 {
                p.ctxt.diag("%v: invalid vector mask register", p)
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, obj::REG_NONE)
        }
        AVMADCVV | AVMADCVX | AVMSBCVV | AVMSBCVX | AVMADCVI => {
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32)
        }
        AVNEGV | AVWCVTXXV | AVWCVTUXXV | AVNCVTXXW => {
            when {
                ins.rs1 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs1 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            when ins.as is {
                AVNEGV => {
                    ins.as = AVRSUBVX
                }
                AVWCVTXXV => {
                    ins.as = AVWADDVX
                }
                AVWCVTUXXV => {
                    ins.as = AVWADDUVX
                }
                AVNCVTXXW => {
                    ins.as = AVNSRLWX
                }
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, REG_X0, p.from.reg as uint32)
        }
        AVNOTV => {
            when {
                ins.rs1 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs1 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            ins.as = AVXORVI
            (ins.rd, ins.rs1, ins.rs2, ins.imm) = (p.to.reg as uint32, obj::REG_NONE, p.from.reg as uint32, -1)
        }
        AVMSGTVV | AVMSGTUVV | AVMSGEVV | AVMSGEUVV | AVMFGTVV | AVMFGEVV => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            when ins.as is {
                AVMSGTVV => {
                    ins.as = AVMSLTVV
                }
                AVMSGTUVV => {
                    ins.as = AVMSLTUVV
                }
                AVMSGEVV => {
                    ins.as = AVMSLEVV
                }
                AVMSGEUVV => {
                    ins.as = AVMSLEUVV
                }
                AVMFGTVV => {
                    ins.as = AVMFLTVV
                }
                AVMFGEVV => {
                    ins.as = AVMFLEVV
                }
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3) = (p.to.reg as uint32, p.reg as uint32, p.from.reg as uint32, obj::REG_NONE)
        }
        AVMSLTVI | AVMSLTUVI | AVMSGEVI | AVMSGEUVI => {
            when {
                ins.rs3 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs3 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            when ins.as is {
                AVMSLTVI => {
                    ins.as = AVMSLEVI
                }
                AVMSLTUVI => {
                    ins.as = AVMSLEUVI
                }
                AVMSGEVI => {
                    ins.as = AVMSGTVI
                }
                AVMSGEUVI => {
                    ins.as = AVMSGTUVI
                }
            }
            (ins.rd, ins.rs1, ins.rs2, ins.rs3, ins.imm) = (p.to.reg as uint32, obj::REG_NONE, p.reg as uint32, obj::REG_NONE, ins.imm - 1)
        }
        AVFABSV | AVFNEGV => {
            when {
                ins.rs1 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs1 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            when ins.as is {
                AVFABSV => {
                    ins.as = AVFSGNJXVV
                }
                AVFNEGV => {
                    ins.as = AVFSGNJNVV
                }
            }
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, p.from.reg as uint32)
        }
        AVMANDMM | AVMNANDMM | AVMANDNMM | AVMXORMM | AVMORMM | AVMNORMM | AVMORNMM | AVMXNORMM | AVMMVM | AVMNOTM | AVCOMPRESSVM => {
            (ins.rd, ins.rs1, ins.rs2) = (p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32)
            when ins.as is {
                AVMMVM => {
                    (ins.as, ins.rs2) = (AVMANDMM, ins.rs1)
                }
                AVMNOTM => {
                    (ins.as, ins.rs2) = (AVMNANDMM, ins.rs1)
                }
            }
        }
        AVMCLRM | AVMSETM => {
            (ins.rd, ins.rs1, ins.rs2) = (p.from.reg as uint32, p.from.reg as uint32, p.from.reg as uint32)
            when ins.as is {
                AVMCLRM => {
                    ins.as = AVMXORMM
                }
                AVMSETM => {
                    ins.as = AVMXNORMM
                }
            }
        }
        AVCPOPM | AVFIRSTM | AVMSBFM | AVMSIFM | AVMSOFM | AVIOTAM => {
            when {
                ins.rs1 == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rs1 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            ins.rs1 = obj::REG_NONE
        }
        AVIDV => {
            when {
                ins.rd == obj::REG_NONE => {
                    ins.funct7 |= 1
                }
                ins.rd != obj::REG_NONE and ins.rs2 != REG_V0 => {
                    p.ctxt.diag("%v: invalid vector mask register", p)
                }
            }
            if ins.rd == obj::REG_NONE {
                ins.rd = p.from.reg as uint32
            }
            (ins.rs1, ins.rs2) = (obj::REG_NONE, REG_V0)
        }
    }
    if compress and p.mark & NEED_RELOC == 0 {
        for ins in inss {
            ins.compress()
        }
    }
    for ins in inss {
        ins.p = p
    }
    return inss
}

// assemble emits machine code.
// It is called at the very end of the assembly process.
function assemble(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline {
        ctxt.diag("-spectre=ret not supported on riscv")
        ctxt.retpoline = false
    }
    if ctxt.errors > 0 {
        return
    }
    {
        let mutable p = cursym.func().text
        while p != nil {
            when p.as is {
                AJAL => {
                    if p.mark & NEED_JAL_RELOC == NEED_JAL_RELOC {
                        cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_RISCV_JAL, off: p.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
                    }
                }
                ACJALR | AJALR => {
                    if p.to.sym != nil {
                        ctxt.diag("%v: unexpected AJALR with to symbol", p)
                    }
                }
                AAUIPC | AMOV | AMOVB | AMOVH | AMOVW | AMOVBU | AMOVHU | AMOVWU | AMOVF | AMOVD => {
                    let mutable addr: &obj::Addr = nil
                    let mutable rt: objabi::RelocType = 0
                    if p.mark & NEED_CALL_RELOC == NEED_CALL_RELOC {
                        rt = objabi::R_RISCV_CALL
                        addr = &p.from
                    } else if p.mark & NEED_PCREL_ITYPE_RELOC == NEED_PCREL_ITYPE_RELOC {
                        rt = objabi::R_RISCV_PCREL_ITYPE
                        addr = &p.from
                    } else if p.mark & NEED_PCREL_STYPE_RELOC == NEED_PCREL_STYPE_RELOC {
                        rt = objabi::R_RISCV_PCREL_STYPE
                        addr = &p.to
                    } else if p.mark & NEED_GOT_PCREL_ITYPE_RELOC == NEED_GOT_PCREL_ITYPE_RELOC {
                        rt = objabi::R_RISCV_GOT_PCREL_ITYPE
                        addr = &p.from
                    } else {
                        break
                    }
                    if p.as == AAUIPC {
                        if p.link == nil {
                            ctxt.diag("AUIPC needing PC-relative reloc missing following instruction")
                            break
                        }
                        addr = &p.rest_args[0].addr
                    }
                    if addr.sym == nil {
                        ctxt.diag("PC-relative relocation missing symbol")
                        break
                    }
                    if addr.sym.type == objabi::STLSBSS {
                        if ctxt.flag_shared {
                            rt = objabi::R_RISCV_TLS_IE
                        } else {
                            rt = objabi::R_RISCV_TLS_LE
                        }
                    }
                    cursym.add_rel(ctxt, obj::Reloc { type: rt, off: p.pc as int32, siz: 8, sym: addr.sym, add: addr.offset })
                }
                obj::APCALIGN => {
                    let aligned_value = p.from.offset
                    let mutable v = pc_align_pad_length(p.pc, aligned_value)
                    let mutable offset = p.pc
                    while v >= 4 {
                        cursym.write_bytes(ctxt, offset, [0x13, 0x00, 0x00, 0x00])
                        offset += 4
                        v -= 4
                    }
                    if v == 2 {
                        cursym.write_bytes(ctxt, offset, [0x01, 0x00])
                        offset += 2
                    } else if v != 0 {
                        ctxt.diag("bad PCALIGN pad length")
                    }
                    p = p.link
                    continue
                }
            }
            let mutable offset = p.pc
            for ins in instructions_for_prog(p, ctxt.compress_instructions) {
                {
                    let (ic, err) = ins.encode()
                    if err == nil {
                        cursym.write_int(ctxt, offset, ins.length(), ic as int64)
                        offset += ins.length() as int64
                    }
                }
                if ins.uses_reg_tmp() {
                    p.mark |= USES_REG_TMP
                }
            }
            p = p.link
        }
    }
    obj::mark_unsafe_points(ctxt, cursym.func().text, newprog, is_unsafe_point, nil)
}

function is_unsafe_point(p: &obj::Prog) -> boolean {
    return p.mark & USES_REG_TMP == USES_REG_TMP or p.from.reg == REG_TMP or p.to.reg == REG_TMP or p.reg == REG_TMP
}

export function parse_suffix(mutable prog: &obj::Prog, mutable cond: string) -> Error {
    let mutable err: Error = nil
    cond = strings::trim_prefix(cond, ".")
    when prog.as is {
        AFCVTWS | AFCVTLS | AFCVTWUS | AFCVTLUS | AFCVTWD | AFCVTLD | AFCVTWUD | AFCVTLUD => {
            (prog.scond, err) = rm_suffix_encode(cond)
        }
        AFENCE => {
            if cond == "TSO" {
                prog.scond = FENCE_TSO_SUFFIX_BIT
            } else {
                err = fmt::errorf("unrecognized suffix .%q", cond)
            }
        }
        _ => {
            if cond != "" {
                err = fmt::errorf("unrecognized suffix .%q", cond)
            }
        }
    }
    return err
}

export let link_riscv64 = obj::LinkArch {
    arch: sys::arch_riscv64,
    init: buildop,
    preprocess: preprocess,
    assemble: assemble,
    progedit: progedit,
    unary_dst: unary_dst,
    dwarf_registers: riscv64_dwarf_registers,
}
