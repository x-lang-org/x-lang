// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ssa/config.x
module ssa

import cmd.compile.internal.abi
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.types
import cmd.internal.obj
import cmd.internal.src
import unsafe as _

// A Config holds readonly compilation information.
// It is created once, early during compilation,
// and shared across all compilations.
export struct Config {
    arch: string,
    export ptr_size: int64,
    export reg_size: int64,
    export types: Types,
    lower_block: BlockRewriter,
    lower_value: ValueRewriter,
    late_lower_block: BlockRewriter,
    late_lower_value: ValueRewriter,
    split_load: ValueRewriter,
    registers: [Register],
    gp_reg_mask: RegMask,
    fp_reg_mask: RegMask,
    fp32_reg_mask: RegMask,
    fp64_reg_mask: RegMask,
    simd_reg_mask: RegMask,
    special_reg_mask: RegMask,
    int_param_regs: [int8],
    float_param_regs: [int8],
    export abi1: &abi::ABIConfig,
    export abi0: &abi::ABIConfig,
    export fp_reg: int8,
    export link_reg: int8,
    has_g_reg: boolean,
    ctxt_field: &obj::Link,
    optimize: boolean,
    export soft_float: boolean,
    export race: boolean,
    export big_endian: boolean,
    unaligned_ok: boolean,
    have_bswap64: boolean,
    have_bswap32: boolean,
    have_bswap16: boolean,
    have_cond_select: boolean,
    mul_recipes: {int64: MulRecipe},
}

struct MulRecipe {
    cost: integer,
    build: (&Value, &Value) -> &Value,
}

type BlockRewriter = (&Block) -> boolean

type ValueRewriter = (&Value) -> boolean

export struct Types {
    export bool: &types::Type,
    export int8: &types::Type,
    export int16: &types::Type,
    export int32: &types::Type,
    export int64: &types::Type,
    export u_int8: &types::Type,
    export u_int16: &types::Type,
    export u_int32: &types::Type,
    export u_int64: &types::Type,
    export int: &types::Type,
    export float32: &types::Type,
    export float64: &types::Type,
    export u_int: &types::Type,
    export uintptr: &types::Type,
    export string: &types::Type,
    export byte_ptr: &types::Type,
    export int32_ptr: &types::Type,
    export u_int32_ptr: &types::Type,
    export int_ptr: &types::Type,
    export uintptr_ptr: &types::Type,
    export float32_ptr: &types::Type,
    export float64_ptr: &types::Type,
    export byte_ptr_ptr: &types::Type,
    export vec128: &types::Type,
    export vec256: &types::Type,
    export vec512: &types::Type,
    export mask: &types::Type,
}

//x:linkname new_types cmd/compile/internal/ssa.NewTypes
// new_types creates and populates a Types.
export function new_types() -> &Types {
    let mutable t = &Types {}
    t.set_typ_ptrs()
    return t
}

// Types.set_typ_ptrs populates t.
export function (mutable t: &Types).set_typ_ptrs() {
    t.bool = types::types[types::TBOOL]
    t.int8 = types::types[types::TINT8]
    t.int16 = types::types[types::TINT16]
    t.int32 = types::types[types::TINT32]
    t.int64 = types::types[types::TINT64]
    t.u_int8 = types::types[types::TUINT8]
    t.u_int16 = types::types[types::TUINT16]
    t.u_int32 = types::types[types::TUINT32]
    t.u_int64 = types::types[types::TUINT64]
    t.int = types::types[types::TINT]
    t.float32 = types::types[types::TFLOAT32]
    t.float64 = types::types[types::TFLOAT64]
    t.u_int = types::types[types::TUINT]
    t.uintptr = types::types[types::TUINTPTR]
    t.string = types::types[types::TSTRING]
    t.byte_ptr = types::new_ptr(types::types[types::TUINT8])
    t.int32_ptr = types::new_ptr(types::types[types::TINT32])
    t.u_int32_ptr = types::new_ptr(types::types[types::TUINT32])
    t.int_ptr = types::new_ptr(types::types[types::TINT])
    t.uintptr_ptr = types::new_ptr(types::types[types::TUINTPTR])
    t.float32_ptr = types::new_ptr(types::types[types::TFLOAT32])
    t.float64_ptr = types::new_ptr(types::types[types::TFLOAT64])
    t.byte_ptr_ptr = types::new_ptr(types::new_ptr(types::types[types::TUINT8]))
    t.vec128 = types::type_vec128
    t.vec256 = types::type_vec256
    t.vec512 = types::type_vec512
    t.mask = types::type_mask
}

export interface Logger {
    function logf(_: string, _: [any]...)
    function log() -> boolean
    function fatalf(pos: src::XPos, msg: string, args: [any]...)
    function warnl(pos: src::XPos, fmt_: string, args: [any]...)
    function debug_checknil() -> boolean
}

export interface Frontend extends Logger {
    function string_data(_: string) -> &obj::LSym
    function split_slot(parent: &LocalSlot, suffix: string, offset: int64, t: &types::Type) -> LocalSlot
    function syslook(_: string) -> &obj::LSym
    function use_write_barrier() -> boolean
    function func() -> &ir::Func
}

//x:linkname new_config cmd/compile/internal/ssa.NewConfig
// new_config returns a new configuration object for the given architecture.
export function new_config(arch: string, types: Types, mutable ctxt: &obj::Link, optimize: boolean, softfloat: boolean) -> &Config {
    let mutable c = &Config { arch: arch, types: types }
    when arch is {
        "amd64" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_amd64
            c.lower_value = rewrite_value_amd64
            c.late_lower_block = rewrite_block_amd64latelower
            c.late_lower_value = rewrite_value_amd64latelower
            c.split_load = rewrite_value_amd64splitload
            c.registers = registers_amd64[..]
            c.gp_reg_mask = gp_reg_mask_amd64
            c.fp_reg_mask = fp_reg_mask_amd64
            c.simd_reg_mask = simd_reg_mask_amd64
            c.special_reg_mask = special_reg_mask_amd64
            c.int_param_regs = param_int_reg_amd64
            c.float_param_regs = param_float_reg_amd64
            c.fp_reg = framepointer_reg_amd64
            c.link_reg = link_reg_amd64
            c.has_g_reg = true
            c.unaligned_ok = true
            c.have_bswap64 = true
            c.have_bswap32 = true
            c.have_bswap16 = true
            c.have_cond_select = true
        }
        "386" => {
            c.ptr_size = 4
            c.reg_size = 4
            c.lower_block = rewrite_block386
            c.lower_value = rewrite_value386
            c.split_load = rewrite_value386splitload
            c.registers = registers386[..]
            c.gp_reg_mask = gp_reg_mask386
            c.fp_reg_mask = fp_reg_mask386
            c.fp_reg = framepointer_reg386
            c.link_reg = link_reg386
            c.has_g_reg = false
            c.unaligned_ok = true
            c.have_bswap32 = true
            c.have_bswap16 = true
        }
        "arm" => {
            c.ptr_size = 4
            c.reg_size = 4
            c.lower_block = rewrite_block_arm
            c.lower_value = rewrite_value_arm
            c.registers = registers_arm[..]
            c.gp_reg_mask = gp_reg_mask_arm
            c.fp_reg_mask = fp_reg_mask_arm
            c.fp_reg = framepointer_reg_arm
            c.link_reg = link_reg_arm
            c.has_g_reg = true
        }
        "arm64" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_arm64
            c.lower_value = rewrite_value_arm64
            c.late_lower_block = rewrite_block_arm64latelower
            c.late_lower_value = rewrite_value_arm64latelower
            c.registers = registers_arm64[..]
            c.gp_reg_mask = gp_reg_mask_arm64
            c.fp_reg_mask = fp_reg_mask_arm64
            c.simd_reg_mask = simd_reg_mask_arm64
            c.int_param_regs = param_int_reg_arm64
            c.float_param_regs = param_float_reg_arm64
            c.fp_reg = framepointer_reg_arm64
            c.link_reg = link_reg_arm64
            c.has_g_reg = true
            c.unaligned_ok = true
            c.have_bswap64 = true
            c.have_bswap32 = true
            c.have_bswap16 = true
            c.have_cond_select = true
        }
        "ppc64" => {
            c.big_endian = true
            {
                c.ptr_size = 8
                c.reg_size = 8
                c.lower_block = rewrite_block_ppc64
                c.lower_value = rewrite_value_ppc64
                c.late_lower_block = rewrite_block_ppc64latelower
                c.late_lower_value = rewrite_value_ppc64latelower
                c.registers = registers_ppc64[..]
                c.gp_reg_mask = gp_reg_mask_ppc64
                c.fp_reg_mask = fp_reg_mask_ppc64
                c.special_reg_mask = special_reg_mask_ppc64
                c.int_param_regs = param_int_reg_ppc64
                c.float_param_regs = param_float_reg_ppc64
                c.fp_reg = framepointer_reg_ppc64
                c.link_reg = link_reg_ppc64
                c.has_g_reg = true
                c.unaligned_ok = true
                c.have_bswap64 = true
                c.have_bswap32 = true
                c.have_bswap16 = true
                c.have_cond_select = true
            }
        }
        "ppc64le" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_ppc64
            c.lower_value = rewrite_value_ppc64
            c.late_lower_block = rewrite_block_ppc64latelower
            c.late_lower_value = rewrite_value_ppc64latelower
            c.registers = registers_ppc64[..]
            c.gp_reg_mask = gp_reg_mask_ppc64
            c.fp_reg_mask = fp_reg_mask_ppc64
            c.special_reg_mask = special_reg_mask_ppc64
            c.int_param_regs = param_int_reg_ppc64
            c.float_param_regs = param_float_reg_ppc64
            c.fp_reg = framepointer_reg_ppc64
            c.link_reg = link_reg_ppc64
            c.has_g_reg = true
            c.unaligned_ok = true
            c.have_bswap64 = true
            c.have_bswap32 = true
            c.have_bswap16 = true
            c.have_cond_select = true
        }
        "mips64" => {
            c.big_endian = true
            {
                c.ptr_size = 8
                c.reg_size = 8
                c.lower_block = rewrite_block_mips64
                c.lower_value = rewrite_value_mips64
                c.late_lower_block = rewrite_block_mips64latelower
                c.late_lower_value = rewrite_value_mips64latelower
                c.registers = registers_mips64[..]
                c.gp_reg_mask = gp_reg_mask_mips64
                c.fp_reg_mask = fp_reg_mask_mips64
                c.special_reg_mask = special_reg_mask_mips64
                c.fp_reg = framepointer_reg_mips64
                c.link_reg = link_reg_mips64
                c.has_g_reg = true
            }
        }
        "mips64le" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_mips64
            c.lower_value = rewrite_value_mips64
            c.late_lower_block = rewrite_block_mips64latelower
            c.late_lower_value = rewrite_value_mips64latelower
            c.registers = registers_mips64[..]
            c.gp_reg_mask = gp_reg_mask_mips64
            c.fp_reg_mask = fp_reg_mask_mips64
            c.special_reg_mask = special_reg_mask_mips64
            c.fp_reg = framepointer_reg_mips64
            c.link_reg = link_reg_mips64
            c.has_g_reg = true
        }
        "loong64" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_loong64
            c.lower_value = rewrite_value_loong64
            c.late_lower_block = rewrite_block_loong64latelower
            c.late_lower_value = rewrite_value_loong64latelower
            c.registers = registers_loong64[..]
            c.gp_reg_mask = gp_reg_mask_loong64
            c.fp_reg_mask = fp_reg_mask_loong64
            c.int_param_regs = param_int_reg_loong64
            c.float_param_regs = param_float_reg_loong64
            c.fp_reg = framepointer_reg_loong64
            c.link_reg = link_reg_loong64
            c.has_g_reg = true
            c.unaligned_ok = true
            c.have_bswap64 = true
            c.have_bswap32 = true
            c.have_bswap16 = true
            c.have_cond_select = true
        }
        "s390x" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_s390_x
            c.lower_value = rewrite_value_s390_x
            c.registers = registers_s390_x[..]
            c.gp_reg_mask = gp_reg_mask_s390_x
            c.fp_reg_mask = fp_reg_mask_s390_x
            c.int_param_regs = param_int_reg_s390_x
            c.float_param_regs = param_float_reg_s390_x
            c.fp_reg = framepointer_reg_s390_x
            c.link_reg = link_reg_s390_x
            c.has_g_reg = true
            c.big_endian = true
            c.unaligned_ok = true
            c.have_bswap64 = true
            c.have_bswap32 = true
            c.have_bswap16 = true
        }
        "mips" => {
            c.big_endian = true
            {
                c.ptr_size = 4
                c.reg_size = 4
                c.lower_block = rewrite_block_mips
                c.lower_value = rewrite_value_mips
                c.registers = registers_mips[..]
                c.gp_reg_mask = gp_reg_mask_mips
                c.fp_reg_mask = fp_reg_mask_mips
                c.special_reg_mask = special_reg_mask_mips
                c.fp_reg = framepointer_reg_mips
                c.link_reg = link_reg_mips
                c.has_g_reg = true
            }
        }
        "mipsle" => {
            c.ptr_size = 4
            c.reg_size = 4
            c.lower_block = rewrite_block_mips
            c.lower_value = rewrite_value_mips
            c.registers = registers_mips[..]
            c.gp_reg_mask = gp_reg_mask_mips
            c.fp_reg_mask = fp_reg_mask_mips
            c.special_reg_mask = special_reg_mask_mips
            c.fp_reg = framepointer_reg_mips
            c.link_reg = link_reg_mips
            c.has_g_reg = true
        }
        "riscv64" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_riscv64
            c.lower_value = rewrite_value_riscv64
            c.late_lower_block = rewrite_block_riscv64latelower
            c.late_lower_value = rewrite_value_riscv64latelower
            c.registers = registers_riscv64[..]
            c.gp_reg_mask = gp_reg_mask_riscv64
            c.fp_reg_mask = fp_reg_mask_riscv64
            c.int_param_regs = param_int_reg_riscv64
            c.float_param_regs = param_float_reg_riscv64
            c.fp_reg = framepointer_reg_riscv64
            c.has_g_reg = true
        }
        "wasm" => {
            c.ptr_size = 8
            c.reg_size = 8
            c.lower_block = rewrite_block_wasm
            c.lower_value = rewrite_value_wasm
            c.registers = registers_wasm[..]
            c.gp_reg_mask = gp_reg_mask_wasm
            c.fp_reg_mask = fp_reg_mask_wasm
            c.fp32_reg_mask = fp32_reg_mask_wasm
            c.fp64_reg_mask = fp64_reg_mask_wasm
            c.simd_reg_mask = simd_reg_mask_wasm
            c.fp_reg = framepointer_reg_wasm
            c.link_reg = link_reg_wasm
            c.has_g_reg = true
            c.unaligned_ok = true
            c.have_cond_select = true
        }
        _ => {
            ctxt.diag("arch %s not implemented", arch)
        }
    }
    c.ctxt_field = ctxt
    c.optimize = optimize
    c.soft_float = softfloat
    if softfloat {
        c.float_param_regs = nil
    }
    c.abi0 = abi::new_abi_config(0, 0, ctxt.arch.arch.fixed_frame_size, 0)
    c.abi1 = abi::new_abi_config(c.int_param_regs.length(), c.float_param_regs.length(), ctxt.arch.arch.fixed_frame_size, 1)
    if ctxt.flag_shared {
        opcode_table[OP386_LOWERED_WB].reg.clobbers = opcode_table[OP386_LOWERED_WB].reg.clobbers.add_reg(3)
    }
    c.build_recipes(arch)
    return c
}

export function (c: &Config).ctxt() -> &obj::Link {
    return c.ctxt_field
}

function (c: &Config).have_byte_swap(size: int64) -> boolean {
    when size is {
        8 => {
            return c.have_bswap64
        }
        4 => {
            return c.have_bswap32
        }
        2 => {
            return c.have_bswap16
        }
        _ => {
            base::fatalf("bad size %d\n", size)
            return false
        }
    }
}

function (mutable c: &Config).build_recipes(arch: string) {
    // Information for strength-reducing multiplies.
    struct LinearCombo {
        a: int64,
        b: int64,
        cost: integer,
        build: (&Value, &Value, &Value) -> &Value,
    }
    let mutable linear_combos: [LinearCombo] = nil
    let r = function(a: int64, b: int64, cost: integer, build: (&Value, &Value, &Value) -> &Value) {
        linear_combos = linear_combos.appending(LinearCombo { a: a, b: b, cost: cost, build: build })
    }
    let mutable mul_cost: integer = 0
    when arch is {
        "amd64" => {
            mul_cost = 30
            r(1, 1, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                let mutable v = m.block.new_value2(m.pos, OP_AMD64_ADDQ, m.type, x, y)
                if m.type.size() == 4 {
                    v.op = OP_AMD64_ADDL
                }
                return v
            })
            r(-1, 0, 11, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                let mutable v = m.block.new_value1(m.pos, OP_AMD64_NEGQ, m.type, x)
                if m.type.size() == 4 {
                    v.op = OP_AMD64_NEGL
                }
                return v
            })
            r(1, -1, 11, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                let mutable v = m.block.new_value2(m.pos, OP_AMD64_SUBQ, m.type, x, y)
                if m.type.size() == 4 {
                    v.op = OP_AMD64_SUBL
                }
                return v
            })
            r(1, 2, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                let mutable v = m.block.new_value2(m.pos, OP_AMD64_LEAQ2, m.type, x, y)
                if m.type.size() == 4 {
                    v.op = OP_AMD64_LEAL2
                }
                return v
            })
            r(1, 4, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                let mutable v = m.block.new_value2(m.pos, OP_AMD64_LEAQ4, m.type, x, y)
                if m.type.size() == 4 {
                    v.op = OP_AMD64_LEAL4
                }
                return v
            })
            r(1, 8, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                let mutable v = m.block.new_value2(m.pos, OP_AMD64_LEAQ8, m.type, x, y)
                if m.type.size() == 4 {
                    v.op = OP_AMD64_LEAL8
                }
                return v
            })
            {
                let mutable i_iter_0 = 2
                while i_iter_0 < 64 {
                    let mutable i = i_iter_0
                    r(1 << i, 0, 11, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        let mutable v = m.block.new_value1_i(m.pos, OP_AMD64_SHL_QCONST, m.type, i as int64, x)
                        if m.type.size() == 4 {
                            v.op = OP_AMD64_SHL_LCONST
                        }
                        return v
                    })
                    i_iter_0 += 1
                }
            }
        }
        "arm64" => {
            mul_cost = 35
            r(1, 1, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                return m.block.new_value2(m.pos, OP_ARM64_ADD, m.type, x, y)
            })
            r(-1, 0, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                return m.block.new_value1(m.pos, OP_ARM64_NEG, m.type, x)
            })
            r(1, -1, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                return m.block.new_value2(m.pos, OP_ARM64_SUB, m.type, x, y)
            })
            {
                let mutable i_iter_1 = 1
                while i_iter_1 < 64 {
                    let mutable i = i_iter_1
                    let mutable c = 10
                    if i == 1 {
                        c -= 1
                    }
                    r(1 << i, 0, c, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        return m.block.new_value1_i(m.pos, OP_ARM64_SL_LCONST, m.type, i as int64, x)
                    })
                    i_iter_1 += 1
                }
            }
            {
                let mutable i_iter_2 = 1
                while i_iter_2 < 64 {
                    let mutable i = i_iter_2
                    let mutable c = 20
                    if i > 4 {
                        c += 1
                    }
                    r(1, 1 << i, c, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        return m.block.new_value2_i(m.pos, OP_ARM64_AD_DSHIFT_LL, m.type, i as int64, x, y)
                    })
                    i_iter_2 += 1
                }
            }
            {
                let mutable i_iter_3 = 1
                while i_iter_3 < 64 {
                    let mutable i = i_iter_3
                    let mutable c = 20
                    if i > 4 {
                        c += 1
                    }
                    r(-1 << i, 0, c, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        return m.block.new_value1_i(m.pos, OP_ARM64_NE_GSHIFT_LL, m.type, i as int64, x)
                    })
                    i_iter_3 += 1
                }
            }
            {
                let mutable i_iter_4 = 1
                while i_iter_4 < 64 {
                    let mutable i = i_iter_4
                    let mutable c = 20
                    if i > 4 {
                        c += 1
                    }
                    r(1, -1 << i, c, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        return m.block.new_value2_i(m.pos, OP_ARM64_SU_BSHIFT_LL, m.type, i as int64, x, y)
                    })
                    i_iter_4 += 1
                }
            }
        }
        "loong64" => {
            mul_cost = 45
            r(1, 1, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                return m.block.new_value2(m.pos, OP_LOONG64_ADDV, m.type, x, y)
            })
            r(-1, 0, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                return m.block.new_value1(m.pos, OP_LOONG64_NEGV, m.type, x)
            })
            r(1, -1, 10, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                return m.block.new_value2(m.pos, OP_LOONG64_SUBV, m.type, x, y)
            })
            {
                let mutable i_iter_5 = 1
                while i_iter_5 < 64 {
                    let mutable i = i_iter_5
                    let mutable c = 10
                    if i == 1 {
                        c -= 1
                    }
                    r(1 << i, 0, c, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        return m.block.new_value1_i(m.pos, OP_LOONG64_SLL_VCONST, m.type, i as int64, x)
                    })
                    i_iter_5 += 1
                }
            }
            {
                let mutable i_iter_6 = 1
                while i_iter_6 < 5 {
                    let mutable i = i_iter_6
                    let c = 10
                    r(1, 1 << i, c, function(mutable m: &Value, x: &Value, y: &Value) -> &Value {
                        return m.block.new_value2_i(m.pos, OP_LOONG64_AD_DSHIFT_LLV, m.type, i as int64, x, y)
                    })
                    i_iter_6 += 1
                }
            }
        }
    }
    c.mul_recipes = ({int64: MulRecipe})::new()
    for combo in linear_combos {
        let x = combo.a + combo.b
        let cost = combo.cost
        let old = c.mul_recipes[x]
        if (old.build == nil or cost < old.cost) and cost < mul_cost {
            c.mul_recipes[x] = MulRecipe { cost: cost, build: function(m: &Value, v: &Value) -> &Value {
                return combo.build(m, v, v)
            } }
        }
    }
    for inner in linear_combos {
        for outer in linear_combos {
            let x = (inner.a + inner.b) * (outer.a + outer.b)
            let cost = inner.cost + outer.cost
            let old = c.mul_recipes[x]
            if (old.build == nil or cost < old.cost) and cost < mul_cost {
                c.mul_recipes[x] = MulRecipe { cost: cost, build: function(m: &Value, mutable v: &Value) -> &Value {
                    v = inner.build(m, v, v)
                    return outer.build(m, v, v)
                } }
            }
        }
    }
    for inner in linear_combos {
        for outer in linear_combos {
            let x = outer.a + outer.b * (inner.a + inner.b)
            let cost = inner.cost + outer.cost
            let old = c.mul_recipes[x]
            if (old.build == nil or cost < old.cost) and cost < mul_cost {
                c.mul_recipes[x] = MulRecipe { cost: cost, build: function(m: &Value, v: &Value) -> &Value {
                    return outer.build(m, v, inner.build(m, v, v))
                } }
            }
        }
    }
    for inner in linear_combos {
        for outer in linear_combos {
            let x = outer.a * (inner.a + inner.b) + outer.b
            let cost = inner.cost + outer.cost
            let old = c.mul_recipes[x]
            if (old.build == nil or cost < old.cost) and cost < mul_cost {
                c.mul_recipes[x] = MulRecipe { cost: cost, build: function(m: &Value, v: &Value) -> &Value {
                    return outer.build(m, inner.build(m, v, v), v)
                } }
            }
        }
    }
    if arch == "loong64" {
        for first in linear_combos {
            for second in linear_combos {
                for third in linear_combos {
                    let x = third.a * (first.a + first.b) + third.b * (second.a + second.b)
                    let cost = first.cost + second.cost + third.cost
                    let old = c.mul_recipes[x]
                    if (old.build == nil or cost < old.cost) and cost < mul_cost {
                        c.mul_recipes[x] = MulRecipe { cost: cost, build: function(m: &Value, v: &Value) -> &Value {
                            let v1 = first.build(m, v, v)
                            let v2 = second.build(m, v, v)
                            return third.build(m, v1, v2)
                        } }
                    }
                }
            }
        }
        for first in linear_combos {
            for second in linear_combos {
                for third in linear_combos {
                    let x = third.a * (second.a * (first.a + first.b) + second.b) + third.b
                    let cost = first.cost + second.cost + third.cost
                    let old = c.mul_recipes[x]
                    if (old.build == nil or cost < old.cost) and cost < mul_cost {
                        c.mul_recipes[x] = MulRecipe { cost: cost, build: function(m: &Value, v: &Value) -> &Value {
                            let v1 = first.build(m, v, v)
                            let v2 = second.build(m, v1, v)
                            return third.build(m, v2, v)
                        } }
                    }
                }
            }
        }
    }
    c.mul_recipes.remove(0)
    c.mul_recipes.remove(1)
}
