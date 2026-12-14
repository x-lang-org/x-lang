// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/asm/asm.go
module asm

import fmt
import internal.abi
import strconv
import strings
import text.scanner
import cmd.asm.internal.arch
import cmd.asm.internal.flags
import cmd.asm.internal.lex
import cmd.internal.obj
import cmd.internal.obj.arm64
import cmd.internal.obj.ppc64
import cmd.internal.obj.riscv
import cmd.internal.obj.x86
import cmd.internal.sys

let mutable test_out: &strings::Builder = nil

// Parser.append adds the Prog to the end of the program-thus-far.
// If doLabel is set, it also defines the labels collect for this Prog.
function (mutable p: &Parser).append(mutable prog: &obj::Prog, cond: string, do_label: boolean) {
    if cond != "" {
        when p.arch.link_arch.arch.family is {
            sys::ARM => {
                if not arch::arm_condition_codes(prog, cond) {
                    p.errorf("unrecognized condition code .%q", cond)
                    return
                }
            }
            sys::ARM64 => {
                if not arch::arm64_suffix(prog, cond) {
                    p.errorf("unrecognized suffix .%q", cond)
                    return
                }
            }
            sys::AMD64 | sys::I386 => {
                {
                    let err = x86::parse_suffix(prog, cond)
                    if err != nil {
                        p.errorf("%v", err)
                        return
                    }
                }
            }
            sys::RISCV64 => {
                {
                    let err = riscv::parse_suffix(prog, cond)
                    if err != nil {
                        p.errorf("unrecognized suffix .%q", cond)
                        return
                    }
                }
            }
            _ => {
                p.errorf("unrecognized suffix .%q", cond)
                return
            }
        }
    }
    if p.first_prog == nil {
        p.first_prog = prog
    } else {
        p.last_prog.link = prog
    }
    p.last_prog = prog
    if do_label {
        p.pc += 1
        for label in p.pending_labels {
            if p.labels[label] != nil {
                p.errorf("label %q multiply defined", label)
                return
            }
            p.labels[label] = prog
        }
        p.pending_labels = p.pending_labels[0..<0]
    }
    prog.pc = p.pc
    if *flags::debug {
        fmt::println(p.line_num, prog)
    }
    if test_out != nil {
        fmt::fprintln(test_out, prog)
    }
}

// Parser.valid_symbol checks that addr represents a valid name for a pseudo-op.
function (mutable p: &Parser).valid_symbol(pseudo: string, addr: &obj::Addr, offset_ok: boolean) -> boolean {
    if addr.sym == nil or (addr.name != obj::NAME_EXTERN and addr.name != obj::NAME_STATIC) or addr.scale != 0 or addr.reg != 0 {
        p.errorf("%s symbol %q must be a symbol(SB)", pseudo, symbol_name(addr))
        return false
    }
    if not offset_ok and addr.offset != 0 {
        p.errorf("%s symbol %q must not be offset from SB", pseudo, symbol_name(addr))
        return false
    }
    return true
}

// Parser.eval_integer evaluates an integer constant for a pseudo-op.
function (mutable p: &Parser).eval_integer(pseudo: string, operands: [lex::Token]) -> int64 {
    let mutable addr = p.address(operands)
    return p.get_constant_pseudo(pseudo, &addr)
}

// Parser.valid_immediate checks that addr represents an immediate constant.
function (mutable p: &Parser).valid_immediate(pseudo: string, addr: &obj::Addr) -> boolean {
    if addr.type != obj::TYPE_CONST or addr.name != 0 or addr.reg != 0 or addr.index != 0 {
        p.errorf("%s: expected immediate constant; found %s", pseudo, obj::dconv(&empty_prog, addr))
        return false
    }
    return true
}

// Parser.asm_text assembles a TEXT pseudo-op.
// TEXT runtime·sigtramp(SB),4,$0-0
function (mutable p: &Parser).asm_text(operands: [[lex::Token]]) {
    if operands.length() != 2 and operands.length() != 3 {
        p.errorf("expect two or three operands for TEXT")
        return
    }
    p.patch()
    p.labels = ({string: &obj::Prog})::new()
    let mutable name_addr = p.address(operands[0])
    if not p.valid_symbol("TEXT", &name_addr, false) {
        return
    }
    let name = symbol_name(&name_addr)
    let mutable next = 1
    let mutable flag = 0 as int64
    if operands.length() == 3 {
        flag = p.eval_integer("TEXT", operands[1])
        next += 1
    }
    if name_addr.sym.attribute.abi() == obj::ABI_INTERNAL and flag & obj::NOSPLIT == 0 {
        p.errorf("TEXT %q: ABIInternal requires NOSPLIT", name)
    }
    let mutable op = operands[next]
    if op.length() < 2 or op[0].scan_token != '$' {
        p.errorf("TEXT %s: frame size must be an immediate constant", name)
        return
    }
    op = op[1..]
    let mutable negative = false
    if op[0].scan_token == '-' {
        negative = true
        op = op[1..]
    }
    if op.length() == 0 or op[0].scan_token != scanner::INT {
        p.errorf("TEXT %s: frame size must be an immediate constant", name)
        return
    }
    let mutable frame_size = p.positive_atoi(op[0].string())
    if negative {
        frame_size = -frame_size
    }
    op = op[1..]
    let mutable arg_size = abi::ARGS_SIZE_UNKNOWN as int64
    if op.length() > 0 {
        if op.length() != 2 or op[0].scan_token != '-' or op[1].scan_token != scanner::INT {
            p.errorf("TEXT %s: argument size must be of form -integer", name)
            return
        }
        arg_size = p.positive_atoi(op[1].string())
    }
    p.ctxt.init_text_sym(name_addr.sym, flag as integer, p.pos())
    let mutable prog = &obj::Prog {
        ctxt: p.ctxt,
        as: obj::ATEXT,
        pos: p.pos(),
        from: name_addr,
        to: obj::Addr { type: obj::TYPE_TEXTSIZE, offset: frame_size },
    }
    name_addr.sym.func().text = prog
    prog.to.val = arg_size as int32
    p.append(prog, "", true)
}

// Parser.asm_data assembles a DATA pseudo-op.
// DATA masks<>+0x00(SB)/4, $0x00000000
function (mutable p: &Parser).asm_data(operands: [[lex::Token]]) {
    if operands.length() != 2 {
        p.errorf("expect two operands for DATA")
        return
    }
    let mutable op = operands[0]
    let n = op.length()
    if n < 3 or op[n - 2].scan_token != '/' or op[n - 1].scan_token != scanner::INT {
        p.errorf("expect /size for DATA argument")
        return
    }
    let szop = op[n - 1].string()
    let (sz, err) = strconv::atoi(szop)
    if err != nil {
        p.errorf("bad size for DATA argument: %q", szop)
    }
    op = op[..<n - 2]
    let mutable name_addr = p.address(op)
    if not p.valid_symbol("DATA", &name_addr, true) {
        return
    }
    let name = symbol_name(&name_addr)
    let value_addr = p.address(operands[1])
    when value_addr.type is {
        obj::TYPE_CONST | obj::TYPE_FCONST | obj::TYPE_SCONST | obj::TYPE_ADDR => {
        }
        _ => {
            p.errorf("DATA value must be an immediate constant or address")
            return
        }
    }
    {
        let (last_addr, ok) = p.data_addr[name]
        if ok and name_addr.offset < last_addr {
            p.errorf("overlapping DATA entry for %s", name)
            return
        }
    }
    p.data_addr[name] = name_addr.offset + (sz as int64)
    when value_addr.type is {
        obj::TYPE_CONST => {
            when sz is {
                1 | 2 | 4 | 8 => {
                    name_addr.sym.write_int(p.ctxt, name_addr.offset, sz, value_addr.offset)
                }
                _ => {
                    p.errorf("bad int size for DATA argument: %d", sz)
                }
            }
        }
        obj::TYPE_FCONST => {
            when sz is {
                4 => {
                    name_addr.sym.write_float32(p.ctxt, name_addr.offset, assert_as<float>(value_addr.val) as float32)
                }
                8 => {
                    name_addr.sym.write_float64(p.ctxt, name_addr.offset, assert_as<float>(value_addr.val))
                }
                _ => {
                    p.errorf("bad float size for DATA argument: %d", sz)
                }
            }
        }
        obj::TYPE_SCONST => {
            name_addr.sym.write_string(p.ctxt, name_addr.offset, sz, assert_as<string>(value_addr.val))
        }
        obj::TYPE_ADDR => {
            if sz == p.arch.link_arch.arch.ptr_size {
                name_addr.sym.write_addr(p.ctxt, name_addr.offset, sz, value_addr.sym, value_addr.offset)
            } else {
                p.errorf("bad addr size for DATA argument: %d", sz)
            }
        }
    }
}

// Parser.asm_globl assembles a GLOBL pseudo-op.
// GLOBL shifts<>(SB),8,$256
// GLOBL shifts<>(SB),$256
function (mutable p: &Parser).asm_globl(operands: [[lex::Token]]) {
    if operands.length() != 2 and operands.length() != 3 {
        p.errorf("expect two or three operands for GLOBL")
        return
    }
    let mutable name_addr = p.address(operands[0])
    if not p.valid_symbol("GLOBL", &name_addr, false) {
        return
    }
    let mutable next = 1
    let mutable flag = 0 as int64
    if operands.length() == 3 {
        flag = p.eval_integer("GLOBL", operands[1])
        next += 1
    }
    let mutable addr = p.address(operands[next])
    if not p.valid_immediate("GLOBL", &addr) {
        return
    }
    p.ctxt.globl_pos(name_addr.sym, addr.offset, flag as integer, p.pos())
}

// Parser.asm_pc_data assembles a PCDATA pseudo-op.
// PCDATA $2, $705
function (mutable p: &Parser).asm_pc_data(operands: [[lex::Token]]) {
    if operands.length() != 2 {
        p.errorf("expect two operands for PCDATA")
        return
    }
    let mutable key = p.address(operands[0])
    if not p.valid_immediate("PCDATA", &key) {
        return
    }
    let mutable value = p.address(operands[1])
    if not p.valid_immediate("PCDATA", &value) {
        return
    }
    let prog = &obj::Prog { ctxt: p.ctxt, as: obj::APCDATA, pos: p.pos(), from: key, to: value }
    p.append(prog, "", true)
}

// Parser.asm_pc_align assembles a PCALIGN pseudo-op.
// PCALIGN $16
function (mutable p: &Parser).asm_pc_align(operands: [[lex::Token]]) {
    if operands.length() != 1 {
        p.errorf("expect one operand for PCALIGN")
        return
    }
    let mutable key = p.address(operands[0])
    if not p.valid_immediate("PCALIGN", &key) {
        return
    }
    let prog = &obj::Prog { ctxt: p.ctxt, as: obj::APCALIGN, pos: p.pos(), from: key }
    p.append(prog, "", true)
}

// Parser.asm_func_data assembles a FUNCDATA pseudo-op.
// FUNCDATA $1, funcdata<>+4(SB)
function (mutable p: &Parser).asm_func_data(operands: [[lex::Token]]) {
    if operands.length() != 2 {
        p.errorf("expect two operands for FUNCDATA")
        return
    }
    let mutable value_addr = p.address(operands[0])
    if not p.valid_immediate("FUNCDATA", &value_addr) {
        return
    }
    let mutable name_addr = p.address(operands[1])
    if not p.valid_symbol("FUNCDATA", &name_addr, true) {
        return
    }
    let prog = &obj::Prog { ctxt: p.ctxt, as: obj::AFUNCDATA, pos: p.pos(), from: value_addr, to: name_addr }
    p.append(prog, "", true)
}

// Parser.asm_jump assembles a jump instruction.
// JMP	R1
// JMP	exit
// JMP	3(PC)
function (mutable p: &Parser).asm_jump(op: obj::As, cond: string, mutable a: [obj::Addr]) {
    let mutable target: &obj::Addr = nil
    let mutable prog = &obj::Prog { ctxt: p.ctxt, pos: p.pos(), as: op }
    let mutable target_addr = &prog.to
    when a.length() is {
        0 => {
            if p.arch.link_arch.arch.family == sys::WASM {
                target = &obj::Addr { type: obj::TYPE_NONE }
                break
            }
            p.errorf("wrong number of arguments to %s instruction", op)
            return
        }
        1 => {
            target = &a[0]
        }
        2 => {
            if p.arch.link_arch.arch.family == sys::ARM64 and arch::is_arm64_adr(op) {
                target = &a[0]
                prog.to = a[1]
                target_addr = &prog.from
            } else {
                target = &a[1]
                prog.from = a[0]
            }
        }
        3 => {
            if p.arch.link_arch.arch.family == sys::PPC64 {
                target = &a[2]
                prog.from = a[0]
                if a[0].type != obj::TYPE_CONST {
                    prog.from = obj::Addr { type: obj::TYPE_CONST, offset: p.get_constant(prog, op, &a[0]) }
                }
                prog.reg = a[1].reg
                if a[1].type != obj::TYPE_REG {
                    let c = p.get_constant(prog, op, &a[1])
                    let (reg, success) = ppc64::constant_to_c_rbit(c)
                    if not success {
                        p.errorf("invalid CR bit register number %d", c)
                    }
                    prog.reg = reg
                }
                break
            }
            if p.arch.link_arch.arch.family == sys::MIPS or p.arch.link_arch.arch.family == sys::MIPS64 or p.arch.link_arch.arch.family == sys::RISCV64 {
                target = &a[2]
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                break
            }
            if p.arch.link_arch.arch.family == sys::LOONG64 {
                target = &a[2]
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                break
            }
            if p.arch.link_arch.arch.family == sys::S390_X {
                target = &a[2]
                prog.from = a[0]
                if a[1].reg != 0 {
                    prog.reg = p.get_register(prog, op, &a[1])
                } else {
                    prog.add_rest_source(a[1])
                }
                break
            }
            if p.arch.link_arch.arch.family == sys::ARM64 {
                if a[0].type != obj::TYPE_CONST {
                    p.errorf("%s: expected immediate constant; found %s", op, obj::dconv(prog, &a[0]))
                    return
                }
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                target = &a[2]
                break
            }
            p.errorf("wrong number of arguments to %s instruction", op)
            return
        }
        4 => {
            if p.arch.link_arch.arch.family == sys::S390_X or p.arch.link_arch.arch.family == sys::PPC64 {
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source(a[2])
                target = &a[3]
                break
            }
            p.errorf("wrong number of arguments to %s instruction", op)
            return
        }
        _ => {
            p.errorf("wrong number of arguments to %s instruction", op)
            return
        }
    }
    when {
        target.type == obj::TYPE_BRANCH => {
            *target_addr = obj::Addr { type: obj::TYPE_BRANCH, offset: p.pc + 1 + target.offset }
        }
        target.type == obj::TYPE_REG => {
            *target_addr = *target
        }
        target.type == obj::TYPE_MEM and (target.name == obj::NAME_EXTERN or target.name == obj::NAME_STATIC) => {
            *target_addr = *target
        }
        target.type == obj::TYPE_INDIR and (target.name == obj::NAME_EXTERN or target.name == obj::NAME_STATIC) => {
            *target_addr = *target
            target_addr.type = obj::TYPE_INDIR
        }
        target.type == obj::TYPE_MEM and target.reg == 0 and target.offset == 0 => {
            if target.sym == nil {
                return
            }
            let target_prog = p.labels[target.sym.name]
            if target_prog == nil {
                p.to_patch = p.to_patch.appending(Patch { addr: target_addr, label: target.sym.name })
            } else {
                p.branch(target_addr, target_prog)
            }
        }
        target.type == obj::TYPE_MEM and target.name == obj::NAME_NONE => {
            *target_addr = *target
            if p.arch.link_arch.arch.family == sys::PPC64 and target.offset == 0 {
                target_addr.type = obj::TYPE_REG
            }
        }
        target.type == obj::TYPE_CONST => {
            *target_addr = a[0]
        }
        target.type == obj::TYPE_NONE => {
        }
        _ => {
            p.errorf("cannot assemble jump %+v", target)
            return
        }
    }
    p.append(prog, cond, true)
}

function (mutable p: &Parser).patch() {
    for patch in p.to_patch {
        let target_prog = p.labels[patch.label]
        if target_prog == nil {
            p.errorf("undefined label %s", patch.label)
            return
        }
        p.branch(patch.addr, target_prog)
    }
    p.to_patch = p.to_patch[..<0]
}

function (p: &Parser).branch(mutable addr: &obj::Addr, target: &obj::Prog) {
    *addr = obj::Addr { type: obj::TYPE_BRANCH, index: 0 }
    addr.val = target
}

function is_arm64_sve(op: obj::As) -> boolean {
    return op > arm64::ASVESTART
}

// Parser.asm_instruction assembles an instruction.
// MOVW R9, (R10)
function (mutable p: &Parser).asm_instruction(op: obj::As, mutable cond: string, mutable a: [obj::Addr]) {
    let mutable prog = &obj::Prog { ctxt: p.ctxt, pos: p.pos(), as: op }
    when a.length() is {
        0 => {
        }
        1 => {
            if p.arch.link_arch.unary_dst[op] or op == obj::ARET or op == obj::AGETCALLERPC {
                prog.to = a[0]
            } else {
                prog.from = a[0]
            }
            if p.arch.link_arch.arch.family == sys::PPC64 and arch::is_ppc64_neg(op) {
                prog.to = a[0]
                prog.from = a[0]
                break
            }
        }
        2 => {
            if p.arch.link_arch.arch.family == sys::ARM {
                if arch::is_armcmp(op) {
                    prog.from = a[0]
                    prog.reg = p.get_register(prog, op, &a[1])
                    break
                }
                if arch::is_arm_float_cmp(op) {
                    prog.from = a[0]
                    prog.reg = p.get_register(prog, op, &a[1])
                    break
                }
            } else if p.arch.link_arch.arch.family == sys::ARM64 and arch::is_arm64_cmp(op) {
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                break
            } else if p.arch.link_arch.arch.family == sys::MIPS or p.arch.link_arch.arch.family == sys::MIPS64 {
                if arch::is_mipscmp(op) or arch::is_mipsmul(op) {
                    prog.from = a[0]
                    prog.reg = p.get_register(prog, op, &a[1])
                    break
                }
            } else if p.arch.link_arch.arch.family == sys::LOONG64 {
                if arch::is_loong64_rdtime(op) {
                    prog.to = a[0]
                    if a[1].type != obj::TYPE_REG {
                        p.errorf("invalid addressing modes for 2nd operand to %s instruction, must be register", op)
                        return
                    }
                    prog.reg_to2 = a[1].reg
                    break
                }
                if arch::is_loong64_preld(op) {
                    prog.from = a[0]
                    prog.add_rest_source(a[1])
                    break
                }
            } else if p.arch.link_arch.arch.family == sys::RISCV64 {
                {
                    let (is_imm, special_index, ok) = arch::is_riscv64_pseudo_csro(op)
                    if ok {
                        if a[0].type != obj::TYPE_CONST and is_imm {
                            p.errorf("invalid value for first operand to %s instruction, must be a 5 bit unsigned immediate", op)
                            return
                        }
                        if a[special_index].type != obj::TYPE_SPECIAL {
                            p.errorf("invalid value for first or second operand to %s instruction, must be a CSR name", op)
                            return
                        }
                        prog.add_rest_source_args([a[special_index]])
                        if special_index == 0 {
                            prog.to = a[1]
                        } else {
                            prog.from = a[0]
                        }
                        break
                    }
                }
            }
            prog.from = a[0]
            prog.to = a[1]
        }
        3 => {
            when p.arch.link_arch.arch.family is {
                sys::MIPS | sys::MIPS64 => {
                    prog.from = a[0]
                    prog.reg = p.get_register(prog, op, &a[1])
                    prog.to = a[2]
                }
                sys::LOONG64 => {
                    when {
                        arch::is_loong64_amo(op) => {
                            prog.from = a[0]
                            prog.to = a[1]
                            prog.reg_to2 = a[2].reg
                        }
                        arch::is_loong64_preld(op) => {
                            prog.from = a[0]
                            prog.add_rest_source_args([a[1], a[2]])
                        }
                        _ => {
                            prog.from = a[0]
                            prog.reg = p.get_register(prog, op, &a[1])
                            prog.to = a[2]
                        }
                    }
                }
                sys::ARM => {
                    if arch::is_armstrex(op) {
                        prog.from = a[1]
                        prog.reg = p.get_register(prog, op, &a[0])
                        prog.to = a[2]
                        break
                    }
                    if arch::is_armbfx(op) {
                        prog.from = a[0]
                        prog.add_rest_source(a[1])
                        prog.to = a[2]
                        break
                    }
                    prog.from = a[0]
                    prog.reg = p.get_register(prog, op, &a[1])
                    prog.to = a[2]
                }
                sys::AMD64 => {
                    prog.from = a[0]
                    prog.add_rest_source(a[1])
                    prog.to = a[2]
                }
                sys::ARM64 => {
                    when {
                        arch::is_arm64_stlxr(op) => {
                            prog.from = a[0]
                            prog.to = a[1]
                            if a[2].type != obj::TYPE_REG {
                                p.errorf("invalid addressing modes for third operand to %s instruction, must be register", op)
                                return
                            }
                            prog.reg_to2 = a[2].reg
                        }
                        arch::is_arm64_tbl(op) => {
                            prog.from = a[0]
                            prog.add_rest_source(a[1])
                            prog.to = a[2]
                        }
                        arch::is_arm64_casp(op) => {
                            prog.from = a[0]
                            prog.to = a[1]
                            if a[0].type != obj::TYPE_REGREG or a[2].type != obj::TYPE_REGREG {
                                p.errorf("invalid addressing modes for 1st or 3rd operand to %s instruction, must be register pair", op)
                                return
                            }
                            prog.add_rest_dest(a[2])
                        }
                        is_arm64_sve(op) => {
                            prog.from = a[0]
                            prog.add_rest_source(a[1])
                            prog.to = a[2]
                        }
                        _ => {
                            prog.from = a[0]
                            prog.reg = p.get_register(prog, op, &a[1])
                            prog.to = a[2]
                        }
                    }
                }
                sys::I386 => {
                    prog.from = a[0]
                    prog.add_rest_source(a[1])
                    prog.to = a[2]
                }
                sys::PPC64 => {
                    if arch::is_ppc64_cmp(op) {
                        prog.from = a[0]
                        prog.reg = p.get_register(prog, op, &a[2])
                        prog.to = a[1]
                        break
                    }
                    prog.from = a[0]
                    prog.to = a[2]
                    when a[1].type is {
                        obj::TYPE_REG => {
                            prog.reg = p.get_register(prog, op, &a[1])
                        }
                        _ => {
                            prog.add_rest_source(a[1])
                        }
                    }
                }
                sys::RISCV64 => {
                    if arch::is_riscv64_amo(op) {
                        prog.from = a[0]
                        prog.to = a[1]
                        if a[2].type != obj::TYPE_REG {
                            p.errorf("invalid addressing modes for third operand to %s instruction, must be register", op)
                            return
                        }
                        prog.reg_to2 = a[2].reg
                        break
                    }
                    {
                        let (is_imm, ok) = arch::is_riscv64_csro(op)
                        if ok {
                            if a[0].type != obj::TYPE_CONST and is_imm {
                                p.errorf("invalid value for first operand to %s instruction, must be a 5 bit unsigned immediate", op)
                                return
                            }
                            if a[1].type != obj::TYPE_SPECIAL {
                                p.errorf("invalid value for second operand to %s instruction, must be a CSR name", op)
                                return
                            }
                            prog.add_rest_source_args([a[1]])
                            prog.from = a[0]
                            prog.to = a[2]
                            break
                        }
                    }
                    prog.from = a[0]
                    prog.reg = p.get_register(prog, op, &a[1])
                    prog.to = a[2]
                }
                sys::S390_X => {
                    prog.from = a[0]
                    if a[1].type == obj::TYPE_REG {
                        prog.reg = p.get_register(prog, op, &a[1])
                    } else {
                        prog.add_rest_source(a[1])
                    }
                    prog.to = a[2]
                }
                _ => {
                    p.errorf("TODO: implement three-operand instructions for this architecture")
                    return
                }
            }
        }
        4 => {
            if p.arch.link_arch.arch.family == sys::ARM {
                if arch::is_armbfx(op) {
                    prog.from = a[0]
                    prog.add_rest_source(a[1])
                    prog.reg = p.get_register(prog, op, &a[2])
                    prog.to = a[3]
                    break
                }
                if arch::is_armmula(op) {
                    p.get_register(prog, op, &a[0])
                    let r1 = p.get_register(prog, op, &a[1])
                    let r2 = p.get_register(prog, op, &a[2])
                    p.get_register(prog, op, &a[3])
                    prog.from = a[0]
                    prog.to = a[3]
                    prog.to.type = obj::TYPE_REGREG2
                    prog.to.offset = r2 as int64
                    prog.reg = r1
                    break
                }
            }
            if p.arch.link_arch.arch.family == sys::AMD64 {
                prog.from = a[0]
                prog.add_rest_source_args([a[1], a[2]])
                prog.to = a[3]
                break
            }
            if p.arch.link_arch.arch.family == sys::ARM64 {
                if is_arm64_sve(op) {
                    prog.from = a[0]
                    prog.add_rest_source_args([a[1], a[2]])
                    prog.to = a[3]
                    break
                }
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source(a[2])
                prog.to = a[3]
                break
            }
            if p.arch.link_arch.arch.family == sys::LOONG64 {
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source(a[2])
                prog.to = a[3]
                break
            }
            if p.arch.link_arch.arch.family == sys::PPC64 {
                prog.from = a[0]
                prog.to = a[3]
                if a[1].type == obj::TYPE_REG {
                    prog.reg = p.get_register(prog, op, &a[1])
                    prog.add_rest_source(a[2])
                } else {
                    prog.add_rest_source_args([a[1], a[2]])
                }
                break
            }
            if p.arch.link_arch.arch.family == sys::RISCV64 {
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source(a[2])
                prog.to = a[3]
                break
            }
            if p.arch.link_arch.arch.family == sys::S390_X {
                if a[1].type != obj::TYPE_REG {
                    p.errorf("second operand must be a register in %s instruction", op)
                    return
                }
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source(a[2])
                prog.to = a[3]
                break
            }
            p.errorf("can't handle %s instruction with 4 operands", op)
            return
        }
        5 => {
            if p.arch.link_arch.arch.family == sys::ARM64 and is_arm64_sve(op) {
                prog.from = a[0]
                prog.add_rest_source_args([a[1], a[2], a[3]])
                prog.to = a[4]
                break
            }
            if p.arch.link_arch.arch.family == sys::PPC64 {
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source_args([a[2], a[3]])
                prog.to = a[4]
                break
            }
            if p.arch.link_arch.arch.family == sys::AMD64 {
                prog.from = a[0]
                prog.add_rest_source_args([a[1], a[2], a[3]])
                prog.to = a[4]
                break
            }
            if p.arch.link_arch.arch.family == sys::S390_X {
                prog.from = a[0]
                prog.add_rest_source_args([a[1], a[2], a[3]])
                prog.to = a[4]
                break
            }
            p.errorf("can't handle %s instruction with 5 operands", op)
            return
        }
        6 => {
            if p.arch.link_arch.arch.family == sys::ARM64 and is_arm64_sve(op) {
                prog.from = a[0]
                prog.add_rest_source_args([a[1], a[2], a[3], a[4]])
                prog.to = a[5]
                break
            }
            if p.arch.link_arch.arch.family == sys::ARM and arch::is_armmrc(op) {
                prog.to.type = obj::TYPE_CONST
                let x0 = p.get_constant(prog, op, &a[0])
                let x1 = p.get_constant(prog, op, &a[1])
                let x2 = p.get_register(prog, op, &a[2]) as int64
                let x3 = p.get_register(prog, op, &a[3]) as int64
                let x4 = p.get_register(prog, op, &a[4]) as int64
                let x5 = p.get_constant(prog, op, &a[5])
                let (offset, mrc, ok) = arch::armmrc_offset(op, cond, x0, x1, x2, x3, x4, x5)
                if not ok {
                    p.errorf("unrecognized condition code .%q", cond)
                }
                prog.to.offset = offset
                cond = ""
                prog.as = mrc
                break
            }
            if p.arch.link_arch.arch.family == sys::PPC64 {
                prog.from = a[0]
                prog.reg = p.get_register(prog, op, &a[1])
                prog.add_rest_source_args([a[2], a[3], a[4]])
                prog.to = a[5]
                break
            }
            if p.arch.link_arch.arch.family == sys::RISCV64 and arch::is_riscv64_v_type_i(op) {
                prog.from = a[0]
                let vsew = p.get_special(prog, op, &a[1])
                let vlmul = p.get_special(prog, op, &a[2])
                let vtail = p.get_special(prog, op, &a[3])
                let vmask = p.get_special(prog, op, &a[4])
                {
                    let err = arch::riscv64_validate_vector_type(vsew, vlmul, vtail, vmask)
                    if err != nil {
                        p.errorf("invalid vtype: %v", err)
                    }
                }
                prog.add_rest_source_args([a[1], a[2], a[3], a[4]])
                prog.to = a[5]
                break
            }
            {
                p.errorf("can't handle %s instruction with %d operands", op, a.length())
                return
            }
        }
        _ => {
            p.errorf("can't handle %s instruction with %d operands", op, a.length())
            return
        }
    }
    p.append(prog, cond, true)
}

// symbol_name returns the symbol name, or an error string if none is available.
function symbol_name(addr: &obj::Addr) -> string {
    if addr.sym != nil {
        return addr.sym.name
    }
    return "<erroneous symbol>"
}

let mutable empty_prog = obj::Prog {}

// Parser.get_constant_pseudo checks that addr represents a plain constant and returns its value.
function (mutable p: &Parser).get_constant_pseudo(pseudo: string, addr: &obj::Addr) -> int64 {
    if addr.type != obj::TYPE_MEM or addr.name != 0 or addr.reg != 0 or addr.index != 0 {
        p.errorf("%s: expected integer constant; found %s", pseudo, obj::dconv(&empty_prog, addr))
    }
    return addr.offset
}

// Parser.get_constant checks that addr represents a plain constant and returns its value.
function (mutable p: &Parser).get_constant(prog: &obj::Prog, op: obj::As, addr: &obj::Addr) -> int64 {
    if addr.type != obj::TYPE_MEM or addr.name != 0 or addr.reg != 0 or addr.index != 0 {
        p.errorf("%s: expected integer constant; found %s", op, obj::dconv(prog, addr))
    }
    return addr.offset
}

// Parser.get_register checks that addr represents a register and returns its value.
function (mutable p: &Parser).get_register(prog: &obj::Prog, op: obj::As, addr: &obj::Addr) -> int16 {
    if addr.type != obj::TYPE_REG or addr.offset != 0 or addr.name != 0 or addr.index != 0 {
        p.errorf("%s: expected register; found %s", op, obj::dconv(prog, addr))
    }
    return addr.reg
}

// Parser.get_special checks that addr represents a special operand and returns its value.
function (mutable p: &Parser).get_special(prog: &obj::Prog, op: obj::As, addr: &obj::Addr) -> int64 {
    if addr.type != obj::TYPE_SPECIAL or addr.name != 0 or addr.reg != 0 or addr.index != 0 {
        p.errorf("%s: expected special operand; found %s", op, obj::dconv(prog, addr))
    }
    return addr.offset
}
