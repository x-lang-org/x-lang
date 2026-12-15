// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/internal/obj/wasm/wasmobj.x
module wasm

import bytes
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import encoding.binary
import fmt
import internal.abi
import io
import math

export let register: {string: int16} = {
    "SP": REG_SP,
    "CTXT": REG_CTXT,
    "g": REG_G,
    "RET0": REG_RET0,
    "RET1": REG_RET1,
    "RET2": REG_RET2,
    "RET3": REG_RET3,
    "PAUSE": REG_PAUSE,
    "R0": REG_R0,
    "R1": REG_R1,
    "R2": REG_R2,
    "R3": REG_R3,
    "R4": REG_R4,
    "R5": REG_R5,
    "R6": REG_R6,
    "R7": REG_R7,
    "R8": REG_R8,
    "R9": REG_R9,
    "R10": REG_R10,
    "R11": REG_R11,
    "R12": REG_R12,
    "R13": REG_R13,
    "R14": REG_R14,
    "R15": REG_R15,
    "F0": REG_F0,
    "F1": REG_F1,
    "F2": REG_F2,
    "F3": REG_F3,
    "F4": REG_F4,
    "F5": REG_F5,
    "F6": REG_F6,
    "F7": REG_F7,
    "F8": REG_F8,
    "F9": REG_F9,
    "F10": REG_F10,
    "F11": REG_F11,
    "F12": REG_F12,
    "F13": REG_F13,
    "F14": REG_F14,
    "F15": REG_F15,
    "F16": REG_F16,
    "F17": REG_F17,
    "F18": REG_F18,
    "F19": REG_F19,
    "F20": REG_F20,
    "F21": REG_F21,
    "F22": REG_F22,
    "F23": REG_F23,
    "F24": REG_F24,
    "F25": REG_F25,
    "F26": REG_F26,
    "F27": REG_F27,
    "F28": REG_F28,
    "F29": REG_F29,
    "F30": REG_F30,
    "F31": REG_F31,
    "V0": REG_V0,
    "V1": REG_V1,
    "V2": REG_V2,
    "V3": REG_V3,
    "V4": REG_V4,
    "V5": REG_V5,
    "V6": REG_V6,
    "V7": REG_V7,
    "V8": REG_V8,
    "V9": REG_V9,
    "V10": REG_V10,
    "V11": REG_V11,
    "V12": REG_V12,
    "V13": REG_V13,
    "V14": REG_V14,
    "V15": REG_V15,
    "PC_B": REG_PC_B,
}

let mutable register_names: [string]

function init() {
    obj::register_register(MINREG, MAXREG, rconv)
    obj::register_opcode(obj::A_BASE_WASM, anames)
    register_names = ([string])::with_length(MAXREG - MINREG)
    for (name, reg) in register {
        register_names[reg - MINREG] = name
    }
}

function rconv(r: integer) -> string {
    return register_names[r - MINREG]
}

let unary_dst: {obj::As: boolean} = {
    A_SET: true,
    A_TEE: true,
    A_CALL: true,
    A_CALL_INDIRECT: true,
    A_BR: true,
    A_BR_IF: true,
    A_BR_TABLE: true,
    AI32_STORE: true,
    AI64_STORE: true,
    AF32_STORE: true,
    AF64_STORE: true,
    AI32_STORE8: true,
    AI32_STORE16: true,
    AI64_STORE8: true,
    AI64_STORE16: true,
    AI64_STORE32: true,
    ACALLNORESUME: true,
}

export let linkwasm = obj::LinkArch { arch: sys::arch_wasm, init: instinit, preprocess: preprocess, assemble: assemble, unary_dst: unary_dst }

let mutable morestack: &obj::LSym

let mutable morestack_no_ctxt: &obj::LSym

let mutable sigpanic: &obj::LSym

let mutable wasm_pc_f_loop_export: &obj::LSym

let mutable runtime_not_initialized: &obj::LSym

// mark flags
export const WASM_IMPORT = 1 << 0

// This is a special wasm module name that when used as the module name
// in //go:wasmimport will cause the generated code to pass the stack pointer
// directly to the imported function. In other words, any function that
// uses the gojs module understands the internal Go WASM ABI directly.
export const GOJS_MODULE = "gojs"

function instinit(mutable ctxt: &obj::Link) {
    morestack = ctxt.lookup("runtime.morestack")
    morestack_no_ctxt = ctxt.lookup("runtime.morestack_noctxt")
    sigpanic = ctxt.lookup_abi("runtime.sigpanic", obj::ABI_INTERNAL)
    wasm_pc_f_loop_export = ctxt.lookup("wasm_pc_f_loop_export")
    runtime_not_initialized = ctxt.lookup("runtime.notInitialized")
}

function preprocess(mutable ctxt: &obj::Link, mutable s: &obj::LSym, newprog: obj::ProgAlloc) {
    let appendp = function(mutable p: &obj::Prog, as: obj::As, args: [obj::Addr]...) -> &obj::Prog {
        if p.as != obj::ANOP {
            let mutable p2 = obj::appendp(p, newprog)
            p2.pc = p.pc
            p = p2
        }
        p.as = as
        when args.length() is {
            0 => {
                p.from = obj::Addr {}
                p.to = obj::Addr {}
            }
            1 => {
                if unary_dst[as] {
                    p.from = obj::Addr {}
                    p.to = args[0]
                } else {
                    p.from = args[0]
                    p.to = obj::Addr {}
                }
            }
            2 => {
                p.from = args[0]
                p.to = args[1]
            }
            _ => {
                panic("bad args")
            }
        }
        return p
    }
    let mutable framesize = s.func().text.to.offset
    if framesize < 0 {
        panic("bad framesize")
    }
    s.func().args = assert_as<int32>(s.func().text.to.val)
    s.func().locals = framesize as int32
    if s.func().wasm_import != nil {
        gen_wasm_import_wrapper(s, appendp)
        framesize = 0
    } else if s.func().wasm_export != nil {
        gen_wasm_export_wrapper(s, appendp)
    }
    if framesize > 0 and s.func().wasm_export == nil {
        let mutable p = s.func().text
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, AI32_CONST, const_addr(framesize))
        p = appendp(p, AI32_SUB)
        p = appendp(p, A_SET, reg_addr(REG_SP))
        p.spadj = framesize as int32
    }
    let need_more_stack = framesize > 0 and not s.func().text.from.sym.attribute.no_split()
    let mutable p_morestack = s.func().text
    if need_more_stack and ctxt.flag_maymorestack != "" {
        let mutable p = p_morestack
        // Save REGCTXT on the stack.
        const TEMP_FRAME = 8
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, AI32_CONST, const_addr(TEMP_FRAME))
        p = appendp(p, AI32_SUB)
        p = appendp(p, A_SET, reg_addr(REG_SP))
        p.spadj = TEMP_FRAME
        let ctxtp = obj::Addr { type: obj::TYPE_MEM, reg: REG_SP, offset: 0 }
        p = appendp(p, AMOVD, reg_addr(REGCTXT), ctxtp)
        p = appendp(p, ACALLNORESUME, const_addr(0))
        let sym = ctxt.lookup_abi(ctxt.flag_maymorestack, s.attribute.abi())
        p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: sym }
        p = appendp(p, AMOVD, ctxtp, reg_addr(REGCTXT))
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, AI32_CONST, const_addr(TEMP_FRAME))
        p = appendp(p, AI32_ADD)
        p = appendp(p, A_SET, reg_addr(REG_SP))
        p.spadj = -TEMP_FRAME
        p_morestack = appendp(p, ARESUMEPOINT)
    }
    let mutable num_resume_points = 0
    let mutable explicit_block_depth = 0
    let mutable pc = 0 as int64
    let mutable table_idxs: [uint64] = nil
    let mutable table_pc = 0 as int64
    let mutable base = ctxt.pos_table.pos(s.func().text.pos).base()
    {
        let mutable p = s.func().text
        while p != nil {
            let prev_base = base
            base = ctxt.pos_table.pos(p.pos).base()
            when p.as is {
                A_BLOCK | A_LOOP | A_IF => {
                    explicit_block_depth += 1
                }
                A_END => {
                    if explicit_block_depth == 0 {
                        panic("End without block")
                    }
                    explicit_block_depth -= 1
                }
                ARESUMEPOINT => {
                    if explicit_block_depth != 0 {
                        panic("RESUME can only be used on toplevel")
                    }
                    p.as = A_END
                    while table_pc <= pc {
                        table_idxs = table_idxs.appending(num_resume_points as uint64)
                        table_pc += 1
                    }
                    num_resume_points += 1
                    pc += 1
                }
                obj::ACALL => {
                    if explicit_block_depth != 0 {
                        panic("CALL can only be used on toplevel, try CALLNORESUME instead")
                    }
                    appendp(p, ARESUMEPOINT)
                }
            }
            p.pc = pc
            if p.as == ACALLNORESUME or p.as == obj::ANOP or p.as == A_NOP or p.spadj != 0 or base != prev_base {
                pc += 1
                if p.to.sym == sigpanic {
                    pc += 1
                }
            }
            p = p.link
        }
    }
    table_idxs = table_idxs.appending(num_resume_points as uint64)
    s.size = pc + 1
    if pc >= 1 << 16 {
        ctxt.diag("function too big: %s exceeds 65536 blocks", s)
    }
    if need_more_stack {
        let mutable p = p_morestack
        if framesize <= abi::STACK_SMALL {
            p = appendp(p, A_GET, reg_addr(REG_SP))
            p = appendp(p, A_GET, reg_addr(REGG))
            p = appendp(p, AI32_WRAP_I64)
            p = appendp(p, AI32_LOAD, const_addr(2 * (ctxt.arch.arch.ptr_size as int64)))
            p = appendp(p, AI32_LE_U)
        } else {
            p = appendp(p, A_GET, reg_addr(REG_SP))
            p = appendp(p, A_GET, reg_addr(REGG))
            p = appendp(p, AI32_WRAP_I64)
            p = appendp(p, AI32_LOAD, const_addr(2 * (ctxt.arch.arch.ptr_size as int64)))
            p = appendp(p, AI32_CONST, const_addr(framesize - abi::STACK_SMALL))
            p = appendp(p, AI32_ADD)
            p = appendp(p, AI32_LE_U)
        }
        p = appendp(p, A_IF)
        p = appendp(p, obj::ACALL, const_addr(0))
        if s.func().text.from.sym.attribute.need_ctxt() {
            p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: morestack }
        } else {
            p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: morestack_no_ctxt }
        }
        p = appendp(p, A_END)
    }
    let mutable entry_point_loop_branches: [&obj::Prog] = nil
    let mutable unwind_exit_branches: [&obj::Prog] = nil
    let mutable current_depth = 0
    {
        let mutable p = s.func().text
        while p != nil {
            when p.as is {
                A_BLOCK | A_LOOP | A_IF => {
                    current_depth += 1
                }
                A_END => {
                    current_depth -= 1
                }
            }
            when p.as is {
                obj::AJMP => {
                    let jmp = *p
                    p.as = obj::ANOP
                    if jmp.to.type == obj::TYPE_BRANCH {
                        p = appendp(p, AI32_CONST, const_addr((assert_as<&obj::Prog>(jmp.to.val)).pc))
                        p = appendp(p, A_SET, reg_addr(REG_PC_B))
                        p = appendp(p, A_BR)
                        entry_point_loop_branches = entry_point_loop_branches.appending(p)
                        break
                    }
                    when jmp.to.type is {
                        obj::TYPE_MEM => {
                            if not not_use_pc_b[jmp.to.sym.name] {
                                p = appendp(p, AI32_CONST, const_addr(0))
                            }
                            p = appendp(p, A_CALL, jmp.to)
                        }
                        obj::TYPE_NONE => {
                            p = appendp(p, AI64_CONST, const_addr(16))
                            p = appendp(p, AI64_SHR_U)
                            p = appendp(p, AI32_WRAP_I64)
                            p = appendp(p, A_SET, reg_addr(REG_PC_B))
                            p = appendp(p, AI32_CONST, const_addr(0))
                            p = appendp(p, A_GET, reg_addr(REG_PC_B))
                            p = appendp(p, A_CALL_INDIRECT)
                        }
                        _ => {
                            panic("bad target for JMP")
                        }
                    }
                    p = appendp(p, A_RETURN)
                }
                obj::ACALL | ACALLNORESUME => {
                    let call = *p
                    p.as = obj::ANOP
                    let mutable pc_after_call = call.link.pc
                    if call.to.sym == sigpanic {
                        pc_after_call -= 1
                    }
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, AI32_CONST, const_addr(8))
                    p = appendp(p, AI32_SUB)
                    p = appendp(p, A_SET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, AI64_CONST, obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_EXTERN, sym: s, offset: pc_after_call })
                    p = appendp(p, AI64_STORE, const_addr(0))
                    when call.to.type is {
                        obj::TYPE_MEM => {
                            if not not_use_pc_b[call.to.sym.name] {
                                p = appendp(p, AI32_CONST, const_addr(0))
                            }
                            p = appendp(p, A_CALL, call.to)
                        }
                        obj::TYPE_NONE => {
                            p = appendp(p, AI64_CONST, const_addr(16))
                            p = appendp(p, AI64_SHR_U)
                            p = appendp(p, AI32_WRAP_I64)
                            p = appendp(p, A_SET, reg_addr(REG_PC_B))
                            p = appendp(p, AI32_CONST, const_addr(0))
                            p = appendp(p, A_GET, reg_addr(REG_PC_B))
                            p = appendp(p, A_CALL_INDIRECT)
                        }
                        _ => {
                            panic("bad target for CALL")
                        }
                    }
                    if call.as == ACALLNORESUME and call.to.sym != sigpanic {
                        p = appendp(p, A_IF)
                        p = appendp(p, obj::AUNDEF)
                        p = appendp(p, A_END)
                    } else {
                        p = appendp(p, A_BR_IF)
                        unwind_exit_branches = unwind_exit_branches.appending(p)
                    }
                }
                obj::ARET | ARETUNWIND => {
                    let ret = *p
                    p.as = obj::ANOP
                    if framesize > 0 {
                        p = appendp(p, A_GET, reg_addr(REG_SP))
                        p = appendp(p, AI32_CONST, const_addr(framesize))
                        p = appendp(p, AI32_ADD)
                        p = appendp(p, A_SET, reg_addr(REG_SP))
                    }
                    if ret.to.type == obj::TYPE_MEM {
                        p = appendp(p, AI32_CONST, const_addr(0))
                        p = appendp(p, A_CALL, ret.to)
                        p = appendp(p, A_RETURN)
                        break
                    }
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, AI32_CONST, const_addr(8))
                    p = appendp(p, AI32_ADD)
                    p = appendp(p, A_SET, reg_addr(REG_SP))
                    if ret.as == ARETUNWIND {
                        p = appendp(p, AI32_CONST, const_addr(1))
                        p = appendp(p, A_RETURN)
                        break
                    }
                    p = appendp(p, AI32_CONST, const_addr(0))
                    p = appendp(p, A_RETURN)
                }
            }
            p = p.link
        }
    }
    {
        let mutable p_iter_0 = s.func().text
        while p_iter_0 != nil {
            let mutable p = p_iter_0
            when p.from.name is {
                obj::NAME_AUTO => {
                    p.from.offset += framesize
                }
                obj::NAME_PARAM => {
                    p.from.reg = REG_SP
                    p.from.offset += framesize + 8
                }
            }
            when p.to.name is {
                obj::NAME_AUTO => {
                    p.to.offset += framesize
                }
                obj::NAME_PARAM => {
                    p.to.reg = REG_SP
                    p.to.offset += framesize + 8
                }
            }
            when p.as is {
                A_GET => {
                    if p.from.type == obj::TYPE_ADDR {
                        let get = *p
                        p.as = obj::ANOP
                        when get.from.name is {
                            obj::NAME_EXTERN => {
                                p = appendp(p, AI64_CONST, get.from)
                            }
                            obj::NAME_AUTO | obj::NAME_PARAM => {
                                p = appendp(p, A_GET, reg_addr(get.from.reg))
                                if get.from.reg == REG_SP {
                                    p = appendp(p, AI64_EXTEND_I32_U)
                                }
                                if get.from.offset != 0 {
                                    p = appendp(p, AI64_CONST, const_addr(get.from.offset))
                                    p = appendp(p, AI64_ADD)
                                }
                            }
                            _ => {
                                panic("bad Get: invalid name")
                            }
                        }
                    }
                }
                AI32_LOAD | AI64_LOAD | AF32_LOAD | AF64_LOAD | AI32_LOAD8_S | AI32_LOAD8_U | AI32_LOAD16_S | AI32_LOAD16_U | AI64_LOAD8_S | AI64_LOAD8_U | AI64_LOAD16_S | AI64_LOAD16_U | AI64_LOAD32_S | AI64_LOAD32_U | AV128_LOAD => {
                    if p.from.type == obj::TYPE_MEM {
                        let as = p.as
                        let from = p.from
                        p.as = A_GET
                        p.from = reg_addr(from.reg)
                        if from.reg != REG_SP {
                            p = appendp(p, AI32_WRAP_I64)
                        }
                        p = appendp(p, as, const_addr(from.offset))
                    }
                }
                AMOVB | AMOVH | AMOVW | AMOVD => {
                    let mov = *p
                    p.as = obj::ANOP
                    let mutable load_as: obj::As = 0
                    let mutable store_as: obj::As = 0
                    when mov.as is {
                        AMOVB => {
                            load_as = AI64_LOAD8_U
                            store_as = AI64_STORE8
                        }
                        AMOVH => {
                            load_as = AI64_LOAD16_U
                            store_as = AI64_STORE16
                        }
                        AMOVW => {
                            load_as = AI64_LOAD32_U
                            store_as = AI64_STORE32
                        }
                        AMOVD => {
                            load_as = AI64_LOAD
                            store_as = AI64_STORE
                        }
                    }
                    let append_value = function() {
                        when mov.from.type is {
                            obj::TYPE_CONST => {
                                p = appendp(p, AI64_CONST, const_addr(mov.from.offset))
                            }
                            obj::TYPE_ADDR => {
                                when mov.from.name is {
                                    obj::NAME_NONE | obj::NAME_PARAM | obj::NAME_AUTO => {
                                        p = appendp(p, A_GET, reg_addr(mov.from.reg))
                                        if mov.from.reg == REG_SP {
                                            p = appendp(p, AI64_EXTEND_I32_U)
                                        }
                                        p = appendp(p, AI64_CONST, const_addr(mov.from.offset))
                                        p = appendp(p, AI64_ADD)
                                    }
                                    obj::NAME_EXTERN => {
                                        p = appendp(p, AI64_CONST, mov.from)
                                    }
                                    _ => {
                                        panic("bad name for MOV")
                                    }
                                }
                            }
                            obj::TYPE_REG => {
                                p = appendp(p, A_GET, mov.from)
                                if mov.from.reg == REG_SP {
                                    p = appendp(p, AI64_EXTEND_I32_U)
                                }
                            }
                            obj::TYPE_MEM => {
                                p = appendp(p, A_GET, reg_addr(mov.from.reg))
                                if mov.from.reg != REG_SP {
                                    p = appendp(p, AI32_WRAP_I64)
                                }
                                p = appendp(p, load_as, const_addr(mov.from.offset))
                            }
                            _ => {
                                panic("bad MOV type")
                            }
                        }
                    }
                    when mov.to.type is {
                        obj::TYPE_REG => {
                            append_value()
                            if mov.to.reg == REG_SP {
                                p = appendp(p, AI32_WRAP_I64)
                            }
                            p = appendp(p, A_SET, mov.to)
                        }
                        obj::TYPE_MEM => {
                            when mov.to.name is {
                                obj::NAME_NONE | obj::NAME_PARAM => {
                                    p = appendp(p, A_GET, reg_addr(mov.to.reg))
                                    if mov.to.reg != REG_SP {
                                        p = appendp(p, AI32_WRAP_I64)
                                    }
                                }
                                obj::NAME_EXTERN => {
                                    p = appendp(p, AI32_CONST, obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_EXTERN, sym: mov.to.sym })
                                }
                                _ => {
                                    panic("bad MOV name")
                                }
                            }
                            append_value()
                            p = appendp(p, store_as, const_addr(mov.to.offset))
                        }
                        _ => {
                            panic("bad MOV type")
                        }
                    }
                }
            }
            p_iter_0 = p
            p_iter_0 = p_iter_0.link
        }
    }
    {
        let mutable p = s.func().text
        if unwind_exit_branches.length() > 0 {
            p = appendp(p, A_BLOCK)
            for b in unwind_exit_branches {
                b.to = obj::Addr { type: obj::TYPE_BRANCH, val: p }
            }
        }
        if entry_point_loop_branches.length() > 0 {
            p = appendp(p, A_LOOP)
            for b in entry_point_loop_branches {
                b.to = obj::Addr { type: obj::TYPE_BRANCH, val: p }
            }
        }
        if num_resume_points > 0 {
            {
                let mutable i = 0
                while i < num_resume_points + 1 {
                    p = appendp(p, A_BLOCK)
                    i += 1
                }
            }
            p = appendp(p, A_GET, reg_addr(REG_PC_B))
            p = appendp(p, A_BR_TABLE, obj::Addr { val: table_idxs })
            p = appendp(p, A_END)
        }
        while p.link != nil {
            p = p.link
        }
        if entry_point_loop_branches.length() > 0 {
            p = appendp(p, A_END)
        }
        p = appendp(p, obj::AUNDEF)
        if unwind_exit_branches.length() > 0 {
            p = appendp(p, A_END)
            p = appendp(p, AI32_CONST, const_addr(1))
        }
    }
    current_depth = 0
    let mutable block_depths = ({&obj::Prog: integer})::new()
    {
        let mutable p = s.func().text
        while p != nil {
            when p.as is {
                A_BLOCK | A_LOOP | A_IF => {
                    current_depth += 1
                    block_depths[p] = current_depth
                }
                A_END => {
                    current_depth -= 1
                }
            }
            when p.as is {
                A_BR | A_BR_IF => {
                    if p.to.type == obj::TYPE_BRANCH {
                        let (block_depth, ok) = block_depths[assert_as<&obj::Prog>(p.to.val)]
                        if not ok {
                            panic("label not at block")
                        }
                        p.to = const_addr((current_depth - block_depth) as int64)
                    }
                }
            }
            p = p.link
        }
    }
}

// Generate function body for wasmimport wrapper function.
function gen_wasm_import_wrapper(mutable s: &obj::LSym, appendp: (&obj::Prog, obj::As, [obj::Addr]...) -> &obj::Prog) {
    let mutable wi = s.func().wasm_import
    wi.create_aux_sym()
    let mutable p = s.func().text
    if p.link != nil {
        panic("wrapper functions for WASM imports should not have a body")
    }
    let to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: s }
    if wi.module == GOJS_MODULE {
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, A_CALL, to)
        p.mark = WASM_IMPORT
    } else {
        if wi.wasm_func_type.results.length() > 1 {
            panic("invalid results type")
        }
        for f in wi.wasm_func_type.params {
            p = appendp(p, A_GET, reg_addr(REG_SP))
            let load_offset = f.offset + 8
            when f.type is {
                obj::WASM_I32 => {
                    p = appendp(p, AI32_LOAD, const_addr(load_offset))
                }
                obj::WASM_I64 => {
                    p = appendp(p, AI64_LOAD, const_addr(load_offset))
                }
                obj::WASM_F32 => {
                    p = appendp(p, AF32_LOAD, const_addr(load_offset))
                }
                obj::WASM_F64 => {
                    p = appendp(p, AF64_LOAD, const_addr(load_offset))
                }
                obj::WASM_V128 => {
                    p = appendp(p, AV128_LOAD, const_addr(load_offset))
                }
                obj::WASM_PTR => {
                    p = appendp(p, AI32_LOAD, const_addr(load_offset))
                }
                obj::WASM_BOOL => {
                    p = appendp(p, AI32_LOAD8_U, const_addr(load_offset))
                }
                _ => {
                    panic("bad param type")
                }
            }
        }
        p = appendp(p, A_CALL, to)
        p.mark = WASM_IMPORT
        if wi.wasm_func_type.results.length() == 1 {
            let f = wi.wasm_func_type.results[0]
            let store_offset = f.offset + 8
            when f.type is {
                obj::WASM_I32 => {
                    p = appendp(p, AI64_EXTEND_I32_U)
                    p = appendp(p, A_SET, reg_addr(REG_R0))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_R0))
                    p = appendp(p, AI64_STORE32, const_addr(store_offset))
                }
                obj::WASM_I64 => {
                    p = appendp(p, A_SET, reg_addr(REG_R0))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_R0))
                    p = appendp(p, AI64_STORE, const_addr(store_offset))
                }
                obj::WASM_F32 => {
                    p = appendp(p, A_SET, reg_addr(REG_F0))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_F0))
                    p = appendp(p, AF32_STORE, const_addr(store_offset))
                }
                obj::WASM_F64 => {
                    p = appendp(p, A_SET, reg_addr(REG_F16))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_F16))
                    p = appendp(p, AF64_STORE, const_addr(store_offset))
                }
                obj::WASM_V128 => {
                    p = appendp(p, A_SET, reg_addr(REG_V0))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_V0))
                    p = appendp(p, AV128_STORE, const_addr(store_offset))
                }
                obj::WASM_PTR => {
                    p = appendp(p, AI64_EXTEND_I32_U)
                    p = appendp(p, A_SET, reg_addr(REG_R0))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_R0))
                    p = appendp(p, AI64_STORE, const_addr(store_offset))
                }
                obj::WASM_BOOL => {
                    p = appendp(p, AI64_EXTEND_I32_U)
                    p = appendp(p, A_SET, reg_addr(REG_R0))
                    p = appendp(p, A_GET, reg_addr(REG_SP))
                    p = appendp(p, A_GET, reg_addr(REG_R0))
                    p = appendp(p, AI64_STORE8, const_addr(store_offset))
                }
                _ => {
                    panic("bad result type")
                }
            }
        }
    }
    p = appendp(p, obj::ARET)
}

// Generate function body for wasmexport wrapper function.
function gen_wasm_export_wrapper(mutable s: &obj::LSym, appendp: (&obj::Prog, obj::As, [obj::Addr]...) -> &obj::Prog) {
    let mutable we = s.func().wasm_export
    we.create_aux_sym()
    let mutable p = s.func().text
    let framesize = p.to.offset
    while p.link != nil and p.link.as == obj::AFUNCDATA {
        p = p.link
    }
    if p.link != nil {
        panic("wrapper functions for WASM export should not have a body")
    }
    p = appendp(p, A_GET, reg_addr(REG_SP))
    p = appendp(p, AI32_EQZ)
    p = appendp(p, A_IF)
    p = appendp(p, A_CALL, obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: runtime_not_initialized })
    p = appendp(p, A_END)
    if framesize > 0 {
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, AI32_CONST, const_addr(framesize))
        p = appendp(p, AI32_SUB)
        p = appendp(p, A_SET, reg_addr(REG_SP))
        p.spadj = framesize as int32
    }
    for (i, f) in we.wasm_func_type.params {
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, A_GET, reg_addr(REG_R0 + (i as int16)))
        when f.type is {
            obj::WASM_I32 => {
                p = appendp(p, AI32_STORE, const_addr(f.offset))
            }
            obj::WASM_I64 => {
                p = appendp(p, AI64_STORE, const_addr(f.offset))
            }
            obj::WASM_F32 => {
                p = appendp(p, AF32_STORE, const_addr(f.offset))
            }
            obj::WASM_F64 => {
                p = appendp(p, AF64_STORE, const_addr(f.offset))
            }
            obj::WASM_V128 => {
                p = appendp(p, AV128_STORE, const_addr(f.offset))
            }
            obj::WASM_PTR => {
                p = appendp(p, AI64_EXTEND_I32_U)
                p = appendp(p, AI64_STORE, const_addr(f.offset))
            }
            obj::WASM_BOOL => {
                p = appendp(p, AI32_STORE8, const_addr(f.offset))
            }
            _ => {
                panic("bad param type")
            }
        }
    }
    p = appendp(p, A_GET, reg_addr(REG_SP))
    p = appendp(p, AI32_CONST, const_addr(8))
    p = appendp(p, AI32_SUB)
    p = appendp(p, A_SET, reg_addr(REG_SP))
    p = appendp(p, A_GET, reg_addr(REG_SP))
    let mutable ret_addr = obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_EXTERN, sym: s, offset: 1 }
    if framesize == 0 {
        ret_addr.offset = 0
    }
    p = appendp(p, AI64_CONST, ret_addr)
    p = appendp(p, AI64_STORE, const_addr(0))
    p = appendp(p, AI32_CONST, const_addr(0))
    p = appendp(p, A_CALL, obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: we.wrapped_sym })
    p = appendp(p, A_IF)
    p = appendp(p, AI64_CONST, ret_addr)
    p = appendp(p, AI64_CONST, const_addr(16))
    p = appendp(p, AI64_SHR_U)
    p = appendp(p, AI32_WRAP_I64)
    p = appendp(p, A_CALL, obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: wasm_pc_f_loop_export })
    p = appendp(p, A_END)
    if we.wasm_func_type.results.length() > 1 {
        panic("invalid results type")
    } else if we.wasm_func_type.results.length() == 1 {
        p = appendp(p, A_GET, reg_addr(REG_SP))
        let f = we.wasm_func_type.results[0]
        when f.type is {
            obj::WASM_I32 => {
                p = appendp(p, AI32_LOAD, const_addr(f.offset))
            }
            obj::WASM_I64 => {
                p = appendp(p, AI64_LOAD, const_addr(f.offset))
            }
            obj::WASM_F32 => {
                p = appendp(p, AF32_LOAD, const_addr(f.offset))
            }
            obj::WASM_F64 => {
                p = appendp(p, AF64_LOAD, const_addr(f.offset))
            }
            obj::WASM_V128 => {
                p = appendp(p, AV128_LOAD, const_addr(f.offset))
            }
            obj::WASM_PTR => {
                p = appendp(p, AI32_LOAD, const_addr(f.offset))
            }
            obj::WASM_BOOL => {
                p = appendp(p, AI32_LOAD8_U, const_addr(f.offset))
            }
            _ => {
                panic("bad result type")
            }
        }
    }
    if framesize > 0 {
        p = appendp(p, A_GET, reg_addr(REG_SP))
        p = appendp(p, AI32_CONST, const_addr(framesize))
        p = appendp(p, AI32_ADD)
        p = appendp(p, A_SET, reg_addr(REG_SP))
    }
    p = appendp(p, A_RETURN)
}

function const_addr(value: int64) -> obj::Addr {
    return obj::Addr { type: obj::TYPE_CONST, offset: value }
}

function reg_addr(reg: int16) -> obj::Addr {
    return obj::Addr { type: obj::TYPE_REG, reg: reg }
}

// Most of the Go functions has a single parameter (PC_B) in
// Wasm ABI. This is a list of exceptions.
let not_use_pc_b: {string: boolean} = {
    "_rt0_wasm_js": true,
    "_rt0_wasm_wasip1": true,
    "_rt0_wasm_wasip1_lib": true,
    "wasm_export_run": true,
    "wasm_export_resume": true,
    "wasm_export_getsp": true,
    "wasm_pc_f_loop": true,
    "wasm_pc_f_loop_export": true,
    "gcWriteBarrier": true,
    "runtime.gcWriteBarrier1": true,
    "runtime.gcWriteBarrier2": true,
    "runtime.gcWriteBarrier3": true,
    "runtime.gcWriteBarrier4": true,
    "runtime.gcWriteBarrier5": true,
    "runtime.gcWriteBarrier6": true,
    "runtime.gcWriteBarrier7": true,
    "runtime.gcWriteBarrier8": true,
    "runtime.notInitialized": true,
    "runtime.wasmDiv": true,
    "runtime.wasmTruncS": true,
    "runtime.wasmTruncU": true,
    "cmpbody": true,
    "memeqbody": true,
    "memcmp": true,
    "memchr": true,
}

function assemble(mutable ctxt: &obj::Link, mutable s: &obj::LSym, newprog: obj::ProgAlloc) {
    struct RegVar {
        global: boolean,
        index: uint64,
    }
    struct VarDecl {
        count: uint64,
        typ: ValueType,
    }
    let mutable has_local_sp = false
    let mutable reg_vars = ([&RegVar; MAXREG - MINREG]) { &RegVar { global: true, index: 0 }, &RegVar { global: true, index: 1 }, &RegVar { global: true, index: 2 }, &RegVar { global: true, index: 3 }, &RegVar { global: true, index: 4 }, &RegVar { global: true, index: 5 }, &RegVar { global: true, index: 6 }, &RegVar { global: true, index: 7 }, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil }
    let mutable var_decls: [&VarDecl] = nil
    let use_assembly_reg_map = function() {
        {
            let mutable i = 0 as int16
            while i < 16 {
                reg_vars[REG_R0 + i - MINREG] = &RegVar { global: false, index: i as uint64 }
                i += 1
            }
        }
    }
    when s.name is {
        "_rt0_wasm_js" | "_rt0_wasm_wasip1" | "_rt0_wasm_wasip1_lib" | "wasm_export_run" | "wasm_export_resume" | "wasm_export_getsp" | "wasm_pc_f_loop" | "runtime.wasmDiv" | "runtime.wasmTruncS" | "runtime.wasmTruncU" | "memeqbody" => {
            var_decls = ([&VarDecl])::with_length(0)
            use_assembly_reg_map()
        }
        "wasm_pc_f_loop_export" => {
            var_decls = [&VarDecl { count: 2, typ: I32 }]
            use_assembly_reg_map()
        }
        "memchr" | "memcmp" => {
            var_decls = [&VarDecl { count: 2, typ: I32 }]
            use_assembly_reg_map()
        }
        "cmpbody" => {
            var_decls = [&VarDecl { count: 2, typ: I64 }]
            use_assembly_reg_map()
        }
        "gcWriteBarrier" => {
            var_decls = [&VarDecl { count: 5, typ: I64 }]
            use_assembly_reg_map()
        }
        "runtime.gcWriteBarrier1" | "runtime.gcWriteBarrier2" | "runtime.gcWriteBarrier3" | "runtime.gcWriteBarrier4" | "runtime.gcWriteBarrier5" | "runtime.gcWriteBarrier6" | "runtime.gcWriteBarrier7" | "runtime.gcWriteBarrier8" | "runtime.notInitialized" => {
            use_assembly_reg_map()
        }
        _ => {
            if s.func().wasm_export != nil {
                use_assembly_reg_map()
                break
            }
            reg_vars[REG_PC_B - MINREG] = &RegVar { global: false, index: 0 }
            has_local_sp = true
            let mutable reg_used: [boolean; MAXREG - MINREG] = ([boolean; 73])::zero()
            {
                let mutable p = s.func().text
                while p != nil {
                    if p.from.reg != 0 {
                        reg_used[p.from.reg - MINREG] = true
                    }
                    if p.to.reg != 0 {
                        reg_used[p.to.reg - MINREG] = true
                    }
                    p = p.link
                }
            }
            let mutable regs: [int16] = [REG_SP]
            {
                let mutable reg = REG_R0 as int16
                while reg <= REG_V15 {
                    if reg_used[reg - MINREG] {
                        regs = regs.appending(reg)
                    }
                    reg += 1
                }
            }
            let mutable last_decl: &VarDecl = nil
            for (i, reg) in regs {
                let t = reg_type(reg)
                if last_decl == nil or last_decl.typ != t {
                    last_decl = &VarDecl { count: 0, typ: t }
                    var_decls = var_decls.appending(last_decl)
                }
                last_decl.count += 1
                if reg != REG_SP {
                    reg_vars[reg - MINREG] = &RegVar { global: false, index: 1 + (i as uint64) }
                }
            }
        }
    }
    let mutable w = &bytes::Buffer {}
    write_uleb128(w, var_decls.length() as uint64)
    for decl in var_decls {
        write_uleb128(w, decl.count)
        w.write_byte(decl.typ as byte)
    }
    if has_local_sp {
        update_local_sp(w)
    }
    {
        let mutable p = s.func().text
        while p != nil {
            when p.as is {
                A_GET => {
                    if p.from.type != obj::TYPE_REG {
                        panic("bad Get: argument is not a register")
                    }
                    let reg = p.from.reg
                    let v = reg_vars[reg - MINREG]
                    if v == nil {
                        panic("bad Get: invalid register")
                    }
                    if reg == REG_SP and has_local_sp {
                        write_opcode(w, A_LOCAL_GET)
                        write_uleb128(w, 1)
                        p = p.link
                        continue
                    }
                    if v.global {
                        write_opcode(w, A_GLOBAL_GET)
                    } else {
                        write_opcode(w, A_LOCAL_GET)
                    }
                    write_uleb128(w, v.index)
                    p = p.link
                    continue
                }
                A_SET => {
                    if p.to.type != obj::TYPE_REG {
                        panic("bad Set: argument is not a register")
                    }
                    let reg = p.to.reg
                    let v = reg_vars[reg - MINREG]
                    if v == nil {
                        panic("bad Set: invalid register")
                    }
                    if reg == REG_SP and has_local_sp {
                        write_opcode(w, A_LOCAL_TEE)
                        write_uleb128(w, 1)
                    }
                    if v.global {
                        write_opcode(w, A_GLOBAL_SET)
                    } else {
                        if p.link.as == A_GET and p.link.from.reg == reg {
                            write_opcode(w, A_LOCAL_TEE)
                            p = p.link
                        } else {
                            write_opcode(w, A_LOCAL_SET)
                        }
                    }
                    write_uleb128(w, v.index)
                    p = p.link
                    continue
                }
                A_TEE => {
                    if p.to.type != obj::TYPE_REG {
                        panic("bad Tee: argument is not a register")
                    }
                    let reg = p.to.reg
                    let v = reg_vars[reg - MINREG]
                    if v == nil {
                        panic("bad Tee: invalid register")
                    }
                    write_opcode(w, A_LOCAL_TEE)
                    write_uleb128(w, v.index)
                    p = p.link
                    continue
                }
                A_NOT => {
                    write_opcode(w, AI32_EQZ)
                    p = p.link
                    continue
                }
                obj::AUNDEF => {
                    write_opcode(w, A_UNREACHABLE)
                    p = p.link
                    continue
                }
                obj::ANOP | obj::ATEXT | obj::AFUNCDATA | obj::APCDATA => {
                    p = p.link
                    continue
                }
                AV128_CONST => {
                    write_opcode(w, AV128_CONST)
                    write_le64(w, p.from.offset)
                    write_le64(w, p.to.offset)
                    p = p.link
                    continue
                }
            }
            write_opcode(w, p.as)
            when p.as is {
                A_BLOCK | A_LOOP | A_IF => {
                    if p.from.offset != 0 {
                        w.write_byte(0x80 - (p.from.offset as byte))
                        p = p.link
                        continue
                    }
                    w.write_byte(0x40)
                }
                A_BR | A_BR_IF => {
                    if p.to.type != obj::TYPE_CONST {
                        panic("bad Br/BrIf")
                    }
                    write_uleb128(w, p.to.offset as uint64)
                }
                A_BR_TABLE => {
                    let idxs = assert_as<[uint64]>(p.to.val)
                    write_uleb128(w, (idxs.length() - 1) as uint64)
                    for idx in idxs {
                        write_uleb128(w, idx)
                    }
                }
                A_CALL => {
                    when p.to.type is {
                        obj::TYPE_CONST => {
                            write_uleb128(w, p.to.offset as uint64)
                        }
                        obj::TYPE_MEM => {
                            if p.to.name != obj::NAME_EXTERN and p.to.name != obj::NAME_STATIC {
                                fmt::println(p.to)
                                panic("bad name for Call")
                            }
                            let mutable typ = objabi::R_CALL
                            if p.mark & WASM_IMPORT != 0 {
                                typ = objabi::R_WASMIMPORT
                            }
                            s.add_rel(ctxt, obj::Reloc { type: typ, off: w.len() as int32, siz: 1, sym: p.to.sym })
                            if has_local_sp {
                                update_local_sp(w)
                            }
                        }
                        _ => {
                            panic("bad type for Call")
                        }
                    }
                }
                AI8X16_EXTRACT_LANE_S | AI8X16_EXTRACT_LANE_U | AI8X16_REPLACE_LANE | AI16X8_EXTRACT_LANE_S | AI16X8_EXTRACT_LANE_U | AI16X8_REPLACE_LANE | AI32X4_EXTRACT_LANE | AI32X4_REPLACE_LANE | AI64X2_EXTRACT_LANE | AI64X2_REPLACE_LANE | AF32X4_EXTRACT_LANE | AF32X4_REPLACE_LANE | AF64X2_EXTRACT_LANE | AF64X2_REPLACE_LANE => {
                    write_uleb128(w, p.to.offset as uint64)
                }
                A_CALL_INDIRECT => {
                    write_uleb128(w, p.to.offset as uint64)
                    w.write_byte(0x00)
                    if has_local_sp {
                        update_local_sp(w)
                    }
                }
                AI32_CONST | AI64_CONST => {
                    if p.from.name == obj::NAME_EXTERN {
                        s.add_rel(ctxt, obj::Reloc { type: objabi::R_ADDR, off: w.len() as int32, siz: 1, sym: p.from.sym, add: p.from.offset })
                        break
                    }
                    write_sleb128(w, p.from.offset)
                }
                AF32_CONST => {
                    let b = ([byte])::with_length(4)
                    binary::little_endian.put_uint32(b, math::float32bits(assert_as<float>(p.from.val) as float32))
                    w.write(b)
                }
                AF64_CONST => {
                    let b = ([byte])::with_length(8)
                    binary::little_endian.put_uint64(b, math::float64bits(assert_as<float>(p.from.val)))
                    w.write(b)
                }
                AI32_LOAD | AI64_LOAD | AF32_LOAD | AF64_LOAD | AI32_LOAD8_S | AI32_LOAD8_U | AI32_LOAD16_S | AI32_LOAD16_U | AI64_LOAD8_S | AI64_LOAD8_U | AI64_LOAD16_S | AI64_LOAD16_U | AI64_LOAD32_S | AI64_LOAD32_U | AV128_LOAD => {
                    if p.from.offset < 0 {
                        panic("negative offset for *Load")
                    }
                    if p.from.type != obj::TYPE_CONST {
                        panic(fmt::errorf("bad type for *Load, wanted TYPE_CONST, got %v", p.from.type))
                    }
                    if p.from.offset > math::MAX_UINT32 {
                        ctxt.diag("bad offset in %v", p)
                    }
                    write_uleb128(w, align(p.as))
                    write_uleb128(w, p.from.offset as uint64)
                }
                AI32_STORE | AI64_STORE | AF32_STORE | AF64_STORE | AI32_STORE8 | AI32_STORE16 | AI64_STORE8 | AI64_STORE16 | AI64_STORE32 | AV128_STORE => {
                    if p.to.offset < 0 {
                        panic("negative offset")
                    }
                    if p.to.offset > math::MAX_UINT32 {
                        ctxt.diag("bad offset in %v", p)
                    }
                    write_uleb128(w, align(p.as))
                    write_uleb128(w, p.to.offset as uint64)
                }
                A_CURRENT_MEMORY | A_GROW_MEMORY | A_MEMORY_FILL => {
                    w.write_byte(0x00)
                }
                A_MEMORY_COPY => {
                    w.write_byte(0x00)
                    w.write_byte(0x00)
                }
            }
            p = p.link
        }
    }
    w.write_byte(0x0b)
    s.p = w.bytes()
}

function update_local_sp(w: &bytes::Buffer) {
    write_opcode(w, A_GLOBAL_GET)
    write_uleb128(w, 0)
    write_opcode(w, A_LOCAL_SET)
    write_uleb128(w, 1)
}

function write_opcode(mutable w: &bytes::Buffer, as: obj::As) {
    when {
        as < A_UNREACHABLE => {
            panic(fmt::sprintf("unexpected assembler op: %s", as))
        }
        as < A_END => {
            w.write_byte((as - A_UNREACHABLE + 0x00) as byte)
        }
        as < A_DROP => {
            w.write_byte((as - A_END + 0x0B) as byte)
        }
        as < A_LOCAL_GET => {
            w.write_byte((as - A_DROP + 0x1A) as byte)
        }
        as < AI32_LOAD => {
            w.write_byte((as - A_LOCAL_GET + 0x20) as byte)
        }
        as < AI32_TRUNC_SAT_F32_S => {
            w.write_byte((as - AI32_LOAD + 0x28) as byte)
        }
        as < AV128_LOAD => {
            w.write_byte(0xFC)
            w.write_byte((as - AI32_TRUNC_SAT_F32_S + 0x00) as byte)
        }
        as < AI16X8_ABS => {
            w.write_byte(0xFD)
            write_uleb128(w, (as - AV128_LOAD + 0x00) as uint64)
        }
        as < AI8X16_RELAXED_SWIZZLE => {
            w.write_byte(0xFD)
            write_uleb128(w, (as - AI16X8_ABS + 0x80) as uint64)
            w.write_byte(0x01)
        }
        as <= AI32X4_RELAXED_DOT_I8X16_I7X16_ADD_S => {
            w.write_byte(0xFD)
            write_uleb128(w, (as - AI8X16_RELAXED_SWIZZLE + 0x80) as uint64)
            w.write_byte(0x02)
        }
        _ => {
            panic(fmt::sprintf("unexpected assembler op: %s", as))
        }
    }
}

type ValueType = byte

const I32: ValueType = 0x7F

const I64: ValueType = 0x7E

const F32: ValueType = 0x7D

const F64: ValueType = 0x7C

const V128: ValueType = 0x7b

function reg_type(reg: int16) -> ValueType {
    when {
        reg == REG_SP => {
            return I32
        }
        reg >= REG_R0 and reg <= REG_R15 => {
            return I64
        }
        reg >= REG_F0 and reg <= REG_F15 => {
            return F32
        }
        reg >= REG_F16 and reg <= REG_F31 => {
            return F64
        }
        reg >= REG_V0 and reg <= REG_V15 => {
            return V128
        }
        _ => {
            panic("invalid register")
        }
    }
}

function align(as: obj::As) -> uint64 {
    when as is {
        AI32_LOAD8_S | AI32_LOAD8_U | AI64_LOAD8_S | AI64_LOAD8_U | AI32_STORE8 | AI64_STORE8 => {
            return 0
        }
        AI32_LOAD16_S | AI32_LOAD16_U | AI64_LOAD16_S | AI64_LOAD16_U | AI32_STORE16 | AI64_STORE16 => {
            return 1
        }
        AI32_LOAD | AF32_LOAD | AI64_LOAD32_S | AI64_LOAD32_U | AI32_STORE | AF32_STORE | AI64_STORE32 => {
            return 2
        }
        AI64_LOAD | AF64_LOAD | AI64_STORE | AF64_STORE => {
            return 3
        }
        AV128_LOAD | AV128_STORE => {
            return 0
        }
        _ => {
            panic("align: bad op")
        }
    }
}

function write_uleb128(w: io::ByteWriter, mutable v: uint64) {
    if v < 128 {
        w.write_byte(v as uint8)
        return
    }
    let mutable more = true
    while more {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        more = v != 0
        if more {
            c |= 0x80
        }
        w.write_byte(c)
    }
}

function write_sleb128(w: io::ByteWriter, mutable v: int64) {
    let mutable more = true
    while more {
        let mutable c = (v & 0x7f) as uint8
        let s = (v & 0x40) as uint8
        v >>= 7
        more = not ((v == 0 and s == 0) or (v == -1 and s != 0))
        if more {
            c |= 0x80
        }
        w.write_byte(c)
    }
}

function write_le64(w: io::ByteWriter, mutable v: int64) {
    {
        let mutable i = 0
        while i < 8 {
            w.write_byte((v & 0xff) as uint8)
            v >>= 8
            i += 1
        }
    }
}
