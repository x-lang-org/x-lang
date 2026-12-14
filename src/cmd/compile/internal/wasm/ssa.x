// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/wasm/ssa.go
module wasm

import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.logopt
import cmd.compile.internal.objw
import cmd.compile.internal.ssa
import cmd.compile.internal.ssagen
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.obj.wasm

export function init(mutable arch: &ssagen::ArchInfo) {
    arch.link_arch = &wasm::linkwasm
    arch.regsp = wasm::REG_SP
    arch.maxwidth = 1 << 50
    arch.zero_range = zero_range
    arch.ginsnop = ginsnop
    arch.ssa_mark_moves = ssa_mark_moves
    arch.ssa_gen_value = ssa_gen_value
    arch.ssa_gen_block = ssa_gen_block
}

function zero_range(mutable pp: &objw::Progs, mutable p: &obj::Prog, off: int64, cnt: int64, state: &uint32) -> &obj::Prog {
    if cnt == 0 {
        return p
    }
    if cnt % 8 != 0 {
        base::fatalf("zerorange count not a multiple of widthptr %d", cnt)
    }
    {
        let mutable i = 0 as int64
        while i < cnt {
            p = pp.append(p, wasm::A_GET, obj::TYPE_REG, wasm::REG_SP, 0, 0, 0, 0)
            p = pp.append(p, wasm::AI64_CONST, obj::TYPE_CONST, 0, 0, 0, 0, 0)
            p = pp.append(p, wasm::AI64_STORE, 0, 0, 0, obj::TYPE_CONST, 0, off + i)
            i += 8
        }
    }
    return p
}

function ginsnop(mutable pp: &objw::Progs) -> &obj::Prog {
    return pp.prog(wasm::A_NOP)
}

function ssa_mark_moves(s: &ssagen::State, b: &ssa::Block) {
}

function ssa_gen_block(mutable s: &ssagen::State, b: &ssa::Block, next: &ssa::Block) {
    when b.kind is {
        ssa::BLOCK_PLAIN | ssa::BLOCK_DEFER => {
            if next != b.succs[0].block() {
                s.br(obj::AJMP, b.succs[0].block())
            }
        }
        ssa::BLOCK_IF => {
            when next is {
                b.succs[0].block() => {
                    get_value32(s, b.controls[0])
                    s.prog(wasm::AI32_EQZ)
                    s.prog(wasm::A_IF)
                    s.br(obj::AJMP, b.succs[1].block())
                    s.prog(wasm::A_END)
                }
                b.succs[1].block() => {
                    get_value32(s, b.controls[0])
                    s.prog(wasm::A_IF)
                    s.br(obj::AJMP, b.succs[0].block())
                    s.prog(wasm::A_END)
                }
                _ => {
                    get_value32(s, b.controls[0])
                    s.prog(wasm::A_IF)
                    s.br(obj::AJMP, b.succs[0].block())
                    s.prog(wasm::A_END)
                    s.br(obj::AJMP, b.succs[1].block())
                }
            }
        }
        ssa::BLOCK_RET => {
            s.prog(obj::ARET)
        }
        ssa::BLOCK_EXIT | ssa::BLOCK_RET_JMP => {
        }
        _ => {
            base::fatalf_at(b.pos, "unexpected block b%d, kind=%v", b.id, b.kind)
        }
    }
    s.prog(wasm::ARESUMEPOINT)
    if s.on_wasm_stack_skipped != 0 {
        panic("wasm: bad stack")
    }
}

function ssa_gen_value(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    when v.op is {
        ssa::OP_WASM_LOWERED_STATIC_CALL | ssa::OP_WASM_LOWERED_CLOSURE_CALL | ssa::OP_WASM_LOWERED_INTER_CALL | ssa::OP_WASM_LOWERED_TAIL_CALL | ssa::OP_WASM_LOWERED_TAIL_CALL_INTER => {
            s.prepare_call(v)
            {
                let (call, ok) = try_as<&ssa::AuxCall>(v.aux)
                if ok and call.fn == ir::syms.deferreturn {
                    s.prog(wasm::ARESUMEPOINT)
                }
            }
            if v.op == ssa::OP_WASM_LOWERED_CLOSURE_CALL {
                get_value64(s, v.args[1])
                set_reg(s, wasm::REG_CTXT)
            }
            {
                let (call, ok) = try_as<&ssa::AuxCall>(v.aux)
                if ok and call.fn != nil {
                    let sym = call.fn
                    let mutable p = s.prog(obj::ACALL)
                    p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: sym }
                    p.pos = v.pos
                    if v.op == ssa::OP_WASM_LOWERED_TAIL_CALL {
                        p.as = obj::ARET
                    }
                } else {
                    get_value64(s, v.args[0])
                    let mutable p = s.prog(obj::ACALL)
                    p.to = obj::Addr { type: obj::TYPE_NONE }
                    p.pos = v.pos
                    if v.op == ssa::OP_WASM_LOWERED_TAIL_CALL_INTER {
                        p.as = obj::ARET
                    }
                }
            }
        }
        ssa::OP_WASM_LOWERED_MOVE => {
            get_value32(s, v.args[0])
            get_value32(s, v.args[1])
            i32_const(s, v.aux_int as int32)
            s.prog(wasm::A_MEMORY_COPY)
        }
        ssa::OP_WASM_LOWERED_ZERO => {
            get_value32(s, v.args[0])
            i32_const(s, 0)
            i32_const(s, v.aux_int as int32)
            s.prog(wasm::A_MEMORY_FILL)
        }
        ssa::OP_WASM_LOWERED_NIL_CHECK => {
            get_value64(s, v.args[0])
            s.prog(wasm::AI64_EQZ)
            s.prog(wasm::A_IF)
            let mutable p = s.prog(wasm::ACALLNORESUME)
            p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: ir::syms.sig_panic }
            s.prog(wasm::A_END)
            if logopt::enabled() {
                logopt::log_opt(v.pos, "nilcheck", "genssa", v.block.func.name)
            }
            if base::debug.nil_val != 0 and v.pos.lico.line() > 1 {
                base::warnf_at(v.pos, "generated nil check")
            }
        }
        ssa::OP_WASM_LOWERED_WB => {
            let mutable p = s.prog(wasm::A_CALL)
            p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: ir::syms.gc_write_barrier[v.aux_int - 1] }
            set_reg(s, v.reg0())
        }
        ssa::OP_WASM_I64_STORE8 | ssa::OP_WASM_I64_STORE16 | ssa::OP_WASM_I64_STORE32 | ssa::OP_WASM_I64_STORE | ssa::OP_WASM_F32_STORE | ssa::OP_WASM_F64_STORE => {
            get_value32(s, v.args[0])
            get_value64(s, v.args[1])
            let mutable p = s.prog(v.op.asm())
            p.to = obj::Addr { type: obj::TYPE_CONST, offset: v.aux_int }
        }
        ssa::OP_WASM_V128_STORE => {
            get_value32(s, v.args[0])
            get_value128(s, v.args[1])
            let mutable p = s.prog(v.op.asm())
            p.to = obj::Addr { type: obj::TYPE_CONST, offset: v.aux_int }
        }
        ssa::OP_STORE_REG => {
            get_reg(s, wasm::REG_SP)
            if v.type.size() == 16 {
                get_value128(s, v.args[0])
            } else {
                get_value64(s, v.args[0])
            }
            let mutable p = s.prog(store_op(v.type))
            ssagen::addr_auto(&p.to, v)
        }
        ssa::OP_CLOBBER | ssa::OP_CLOBBER_REG => {
        }
        _ => {
            if v.type.is_memory() {
                return
            }
            if v.on_wasm_stack {
                s.on_wasm_stack_skipped += 1
                return
            }
            ssa_gen_value_on_stack(s, v, true)
            if s.on_wasm_stack_skipped != 0 {
                panic("wasm: bad stack")
            }
            set_reg(s, v.reg())
        }
    }
}

function ssa_gen_value_on_stack(mutable s: &ssagen::State, mutable v: &ssa::Value, extend: boolean) {
    when v.op is {
        ssa::OP_WASM_LOWERED_GET_CLOSURE_PTR => {
            get_reg(s, wasm::REG_CTXT)
        }
        ssa::OP_WASM_LOWERED_GET_CALLER_PC => {
            let mutable p = s.prog(wasm::AI64_LOAD)
            p.from = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_PARAM, offset: -8 }
        }
        ssa::OP_WASM_LOWERED_GET_CALLER_SP => {
            let mutable p = s.prog(wasm::A_GET)
            p.from = obj::Addr { type: obj::TYPE_ADDR, name: obj::NAME_PARAM, reg: wasm::REG_SP, offset: 0 }
        }
        ssa::OP_WASM_LOWERED_ADDR => {
            if v.aux == nil {
                get_value64(s, v.args[0])
                i64_const(s, v.aux_int)
                s.prog(wasm::AI64_ADD)
                break
            }
            let mutable p = s.prog(wasm::A_GET)
            p.from.type = obj::TYPE_ADDR
            when v.aux is {
                &obj::LSym => {
                    ssagen::add_aux(&p.from, v)
                }
                &ir::Name => {
                    p.from.reg = v.args[0].reg()
                    ssagen::add_aux(&p.from, v)
                }
                _ => {
                    panic("wasm: bad LoweredAddr")
                }
            }
        }
        ssa::OP_WASM_LOWERED_CONVERT => {
            get_value64(s, v.args[0])
        }
        ssa::OP_WASM_SELECT => {
            get_value64(s, v.args[0])
            get_value64(s, v.args[1])
            get_value32(s, v.args[2])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_SELECT_V => {
            get_value128(s, v.args[0])
            get_value128(s, v.args[1])
            get_value32(s, v.args[2])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_I64_ADD_CONST => {
            get_value64(s, v.args[0])
            i64_const(s, v.aux_int)
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_I64_CONST => {
            i64_const(s, v.aux_int)
        }
        ssa::OP_WASM_F32_CONST => {
            f32_const(s, v.aux_float())
        }
        ssa::OP_WASM_F64_CONST => {
            f64_const(s, v.aux_float())
        }
        ssa::OP_WASM_I64_LOAD8_U | ssa::OP_WASM_I64_LOAD8_S | ssa::OP_WASM_I64_LOAD16_U | ssa::OP_WASM_I64_LOAD16_S | ssa::OP_WASM_I64_LOAD32_U | ssa::OP_WASM_I64_LOAD32_S | ssa::OP_WASM_I64_LOAD | ssa::OP_WASM_F32_LOAD | ssa::OP_WASM_F64_LOAD | ssa::OP_WASM_V128_LOAD => {
            get_value32(s, v.args[0])
            let mutable p = s.prog(v.op.asm())
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: v.aux_int }
        }
        ssa::OP_WASM_I64_EQZ => {
            get_value64(s, v.args[0])
            s.prog(v.op.asm())
            if extend {
                s.prog(wasm::AI64_EXTEND_I32_U)
            }
        }
        ssa::OP_WASM_I64_EQ | ssa::OP_WASM_I64_NE | ssa::OP_WASM_I64_LT_S | ssa::OP_WASM_I64_LT_U | ssa::OP_WASM_I64_GT_S | ssa::OP_WASM_I64_GT_U | ssa::OP_WASM_I64_LE_S | ssa::OP_WASM_I64_LE_U | ssa::OP_WASM_I64_GE_S | ssa::OP_WASM_I64_GE_U | ssa::OP_WASM_F32_EQ | ssa::OP_WASM_F32_NE | ssa::OP_WASM_F32_LT | ssa::OP_WASM_F32_GT | ssa::OP_WASM_F32_LE | ssa::OP_WASM_F32_GE | ssa::OP_WASM_F64_EQ | ssa::OP_WASM_F64_NE | ssa::OP_WASM_F64_LT | ssa::OP_WASM_F64_GT | ssa::OP_WASM_F64_LE | ssa::OP_WASM_F64_GE => {
            get_value64(s, v.args[0])
            get_value64(s, v.args[1])
            s.prog(v.op.asm())
            if extend {
                s.prog(wasm::AI64_EXTEND_I32_U)
            }
        }
        ssa::OP_WASM_I64_ADD | ssa::OP_WASM_I64_SUB | ssa::OP_WASM_I64_MUL | ssa::OP_WASM_I64_DIV_U | ssa::OP_WASM_I64_REM_S | ssa::OP_WASM_I64_REM_U | ssa::OP_WASM_I64_AND | ssa::OP_WASM_I64_OR | ssa::OP_WASM_I64_XOR | ssa::OP_WASM_I64_SHL | ssa::OP_WASM_I64_SHR_S | ssa::OP_WASM_I64_SHR_U | ssa::OP_WASM_I64_ROTL | ssa::OP_WASM_F32_ADD | ssa::OP_WASM_F32_SUB | ssa::OP_WASM_F32_MUL | ssa::OP_WASM_F32_DIV | ssa::OP_WASM_F32_COPYSIGN | ssa::OP_WASM_F64_ADD | ssa::OP_WASM_F64_SUB | ssa::OP_WASM_F64_MUL | ssa::OP_WASM_F64_DIV | ssa::OP_WASM_F64_COPYSIGN => {
            get_value64(s, v.args[0])
            get_value64(s, v.args[1])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_I32_ROTL => {
            get_value32(s, v.args[0])
            get_value32(s, v.args[1])
            s.prog(wasm::AI32_ROTL)
            s.prog(wasm::AI64_EXTEND_I32_U)
        }
        ssa::OP_WASM_I64_DIV_S => {
            get_value64(s, v.args[0])
            get_value64(s, v.args[1])
            if v.type.size() == 8 {
                let mutable p = s.prog(wasm::A_CALL)
                p.to = obj::Addr { type: obj::TYPE_MEM, name: obj::NAME_EXTERN, sym: ir::syms.wasm_div }
                break
            }
            s.prog(wasm::AI64_DIV_S)
        }
        ssa::OP_WASM_I64_TRUNC_SAT_F32_S | ssa::OP_WASM_I64_TRUNC_SAT_F64_S => {
            get_value64(s, v.args[0])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_I64_TRUNC_SAT_F32_U | ssa::OP_WASM_I64_TRUNC_SAT_F64_U => {
            get_value64(s, v.args[0])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_F32_DEMOTE_F64 => {
            get_value64(s, v.args[0])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_F64_PROMOTE_F32 => {
            get_value64(s, v.args[0])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_F32_CONVERT_I64_S | ssa::OP_WASM_F32_CONVERT_I64_U | ssa::OP_WASM_F64_CONVERT_I64_S | ssa::OP_WASM_F64_CONVERT_I64_U | ssa::OP_WASM_I64_EXTEND8_S | ssa::OP_WASM_I64_EXTEND16_S | ssa::OP_WASM_I64_EXTEND32_S | ssa::OP_WASM_F32_NEG | ssa::OP_WASM_F32_SQRT | ssa::OP_WASM_F32_TRUNC | ssa::OP_WASM_F32_CEIL | ssa::OP_WASM_F32_FLOOR | ssa::OP_WASM_F32_NEAREST | ssa::OP_WASM_F32_ABS | ssa::OP_WASM_F64_NEG | ssa::OP_WASM_F64_SQRT | ssa::OP_WASM_F64_TRUNC | ssa::OP_WASM_F64_CEIL | ssa::OP_WASM_F64_FLOOR | ssa::OP_WASM_F64_NEAREST | ssa::OP_WASM_F64_ABS | ssa::OP_WASM_I64_CTZ | ssa::OP_WASM_I64_CLZ | ssa::OP_WASM_I64_POPCNT => {
            get_value64(s, v.args[0])
            s.prog(v.op.asm())
        }
        ssa::OP_WASM_V128_ZERO => {
            let mutable p = s.prog(wasm::AV128_CONST)
            p.from = obj::Addr { type: obj::TYPE_CONST, offset: 0 }
            p.to = obj::Addr { type: obj::TYPE_CONST, offset: 0 }
        }
        ssa::OP_LOAD_REG => {
            let mutable p = s.prog(load_op(v.type))
            ssagen::addr_auto(&p.from, v.args[0])
        }
        ssa::OP_COPY => {
            if v.type.size() == 16 {
                get_value128(s, v.args[0])
            } else {
                get_value64(s, v.args[0])
            }
        }
        _ => {
            if not ssa_gen_simd_value(s, v, extend) {
                v.fatalf("unexpected op: %s", v.op)
            }
        }
    }
}

function is_already32(v: &ssa::Value) -> boolean {
    when v.op is {
        ssa::OP_WASM_I64_EQZ | ssa::OP_WASM_I64_EQ | ssa::OP_WASM_I64_NE | ssa::OP_WASM_I64_LT_S | ssa::OP_WASM_I64_LT_U | ssa::OP_WASM_I64_GT_S | ssa::OP_WASM_I64_GT_U | ssa::OP_WASM_I64_LE_S | ssa::OP_WASM_I64_LE_U | ssa::OP_WASM_I64_GE_S | ssa::OP_WASM_I64_GE_U | ssa::OP_WASM_F32_EQ | ssa::OP_WASM_F32_NE | ssa::OP_WASM_F32_LT | ssa::OP_WASM_F32_GT | ssa::OP_WASM_F32_LE | ssa::OP_WASM_F32_GE | ssa::OP_WASM_F64_EQ | ssa::OP_WASM_F64_NE | ssa::OP_WASM_F64_LT | ssa::OP_WASM_F64_GT | ssa::OP_WASM_F64_LE | ssa::OP_WASM_F64_GE | ssa::OP_WASM_I8X16_EXTRACT_LANE_S | ssa::OP_WASM_I16X8_EXTRACT_LANE_S | ssa::OP_WASM_I32X4_EXTRACT_LANE | ssa::OP_WASM_I8X16_EXTRACT_LANE_U | ssa::OP_WASM_I16X8_EXTRACT_LANE_U => {
            return true
        }
        _ => {
            return false
        }
    }
}

function get_value32(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    if v.on_wasm_stack {
        s.on_wasm_stack_skipped -= 1
        ssa_gen_value_on_stack(s, v, false)
        if not is_already32(v) {
            s.prog(wasm::AI32_WRAP_I64)
        }
        return
    }
    let reg = v.reg()
    get_reg(s, reg)
    if reg != wasm::REG_SP {
        s.prog(wasm::AI32_WRAP_I64)
    }
}

function get_value64(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    if v.on_wasm_stack {
        s.on_wasm_stack_skipped -= 1
        ssa_gen_value_on_stack(s, v, true)
        return
    }
    let reg = v.reg()
    get_reg(s, reg)
    if reg == wasm::REG_SP {
        s.prog(wasm::AI64_EXTEND_I32_U)
    }
}

function get_value128(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    if v.on_wasm_stack {
        s.on_wasm_stack_skipped -= 1
        ssa_gen_value_on_stack(s, v, true)
        return
    }
    let reg = v.reg()
    get_reg(s, reg)
}

function get_value_fxx(mutable s: &ssagen::State, mutable v: &ssa::Value) {
    if v.on_wasm_stack {
        s.on_wasm_stack_skipped -= 1
        ssa_gen_value_on_stack(s, v, true)
        return
    }
    let reg = v.reg()
    get_reg(s, reg)
}

function i32_const(mutable s: &ssagen::State, val: int32) {
    let mutable p = s.prog(wasm::AI32_CONST)
    p.from = obj::Addr { type: obj::TYPE_CONST, offset: val as int64 }
}

function i64_const(mutable s: &ssagen::State, val: int64) {
    let mutable p = s.prog(wasm::AI64_CONST)
    p.from = obj::Addr { type: obj::TYPE_CONST, offset: val }
}

function f32_const(mutable s: &ssagen::State, val: float) {
    let mutable p = s.prog(wasm::AF32_CONST)
    p.from = obj::Addr { type: obj::TYPE_FCONST, val: val }
}

function f64_const(mutable s: &ssagen::State, val: float) {
    let mutable p = s.prog(wasm::AF64_CONST)
    p.from = obj::Addr { type: obj::TYPE_FCONST, val: val }
}

function get_reg(mutable s: &ssagen::State, reg: int16) {
    let mutable p = s.prog(wasm::A_GET)
    p.from = obj::Addr { type: obj::TYPE_REG, reg: reg }
}

function set_reg(mutable s: &ssagen::State, reg: int16) {
    let mutable p = s.prog(wasm::A_SET)
    p.to = obj::Addr { type: obj::TYPE_REG, reg: reg }
}

function load_op(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return wasm::AF32_LOAD
            }
            8 => {
                return wasm::AF64_LOAD
            }
            _ => {
                panic("bad load type")
            }
        }
    }
    when t.size() is {
        1 => {
            if t.is_signed() {
                return wasm::AI64_LOAD8_S
            }
            return wasm::AI64_LOAD8_U
        }
        2 => {
            if t.is_signed() {
                return wasm::AI64_LOAD16_S
            }
            return wasm::AI64_LOAD16_U
        }
        4 => {
            if t.is_signed() {
                return wasm::AI64_LOAD32_S
            }
            return wasm::AI64_LOAD32_U
        }
        8 => {
            return wasm::AI64_LOAD
        }
        16 => {
            return wasm::AV128_LOAD
        }
        _ => {
            panic("bad load type")
        }
    }
}

function store_op(mutable t: &types::Type) -> obj::As {
    if t.is_float() {
        when t.size() is {
            4 => {
                return wasm::AF32_STORE
            }
            8 => {
                return wasm::AF64_STORE
            }
            _ => {
                panic("bad store type")
            }
        }
    }
    when t.size() is {
        1 => {
            return wasm::AI64_STORE8
        }
        2 => {
            return wasm::AI64_STORE16
        }
        4 => {
            return wasm::AI64_STORE32
        }
        8 => {
            return wasm::AI64_STORE
        }
        16 => {
            return wasm::AV128_STORE
        }
        _ => {
            panic("bad store type")
        }
    }
}
