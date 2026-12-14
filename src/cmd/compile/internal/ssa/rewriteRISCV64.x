// Code generated from _gen/RISCV64.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteRISCV64.go
module ssa

import internal.buildcfg
import math
import math.bits
import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_riscv64 cmd/compile/internal/ssa.rewriteValueRISCV64
function rewrite_value_riscv64(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ABS => {
            v.op = OP_RISCV64_FABSD
            return true
        }
        OP_ADD16 => {
            v.op = OP_RISCV64_ADD
            return true
        }
        OP_ADD32 => {
            v.op = OP_RISCV64_ADD
            return true
        }
        OP_ADD32_F => {
            v.op = OP_RISCV64_FADDS
            return true
        }
        OP_ADD64 => {
            v.op = OP_RISCV64_ADD
            return true
        }
        OP_ADD64_F => {
            v.op = OP_RISCV64_FADDD
            return true
        }
        OP_ADD8 => {
            v.op = OP_RISCV64_ADD
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_RISCV64_ADD
            return true
        }
        OP_ADDR => {
            return rewrite_value_riscv64_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_RISCV64_AND
            return true
        }
        OP_AND32 => {
            v.op = OP_RISCV64_AND
            return true
        }
        OP_AND64 => {
            v.op = OP_RISCV64_AND
            return true
        }
        OP_AND8 => {
            v.op = OP_RISCV64_AND
            return true
        }
        OP_AND_B => {
            v.op = OP_RISCV64_AND
            return true
        }
        OP_ATOMIC_ADD32 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_ADD32
            return true
        }
        OP_ATOMIC_ADD64 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_ADD64
            return true
        }
        OP_ATOMIC_AND32 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_AND32
            return true
        }
        OP_ATOMIC_AND8 => {
            return rewrite_value_riscv64_op_atomic_and8(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP32 => {
            return rewrite_value_riscv64_op_atomic_compare_and_swap32(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP64 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_CAS64
            return true
        }
        OP_ATOMIC_EXCHANGE32 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_EXCHANGE32
            return true
        }
        OP_ATOMIC_EXCHANGE64 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_EXCHANGE64
            return true
        }
        OP_ATOMIC_LOAD32 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_LOAD32
            return true
        }
        OP_ATOMIC_LOAD64 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_LOAD64
            return true
        }
        OP_ATOMIC_LOAD8 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_LOAD8
            return true
        }
        OP_ATOMIC_LOAD_PTR => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_LOAD64
            return true
        }
        OP_ATOMIC_OR32 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_OR32
            return true
        }
        OP_ATOMIC_OR8 => {
            return rewrite_value_riscv64_op_atomic_or8(v)
        }
        OP_ATOMIC_STORE32 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_STORE32
            return true
        }
        OP_ATOMIC_STORE64 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_STORE64
            return true
        }
        OP_ATOMIC_STORE8 => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_STORE8
            return true
        }
        OP_ATOMIC_STORE_PTR_NO_WB => {
            v.op = OP_RISCV64_LOWERED_ATOMIC_STORE64
            return true
        }
        OP_AVG64U => {
            return rewrite_value_riscv64_op_avg64u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_riscv64_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_riscv64_op_bit_len32(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_value_riscv64_op_bit_len64(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_riscv64_op_bit_len8(v)
        }
        OP_BSWAP16 => {
            return rewrite_value_riscv64_op_bswap16(v)
        }
        OP_BSWAP32 => {
            return rewrite_value_riscv64_op_bswap32(v)
        }
        OP_BSWAP64 => {
            v.op = OP_RISCV64_REV8
            return true
        }
        OP_CLOSURE_CALL => {
            v.op = OP_RISCV64_CAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            v.op = OP_RISCV64_NOT
            return true
        }
        OP_COM32 => {
            v.op = OP_RISCV64_NOT
            return true
        }
        OP_COM64 => {
            v.op = OP_RISCV64_NOT
            return true
        }
        OP_COM8 => {
            v.op = OP_RISCV64_NOT
            return true
        }
        OP_COND_SELECT => {
            return rewrite_value_riscv64_op_cond_select(v)
        }
        OP_CONST16 => {
            return rewrite_value_riscv64_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_riscv64_op_const32(v)
        }
        OP_CONST32_F => {
            v.op = OP_RISCV64_FMOV_FCONST
            return true
        }
        OP_CONST64 => {
            return rewrite_value_riscv64_op_const64(v)
        }
        OP_CONST64_F => {
            v.op = OP_RISCV64_FMOV_DCONST
            return true
        }
        OP_CONST8 => {
            return rewrite_value_riscv64_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_riscv64_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_riscv64_op_const_nil(v)
        }
        OP_COPYSIGN => {
            v.op = OP_RISCV64_FSGNJD
            return true
        }
        OP_CTZ16 => {
            return rewrite_value_riscv64_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ32 => {
            v.op = OP_RISCV64_CTZW
            return true
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ64 => {
            v.op = OP_RISCV64_CTZ
            return true
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_riscv64_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_RISCV64_FCVTWS
            return true
        }
        OP_CVT32_FTO64 => {
            v.op = OP_RISCV64_FCVTLS
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_RISCV64_FCVTDS
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP_RISCV64_FCVTSW
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP_RISCV64_FCVTDW
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP_RISCV64_FCVTWD
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_RISCV64_FCVTSD
            return true
        }
        OP_CVT64_FTO64 => {
            v.op = OP_RISCV64_FCVTLD
            return true
        }
        OP_CVT64TO32_F => {
            v.op = OP_RISCV64_FCVTSL
            return true
        }
        OP_CVT64TO64_F => {
            v.op = OP_RISCV64_FCVTDL
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_riscv64_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_riscv64_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_riscv64_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_RISCV64_FDIVS
            return true
        }
        OP_DIV32U => {
            v.op = OP_RISCV64_DIVUW
            return true
        }
        OP_DIV64 => {
            return rewrite_value_riscv64_op_div64(v)
        }
        OP_DIV64_F => {
            v.op = OP_RISCV64_FDIVD
            return true
        }
        OP_DIV64U => {
            v.op = OP_RISCV64_DIVU
            return true
        }
        OP_DIV8 => {
            return rewrite_value_riscv64_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_riscv64_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value_riscv64_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_riscv64_op_eq32(v)
        }
        OP_EQ32_F => {
            v.op = OP_RISCV64_FEQS
            return true
        }
        OP_EQ64 => {
            return rewrite_value_riscv64_op_eq64(v)
        }
        OP_EQ64_F => {
            v.op = OP_RISCV64_FEQD
            return true
        }
        OP_EQ8 => {
            return rewrite_value_riscv64_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_riscv64_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_riscv64_op_eq_ptr(v)
        }
        OP_FMA => {
            v.op = OP_RISCV64_FMADDD
            return true
        }
        OP_GET_CALLER_PC => {
            v.op = OP_RISCV64_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_RISCV64_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_RISCV64_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_HMUL32 => {
            return rewrite_value_riscv64_op_hmul32(v)
        }
        OP_HMUL32U => {
            return rewrite_value_riscv64_op_hmul32u(v)
        }
        OP_HMUL64 => {
            v.op = OP_RISCV64_MULH
            return true
        }
        OP_HMUL64U => {
            v.op = OP_RISCV64_MULHU
            return true
        }
        OP_INTER_CALL => {
            v.op = OP_RISCV64_CAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            v.op = OP_LESS64_U
            return true
        }
        OP_IS_NON_NIL => {
            v.op = OP_RISCV64_SNEZ
            return true
        }
        OP_IS_SLICE_IN_BOUNDS => {
            v.op = OP_LEQ64_U
            return true
        }
        OP_LEQ16 => {
            return rewrite_value_riscv64_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_riscv64_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_riscv64_op_leq32(v)
        }
        OP_LEQ32_F => {
            v.op = OP_RISCV64_FLES
            return true
        }
        OP_LEQ32_U => {
            return rewrite_value_riscv64_op_leq32_u(v)
        }
        OP_LEQ64 => {
            return rewrite_value_riscv64_op_leq64(v)
        }
        OP_LEQ64_F => {
            v.op = OP_RISCV64_FLED
            return true
        }
        OP_LEQ64_U => {
            return rewrite_value_riscv64_op_leq64_u(v)
        }
        OP_LEQ8 => {
            return rewrite_value_riscv64_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_riscv64_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_riscv64_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_riscv64_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_riscv64_op_less32(v)
        }
        OP_LESS32_F => {
            v.op = OP_RISCV64_FLTS
            return true
        }
        OP_LESS32_U => {
            return rewrite_value_riscv64_op_less32_u(v)
        }
        OP_LESS64 => {
            v.op = OP_RISCV64_SLT
            return true
        }
        OP_LESS64_F => {
            v.op = OP_RISCV64_FLTD
            return true
        }
        OP_LESS64_U => {
            v.op = OP_RISCV64_SLTU
            return true
        }
        OP_LESS8 => {
            return rewrite_value_riscv64_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_riscv64_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_riscv64_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_riscv64_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value_riscv64_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_riscv64_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value_riscv64_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value_riscv64_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_riscv64_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_riscv64_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value_riscv64_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value_riscv64_op_lsh32x8(v)
        }
        OP_LSH64X16 => {
            return rewrite_value_riscv64_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_value_riscv64_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_value_riscv64_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_value_riscv64_op_lsh64x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_riscv64_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_riscv64_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value_riscv64_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value_riscv64_op_lsh8x8(v)
        }
        OP_MAX32_F => {
            v.op = OP_RISCV64_LOWERED_FMAXS
            return true
        }
        OP_MAX64 => {
            return rewrite_value_riscv64_op_max64(v)
        }
        OP_MAX64_F => {
            v.op = OP_RISCV64_LOWERED_FMAXD
            return true
        }
        OP_MAX64U => {
            return rewrite_value_riscv64_op_max64u(v)
        }
        OP_MIN32_F => {
            v.op = OP_RISCV64_LOWERED_FMINS
            return true
        }
        OP_MIN64 => {
            return rewrite_value_riscv64_op_min64(v)
        }
        OP_MIN64_F => {
            v.op = OP_RISCV64_LOWERED_FMIND
            return true
        }
        OP_MIN64U => {
            return rewrite_value_riscv64_op_min64u(v)
        }
        OP_MOD16 => {
            return rewrite_value_riscv64_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_riscv64_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_riscv64_op_mod32(v)
        }
        OP_MOD32U => {
            v.op = OP_RISCV64_REMUW
            return true
        }
        OP_MOD64 => {
            return rewrite_value_riscv64_op_mod64(v)
        }
        OP_MOD64U => {
            v.op = OP_RISCV64_REMU
            return true
        }
        OP_MOD8 => {
            return rewrite_value_riscv64_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_riscv64_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_riscv64_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_RISCV64_MULW
            return true
        }
        OP_MUL32 => {
            v.op = OP_RISCV64_MULW
            return true
        }
        OP_MUL32_F => {
            v.op = OP_RISCV64_FMULS
            return true
        }
        OP_MUL64 => {
            v.op = OP_RISCV64_MUL
            return true
        }
        OP_MUL64_F => {
            v.op = OP_RISCV64_FMULD
            return true
        }
        OP_MUL64UHILO => {
            v.op = OP_RISCV64_LOWERED_MULUHILO
            return true
        }
        OP_MUL64UOVER => {
            v.op = OP_RISCV64_LOWERED_MULUOVER
            return true
        }
        OP_MUL8 => {
            v.op = OP_RISCV64_MULW
            return true
        }
        OP_NEG16 => {
            v.op = OP_RISCV64_NEG
            return true
        }
        OP_NEG32 => {
            v.op = OP_RISCV64_NEG
            return true
        }
        OP_NEG32_F => {
            v.op = OP_RISCV64_FNEGS
            return true
        }
        OP_NEG64 => {
            v.op = OP_RISCV64_NEG
            return true
        }
        OP_NEG64_F => {
            v.op = OP_RISCV64_FNEGD
            return true
        }
        OP_NEG8 => {
            v.op = OP_RISCV64_NEG
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_riscv64_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_riscv64_op_neq32(v)
        }
        OP_NEQ32_F => {
            v.op = OP_RISCV64_FNES
            return true
        }
        OP_NEQ64 => {
            return rewrite_value_riscv64_op_neq64(v)
        }
        OP_NEQ64_F => {
            v.op = OP_RISCV64_FNED
            return true
        }
        OP_NEQ8 => {
            return rewrite_value_riscv64_op_neq8(v)
        }
        OP_NEQ_B => {
            return rewrite_value_riscv64_op_neq_b(v)
        }
        OP_NEQ_PTR => {
            return rewrite_value_riscv64_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_RISCV64_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            v.op = OP_RISCV64_SEQZ
            return true
        }
        OP_OFF_PTR => {
            return rewrite_value_riscv64_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP_RISCV64_OR
            return true
        }
        OP_OR32 => {
            v.op = OP_RISCV64_OR
            return true
        }
        OP_OR64 => {
            v.op = OP_RISCV64_OR
            return true
        }
        OP_OR8 => {
            v.op = OP_RISCV64_OR
            return true
        }
        OP_OR_B => {
            v.op = OP_RISCV64_OR
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_RISCV64_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_POP_COUNT16 => {
            return rewrite_value_riscv64_op_pop_count16(v)
        }
        OP_POP_COUNT32 => {
            v.op = OP_RISCV64_CPOPW
            return true
        }
        OP_POP_COUNT64 => {
            v.op = OP_RISCV64_CPOP
            return true
        }
        OP_POP_COUNT8 => {
            return rewrite_value_riscv64_op_pop_count8(v)
        }
        OP_PUB_BARRIER => {
            v.op = OP_RISCV64_LOWERED_PUB_BARRIER
            return true
        }
        OP_RISCV64_ADD => {
            return rewrite_value_riscv64_op_riscv64_add(v)
        }
        OP_RISCV64_ADDI => {
            return rewrite_value_riscv64_op_riscv64_addi(v)
        }
        OP_RISCV64_AND => {
            return rewrite_value_riscv64_op_riscv64_and(v)
        }
        OP_RISCV64_ANDI => {
            return rewrite_value_riscv64_op_riscv64_andi(v)
        }
        OP_RISCV64_CZEROEQZ => {
            return rewrite_value_riscv64_op_riscv64_czeroeqz(v)
        }
        OP_RISCV64_CZERONEZ => {
            return rewrite_value_riscv64_op_riscv64_czeronez(v)
        }
        OP_RISCV64_FADDD => {
            return rewrite_value_riscv64_op_riscv64_faddd(v)
        }
        OP_RISCV64_FADDS => {
            return rewrite_value_riscv64_op_riscv64_fadds(v)
        }
        OP_RISCV64_FCVTSD => {
            return rewrite_value_riscv64_op_riscv64_fcvtsd(v)
        }
        OP_RISCV64_FEQD => {
            return rewrite_value_riscv64_op_riscv64_feqd(v)
        }
        OP_RISCV64_FLED => {
            return rewrite_value_riscv64_op_riscv64_fled(v)
        }
        OP_RISCV64_FLTD => {
            return rewrite_value_riscv64_op_riscv64_fltd(v)
        }
        OP_RISCV64_FMADDD => {
            return rewrite_value_riscv64_op_riscv64_fmaddd(v)
        }
        OP_RISCV64_FMADDS => {
            return rewrite_value_riscv64_op_riscv64_fmadds(v)
        }
        OP_RISCV64_FMOV_DLOAD => {
            return rewrite_value_riscv64_op_riscv64_fmov_dload(v)
        }
        OP_RISCV64_FMOV_DSTORE => {
            return rewrite_value_riscv64_op_riscv64_fmov_dstore(v)
        }
        OP_RISCV64_FMOV_WLOAD => {
            return rewrite_value_riscv64_op_riscv64_fmov_wload(v)
        }
        OP_RISCV64_FMOV_WSTORE => {
            return rewrite_value_riscv64_op_riscv64_fmov_wstore(v)
        }
        OP_RISCV64_FMSUBD => {
            return rewrite_value_riscv64_op_riscv64_fmsubd(v)
        }
        OP_RISCV64_FMSUBS => {
            return rewrite_value_riscv64_op_riscv64_fmsubs(v)
        }
        OP_RISCV64_FNED => {
            return rewrite_value_riscv64_op_riscv64_fned(v)
        }
        OP_RISCV64_FNMADDD => {
            return rewrite_value_riscv64_op_riscv64_fnmaddd(v)
        }
        OP_RISCV64_FNMADDS => {
            return rewrite_value_riscv64_op_riscv64_fnmadds(v)
        }
        OP_RISCV64_FNMSUBD => {
            return rewrite_value_riscv64_op_riscv64_fnmsubd(v)
        }
        OP_RISCV64_FNMSUBS => {
            return rewrite_value_riscv64_op_riscv64_fnmsubs(v)
        }
        OP_RISCV64_FSUBD => {
            return rewrite_value_riscv64_op_riscv64_fsubd(v)
        }
        OP_RISCV64_FSUBS => {
            return rewrite_value_riscv64_op_riscv64_fsubs(v)
        }
        OP_RISCV64_LOWERED_PANIC_BOUNDS_CR => {
            return rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_cr(v)
        }
        OP_RISCV64_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_rc(v)
        }
        OP_RISCV64_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_rr(v)
        }
        OP_RISCV64_MOVB_ULOAD => {
            return rewrite_value_riscv64_op_riscv64_movb_uload(v)
        }
        OP_RISCV64_MOVB_UREG => {
            return rewrite_value_riscv64_op_riscv64_movb_ureg(v)
        }
        OP_RISCV64_MOV_BLOAD => {
            return rewrite_value_riscv64_op_riscv64_mov_bload(v)
        }
        OP_RISCV64_MOV_BREG => {
            return rewrite_value_riscv64_op_riscv64_mov_breg(v)
        }
        OP_RISCV64_MOV_BSTORE => {
            return rewrite_value_riscv64_op_riscv64_mov_bstore(v)
        }
        OP_RISCV64_MOV_BSTOREZERO => {
            return rewrite_value_riscv64_op_riscv64_mov_bstorezero(v)
        }
        OP_RISCV64_MOV_DLOAD => {
            return rewrite_value_riscv64_op_riscv64_mov_dload(v)
        }
        OP_RISCV64_MOV_DNOP => {
            return rewrite_value_riscv64_op_riscv64_mov_dnop(v)
        }
        OP_RISCV64_MOV_DREG => {
            return rewrite_value_riscv64_op_riscv64_mov_dreg(v)
        }
        OP_RISCV64_MOV_DSTORE => {
            return rewrite_value_riscv64_op_riscv64_mov_dstore(v)
        }
        OP_RISCV64_MOV_DSTOREZERO => {
            return rewrite_value_riscv64_op_riscv64_mov_dstorezero(v)
        }
        OP_RISCV64_MOVH_ULOAD => {
            return rewrite_value_riscv64_op_riscv64_movh_uload(v)
        }
        OP_RISCV64_MOVH_UREG => {
            return rewrite_value_riscv64_op_riscv64_movh_ureg(v)
        }
        OP_RISCV64_MOV_HLOAD => {
            return rewrite_value_riscv64_op_riscv64_mov_hload(v)
        }
        OP_RISCV64_MOV_HREG => {
            return rewrite_value_riscv64_op_riscv64_mov_hreg(v)
        }
        OP_RISCV64_MOV_HSTORE => {
            return rewrite_value_riscv64_op_riscv64_mov_hstore(v)
        }
        OP_RISCV64_MOV_HSTOREZERO => {
            return rewrite_value_riscv64_op_riscv64_mov_hstorezero(v)
        }
        OP_RISCV64_MOVW_ULOAD => {
            return rewrite_value_riscv64_op_riscv64_movw_uload(v)
        }
        OP_RISCV64_MOVW_UREG => {
            return rewrite_value_riscv64_op_riscv64_movw_ureg(v)
        }
        OP_RISCV64_MOV_WLOAD => {
            return rewrite_value_riscv64_op_riscv64_mov_wload(v)
        }
        OP_RISCV64_MOV_WREG => {
            return rewrite_value_riscv64_op_riscv64_mov_wreg(v)
        }
        OP_RISCV64_MOV_WSTORE => {
            return rewrite_value_riscv64_op_riscv64_mov_wstore(v)
        }
        OP_RISCV64_MOV_WSTOREZERO => {
            return rewrite_value_riscv64_op_riscv64_mov_wstorezero(v)
        }
        OP_RISCV64_NEG => {
            return rewrite_value_riscv64_op_riscv64_neg(v)
        }
        OP_RISCV64_NEGW => {
            return rewrite_value_riscv64_op_riscv64_negw(v)
        }
        OP_RISCV64_OR => {
            return rewrite_value_riscv64_op_riscv64_or(v)
        }
        OP_RISCV64_ORI => {
            return rewrite_value_riscv64_op_riscv64_ori(v)
        }
        OP_RISCV64_ORN => {
            return rewrite_value_riscv64_op_riscv64_orn(v)
        }
        OP_RISCV64_ROL => {
            return rewrite_value_riscv64_op_riscv64_rol(v)
        }
        OP_RISCV64_ROLW => {
            return rewrite_value_riscv64_op_riscv64_rolw(v)
        }
        OP_RISCV64_ROR => {
            return rewrite_value_riscv64_op_riscv64_ror(v)
        }
        OP_RISCV64_RORW => {
            return rewrite_value_riscv64_op_riscv64_rorw(v)
        }
        OP_RISCV64_SEQZ => {
            return rewrite_value_riscv64_op_riscv64_seqz(v)
        }
        OP_RISCV64_SLL => {
            return rewrite_value_riscv64_op_riscv64_sll(v)
        }
        OP_RISCV64_SLLI => {
            return rewrite_value_riscv64_op_riscv64_slli(v)
        }
        OP_RISCV64_SLLW => {
            return rewrite_value_riscv64_op_riscv64_sllw(v)
        }
        OP_RISCV64_SLT => {
            return rewrite_value_riscv64_op_riscv64_slt(v)
        }
        OP_RISCV64_SLTI => {
            return rewrite_value_riscv64_op_riscv64_slti(v)
        }
        OP_RISCV64_SLTIU => {
            return rewrite_value_riscv64_op_riscv64_sltiu(v)
        }
        OP_RISCV64_SLTU => {
            return rewrite_value_riscv64_op_riscv64_sltu(v)
        }
        OP_RISCV64_SNEZ => {
            return rewrite_value_riscv64_op_riscv64_snez(v)
        }
        OP_RISCV64_SRA => {
            return rewrite_value_riscv64_op_riscv64_sra(v)
        }
        OP_RISCV64_SRAI => {
            return rewrite_value_riscv64_op_riscv64_srai(v)
        }
        OP_RISCV64_SRAW => {
            return rewrite_value_riscv64_op_riscv64_sraw(v)
        }
        OP_RISCV64_SRL => {
            return rewrite_value_riscv64_op_riscv64_srl(v)
        }
        OP_RISCV64_SRLI => {
            return rewrite_value_riscv64_op_riscv64_srli(v)
        }
        OP_RISCV64_SRLW => {
            return rewrite_value_riscv64_op_riscv64_srlw(v)
        }
        OP_RISCV64_SUB => {
            return rewrite_value_riscv64_op_riscv64_sub(v)
        }
        OP_RISCV64_SUBW => {
            return rewrite_value_riscv64_op_riscv64_subw(v)
        }
        OP_RISCV64_XOR => {
            return rewrite_value_riscv64_op_riscv64_xor(v)
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_riscv64_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            v.op = OP_RISCV64_ROLW
            return true
        }
        OP_ROTATE_LEFT64 => {
            v.op = OP_RISCV64_ROL
            return true
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_riscv64_op_rotate_left8(v)
        }
        OP_ROUND32_F => {
            v.op = OP_RISCV64_LOWERED_ROUND32_F
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_RISCV64_LOWERED_ROUND64_F
            return true
        }
        OP_RSH16_UX16 => {
            return rewrite_value_riscv64_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_riscv64_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_riscv64_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_riscv64_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_riscv64_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_riscv64_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_riscv64_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_riscv64_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_riscv64_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_riscv64_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_riscv64_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_riscv64_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_riscv64_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_riscv64_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_riscv64_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_riscv64_op_rsh32x8(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_value_riscv64_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_value_riscv64_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_value_riscv64_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_value_riscv64_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_value_riscv64_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_value_riscv64_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_value_riscv64_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_value_riscv64_op_rsh64x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_riscv64_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_riscv64_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_riscv64_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_riscv64_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_riscv64_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_riscv64_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_riscv64_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_riscv64_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value_riscv64_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_riscv64_op_select1(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_RISCV64_MOV_HREG
            return true
        }
        OP_SIGN_EXT16TO64 => {
            v.op = OP_RISCV64_MOV_HREG
            return true
        }
        OP_SIGN_EXT32TO64 => {
            v.op = OP_RISCV64_MOV_WREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_RISCV64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_RISCV64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO64 => {
            v.op = OP_RISCV64_MOV_BREG
            return true
        }
        OP_SLICEMASK => {
            return rewrite_value_riscv64_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_RISCV64_FSQRTD
            return true
        }
        OP_SQRT32 => {
            v.op = OP_RISCV64_FSQRTS
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_RISCV64_CAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_riscv64_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_RISCV64_SUB
            return true
        }
        OP_SUB32 => {
            v.op = OP_RISCV64_SUB
            return true
        }
        OP_SUB32_F => {
            v.op = OP_RISCV64_FSUBS
            return true
        }
        OP_SUB64 => {
            v.op = OP_RISCV64_SUB
            return true
        }
        OP_SUB64_F => {
            v.op = OP_RISCV64_FSUBD
            return true
        }
        OP_SUB8 => {
            v.op = OP_RISCV64_SUB
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_RISCV64_SUB
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_RISCV64_CAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_RISCV64_CAL_LTAILINTER
            return true
        }
        OP_TRUNC16TO8 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC32TO16 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC32TO8 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC64TO16 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC64TO32 => {
            v.op = OP_COPY
            return true
        }
        OP_TRUNC64TO8 => {
            v.op = OP_COPY
            return true
        }
        OP_WB => {
            v.op = OP_RISCV64_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_RISCV64_XOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_RISCV64_XOR
            return true
        }
        OP_XOR64 => {
            v.op = OP_RISCV64_XOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_RISCV64_XOR
            return true
        }
        OP_ZERO => {
            return rewrite_value_riscv64_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_RISCV64_MOVH_UREG
            return true
        }
        OP_ZERO_EXT16TO64 => {
            v.op = OP_RISCV64_MOVH_UREG
            return true
        }
        OP_ZERO_EXT32TO64 => {
            v.op = OP_RISCV64_MOVW_UREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_RISCV64_MOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_RISCV64_MOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO64 => {
            v.op = OP_RISCV64_MOVB_UREG
            return true
        }
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_addr cmd/compile/internal/ssa.rewriteValueRISCV64_OpAddr
function rewrite_value_riscv64_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_RISCV64_MO_VADDR)
        v.aux_int = int32_to_aux_int(0)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_atomic_and8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpAtomicAnd8
function rewrite_value_riscv64_op_atomic_and8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_RISCV64_LOWERED_ATOMIC_AND32)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.uintptr)
        v0.aux_int = int64_to_aux_int(~3)
        v0.add_arg(ptr)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_NOT, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLL, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_XORI, typ.u_int32)
        v3.aux_int = int64_to_aux_int(0xff)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v4.add_arg(val)
        v3.add_arg(v4)
        let mutable v5 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v5.aux_int = int64_to_aux_int(3)
        let mutable v6 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.u_int64)
        v6.aux_int = int64_to_aux_int(3)
        v6.add_arg(ptr)
        v5.add_arg(v6)
        v2.add_arg2(v3, v5)
        v1.add_arg(v2)
        v.add_arg3(v0, v1, mem)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_atomic_compare_and_swap32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpAtomicCompareAndSwap32
function rewrite_value_riscv64_op_atomic_compare_and_swap32(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let old = v_1
        let new = v_2
        let mem = v_3
        v.reset(OP_RISCV64_LOWERED_ATOMIC_CAS32)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(old)
        v.add_arg4(ptr, v0, new, mem)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_atomic_or8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpAtomicOr8
function rewrite_value_riscv64_op_atomic_or8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_RISCV64_LOWERED_ATOMIC_OR32)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.uintptr)
        v0.aux_int = int64_to_aux_int(~3)
        v0.add_arg(ptr)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_SLL, typ.u_int32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(val)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLLI, typ.u_int64)
        v3.aux_int = int64_to_aux_int(3)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.u_int64)
        v4.aux_int = int64_to_aux_int(3)
        v4.add_arg(ptr)
        v3.add_arg(v4)
        v1.add_arg2(v2, v3)
        v.add_arg3(v0, v1, mem)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_avg64u cmd/compile/internal/ssa.rewriteValueRISCV64_OpAvg64u
function rewrite_value_riscv64_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ADD, t)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_SRLI, t)
        v1.aux_int = int64_to_aux_int(1)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SRLI, t)
        v2.aux_int = int64_to_aux_int(1)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_ANDI, t)
        v3.aux_int = int64_to_aux_int(1)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_AND, t)
        v4.add_arg2(x, y)
        v3.add_arg(v4)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_bit_len16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpBitLen16
function rewrite_value_riscv64_op_bit_len16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_bit_len32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpBitLen32
function rewrite_value_riscv64_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_RISCV64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(32)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_CLZW, t)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_bit_len64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpBitLen64
function rewrite_value_riscv64_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_RISCV64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_CLZ, t)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_bit_len8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpBitLen8
function rewrite_value_riscv64_op_bit_len8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_bswap16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpBswap16
function rewrite_value_riscv64_op_bswap16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(48)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_REV8, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_bswap32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpBswap32
function rewrite_value_riscv64_op_bswap32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_REV8, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_cond_select cmd/compile/internal/ssa.rewriteValueRISCV64_OpCondSelect
function rewrite_value_riscv64_op_cond_select(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        let cond = v_2
        v.reset(OP_RISCV64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOVB_UREG, typ.u_int64)
        v1.add_arg(cond)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
        v2.add_arg2(y, v1)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_const16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpConst16
function rewrite_value_riscv64_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_const32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpConst32
function rewrite_value_riscv64_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_const64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpConst64
function rewrite_value_riscv64_op_const64(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int64(v.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_const8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpConst8
function rewrite_value_riscv64_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_const_bool cmd/compile/internal/ssa.rewriteValueRISCV64_OpConstBool
function rewrite_value_riscv64_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_bool(v.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(val) as int64)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_const_nil cmd/compile/internal/ssa.rewriteValueRISCV64_OpConstNil
function rewrite_value_riscv64_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_ctz16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpCtz16
function rewrite_value_riscv64_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_RISCV64_CTZW)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ORI, typ.u_int32)
        v0.aux_int = int64_to_aux_int(1 << 16)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_ctz8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpCtz8
function rewrite_value_riscv64_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_RISCV64_CTZW)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ORI, typ.u_int32)
        v0.aux_int = int64_to_aux_int(1 << 8)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_div16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpDiv16
function rewrite_value_riscv64_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_div16u cmd/compile/internal/ssa.rewriteValueRISCV64_OpDiv16u
function rewrite_value_riscv64_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_DIVUW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_div32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpDiv32
function rewrite_value_riscv64_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_DIVW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_div64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpDiv64
function rewrite_value_riscv64_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_DIV)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_div8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpDiv8
function rewrite_value_riscv64_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_div8u cmd/compile/internal/ssa.rewriteValueRISCV64_OpDiv8u
function rewrite_value_riscv64_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_DIVUW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_eq16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpEq16
function rewrite_value_riscv64_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_eq32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpEq32
function rewrite_value_riscv64_op_eq32(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0
                let y = v_1
                if not x.type.is_signed() {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SEQZ)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
                v1.add_arg(x)
                let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
                v2.add_arg(y)
                v0.add_arg2(v1, v2)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0
                let y = v_1
                if not (not x.type.is_signed()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SEQZ)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
                v1.add_arg(x)
                let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
                v2.add_arg(y)
                v0.add_arg2(v1, v2)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_eq64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpEq64
function rewrite_value_riscv64_op_eq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, x.type)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_eq8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpEq8
function rewrite_value_riscv64_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, x.type)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_eq_b cmd/compile/internal/ssa.rewriteValueRISCV64_OpEqB
function rewrite_value_riscv64_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_eq_ptr cmd/compile/internal/ssa.rewriteValueRISCV64_OpEqPtr
function rewrite_value_riscv64_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, typ.uintptr)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_hmul32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpHmul32
function rewrite_value_riscv64_op_hmul32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MUL, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_hmul32u cmd/compile/internal/ssa.rewriteValueRISCV64_OpHmul32u
function rewrite_value_riscv64_op_hmul32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MUL, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq16
function rewrite_value_riscv64_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS16, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq16_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq16U
function rewrite_value_riscv64_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS16_U, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq32
function rewrite_value_riscv64_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS32, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq32_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq32U
function rewrite_value_riscv64_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS32_U, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq64
function rewrite_value_riscv64_op_leq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS64, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq64_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq64U
function rewrite_value_riscv64_op_leq64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS64_U, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq8
function rewrite_value_riscv64_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS8, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_leq8_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLeq8U
function rewrite_value_riscv64_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_LESS8_U, typ.bool)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_less16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLess16
function rewrite_value_riscv64_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SLT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_less16_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLess16U
function rewrite_value_riscv64_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SLTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_less32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLess32
function rewrite_value_riscv64_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SLT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_less32_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLess32U
function rewrite_value_riscv64_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SLTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_less8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLess8
function rewrite_value_riscv64_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SLT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_less8_u cmd/compile/internal/ssa.rewriteValueRISCV64_OpLess8U
function rewrite_value_riscv64_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SLTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_load cmd/compile/internal/ssa.rewriteValueRISCV64_OpLoad
function rewrite_value_riscv64_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_boolean() {
            break
        }
        v.reset(OP_RISCV64_MOVB_ULOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is8_bit_int(t) and t.is_signed()) {
            break
        }
        v.reset(OP_RISCV64_MOV_BLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is8_bit_int(t) and not t.is_signed()) {
            break
        }
        v.reset(OP_RISCV64_MOVB_ULOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is16_bit_int(t) and t.is_signed()) {
            break
        }
        v.reset(OP_RISCV64_MOV_HLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is16_bit_int(t) and not t.is_signed()) {
            break
        }
        v.reset(OP_RISCV64_MOVH_ULOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is32_bit_int(t) and t.is_signed()) {
            break
        }
        v.reset(OP_RISCV64_MOV_WLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is32_bit_int(t) and not t.is_signed()) {
            break
        }
        v.reset(OP_RISCV64_MOVW_ULOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) or is_ptr(t)) {
            break
        }
        v.reset(OP_RISCV64_MOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not is32_bit_float(t) {
            break
        }
        v.reset(OP_RISCV64_FMOV_WLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not is64_bit_float(t) {
            break
        }
        v.reset(OP_RISCV64_FMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_local_addr cmd/compile/internal/ssa.rewriteValueRISCV64_OpLocalAddr
function rewrite_value_riscv64_op_local_addr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let mutable t = v.type
        let sym = aux_to_sym(v.aux)
        let base = v_0
        let mem = v_1
        if not t.elem().has_pointers() {
            break
        }
        v.reset(OP_RISCV64_MO_VADDR)
        v.aux = sym_to_aux(sym)
        let mutable v0 = b.new_value0(v.pos, OP_S_PANCHORED, typ.uintptr)
        v0.add_arg2(base, mem)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let sym = aux_to_sym(v.aux)
        let base = v_0
        if not (not t.elem().has_pointers()) {
            break
        }
        v.reset(OP_RISCV64_MO_VADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh16x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh16x16
function rewrite_value_riscv64_op_lsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh16x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh16x32
function rewrite_value_riscv64_op_lsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh16x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh16x64
function rewrite_value_riscv64_op_lsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh16x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh16x8
function rewrite_value_riscv64_op_lsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh32x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh32x16
function rewrite_value_riscv64_op_lsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh32x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh32x32
function rewrite_value_riscv64_op_lsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh32x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh32x64
function rewrite_value_riscv64_op_lsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh32x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh32x8
function rewrite_value_riscv64_op_lsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh64x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh64x16
function rewrite_value_riscv64_op_lsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh64x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh64x32
function rewrite_value_riscv64_op_lsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh64x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh64x64
function rewrite_value_riscv64_op_lsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh64x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh64x8
function rewrite_value_riscv64_op_lsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh8x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh8x16
function rewrite_value_riscv64_op_lsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh8x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh8x32
function rewrite_value_riscv64_op_lsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh8x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh8x64
function rewrite_value_riscv64_op_lsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_lsh8x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpLsh8x8
function rewrite_value_riscv64_op_lsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_max64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpMax64
function rewrite_value_riscv64_op_max64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goriscv64 >= 22) {
            break
        }
        v.reset(OP_RISCV64_MAX)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_max64u cmd/compile/internal/ssa.rewriteValueRISCV64_OpMax64u
function rewrite_value_riscv64_op_max64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goriscv64 >= 22) {
            break
        }
        v.reset(OP_RISCV64_MAXU)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_min64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpMin64
function rewrite_value_riscv64_op_min64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goriscv64 >= 22) {
            break
        }
        v.reset(OP_RISCV64_MIN)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_min64u cmd/compile/internal/ssa.rewriteValueRISCV64_OpMin64u
function rewrite_value_riscv64_op_min64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goriscv64 >= 22) {
            break
        }
        v.reset(OP_RISCV64_MINU)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_mod16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpMod16
function rewrite_value_riscv64_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_REMW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_mod16u cmd/compile/internal/ssa.rewriteValueRISCV64_OpMod16u
function rewrite_value_riscv64_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_REMUW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_mod32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpMod32
function rewrite_value_riscv64_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_REMW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_mod64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpMod64
function rewrite_value_riscv64_op_mod64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_REM)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_mod8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpMod8
function rewrite_value_riscv64_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_REMW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_mod8u cmd/compile/internal/ssa.rewriteValueRISCV64_OpMod8u
function rewrite_value_riscv64_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_REMUW)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_move cmd/compile/internal/ssa.rewriteValueRISCV64_OpMove
function rewrite_value_riscv64_op_move(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.copy_of(mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v0.aux_int = int32_to_aux_int(1)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_WLOAD, typ.int32)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v2.aux_int = int32_to_aux_int(2)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(1)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v4.aux_int = int32_to_aux_int(1)
        v4.add_arg2(src, mem)
        let mutable v5 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        let mutable v6 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v6.add_arg2(src, mem)
        v5.add_arg3(dst, v6, mem)
        v3.add_arg3(dst, v4, v5)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 8 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DLOAD, typ.int64)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_WLOAD, typ.int32)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_WLOAD, typ.int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v0.aux_int = int32_to_aux_int(6)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v2.aux_int = int32_to_aux_int(4)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v3.aux_int = int32_to_aux_int(2)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v4.aux_int = int32_to_aux_int(2)
        v4.add_arg2(src, mem)
        let mutable v5 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        let mutable v6 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v6.add_arg2(src, mem)
        v5.add_arg3(dst, v6, mem)
        v3.add_arg3(dst, v4, v5)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v2.aux_int = int32_to_aux_int(1)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_MOV_BLOAD, typ.int8)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v2.aux_int = int32_to_aux_int(2)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_MOV_HLOAD, typ.int16)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 0 and s <= 3 * 8 * move_size(t.alignment(), config) and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_RISCV64_LOWERED_MOVE)
        v.aux_int = int64_to_aux_int(s)
        v.aux = int64_to_aux(t.alignment())
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 3 * 8 * move_size(t.alignment(), config) and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_RISCV64_LOWERED_MOVE_LOOP)
        v.aux_int = int64_to_aux_int(s)
        v.aux = int64_to_aux(t.alignment())
        v.add_arg3(dst, src, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_neq16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpNeq16
function rewrite_value_riscv64_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_EQ16, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_neq32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpNeq32
function rewrite_value_riscv64_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_EQ32, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_neq64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpNeq64
function rewrite_value_riscv64_op_neq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_EQ64, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_neq8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpNeq8
function rewrite_value_riscv64_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_EQ8, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_neq_b cmd/compile/internal/ssa.rewriteValueRISCV64_OpNeqB
function rewrite_value_riscv64_op_neq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_neq_ptr cmd/compile/internal/ssa.rewriteValueRISCV64_OpNeqPtr
function rewrite_value_riscv64_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_NOT)
        let mutable v0 = b.new_value0(v.pos, OP_EQ_PTR, typ.bool)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_off_ptr cmd/compile/internal/ssa.rewriteValueRISCV64_OpOffPtr
function rewrite_value_riscv64_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if ptr.op != OP_SP or not is32_bit(off) {
            break
        }
        v.reset(OP_RISCV64_MO_VADDR)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if not is32_bit(off) {
            break
        }
        v.reset(OP_RISCV64_ADDI)
        v.aux_int = int64_to_aux_int(off)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_RISCV64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(off)
        v.add_arg2(v0, ptr)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_pop_count16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpPopCount16
function rewrite_value_riscv64_op_pop_count16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_RISCV64_CPOP)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_pop_count8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpPopCount8
function rewrite_value_riscv64_op_pop_count8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_RISCV64_CPOP)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_riscv64_add cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ADD
function rewrite_value_riscv64_op_riscv64_add(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_0.type
                let val = aux_int_to_int64(v_0.aux_int)
                let x = v_1
                if not (is32_bit(val) and not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_ADDI)
                v.aux_int = int64_to_aux_int(val)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_NEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_RISCV64_SUB)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_SLLI or aux_int_to_int64(v_0.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                if not (buildcfg::goriscv64 >= 22) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SH1_ADD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_SLLI or aux_int_to_int64(v_0.aux_int) != 2 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                if not (buildcfg::goriscv64 >= 22) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SH2_ADD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_SLLI or aux_int_to_int64(v_0.aux_int) != 3 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                let y = v_1
                if not (buildcfg::goriscv64 >= 22) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SH3_ADD)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_addi cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ADDI
function rewrite_value_riscv64_op_riscv64_addi(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        if not is32_bit(c + (d as int64)) {
            break
        }
        v.reset(OP_RISCV64_MO_VADDR)
        v.aux_int = int32_to_aux_int((c as int32) + d)
        v.aux = sym_to_aux(s)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        if not is32_bit(x + y) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(x + y)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        let z = v_0.args[0]
        if not is32_bit(x + y) {
            break
        }
        v.reset(OP_RISCV64_ADDI)
        v.aux_int = int64_to_aux_int(x + y)
        v.add_arg(z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_and cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64AND
function rewrite_value_riscv64_op_riscv64_and(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let val = aux_int_to_int64(v_0.aux_int)
                let x = v_1
                if not is32_bit(val) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_ANDI)
                v.aux_int = int64_to_aux_int(val)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_andi cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ANDI
function rewrite_value_riscv64_op_riscv64_andi(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != -1 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(x & y)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        let z = v_0.args[0]
        v.reset(OP_RISCV64_ANDI)
        v.aux_int = int64_to_aux_int(x & y)
        v.add_arg(z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_czeroeqz cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64CZEROEQZ
function rewrite_value_riscv64_op_riscv64_czeroeqz(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_SNEZ {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_CZEROEQZ)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_SEQZ {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_CZERONEZ)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_NEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_CZEROEQZ)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_czeronez cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64CZERONEZ
function rewrite_value_riscv64_op_riscv64_czeronez(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_SNEZ {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_CZERONEZ)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_SEQZ {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_CZEROEQZ)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_NEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_CZERONEZ)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_faddd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FADDD
function rewrite_value_riscv64_op_riscv64_faddd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable a = v_0
                if v_1.op != OP_RISCV64_FMULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not a.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FMADDD)
                v.add_arg3(x, y, a)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fadds cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FADDS
function rewrite_value_riscv64_op_riscv64_fadds(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable a = v_0
                if v_1.op != OP_RISCV64_FMULS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                let x = v_1.args[0]
                if not a.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FMADDS)
                v.add_arg3(x, y, a)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fcvtsd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FCVTSD
function rewrite_value_riscv64_op_riscv64_fcvtsd(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_RISCV64_FABSD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_RISCV64_FCVTDS {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_RISCV64_FABSS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_FSQRTD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_RISCV64_FCVTDS {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_RISCV64_FSQRTS)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_feqd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FEQD
function rewrite_value_riscv64_op_riscv64_feqd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != math::inf(-1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_ANDI)
                v.aux_int = int64_to_aux_int(0b00_0000_0001)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
                v0.add_arg(x)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != math::inf(1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SNEZ)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int(0b00_1000_0000)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fled cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FLED
function rewrite_value_riscv64_op_riscv64_fled(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_0.aux_int) != -math::MAX_FLOAT64 {
            break
        }
        let x = v_1
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_1111_1110)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != math::MAX_FLOAT64 {
            break
        }
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_0111_1111)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_0.aux_int) != +0x1p-1022 {
            break
        }
        let x = v_1
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_1100_0000)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != -0x1p-1022 {
            break
        }
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_0000_0011)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fltd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FLTD
function rewrite_value_riscv64_op_riscv64_fltd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != -math::MAX_FLOAT64 {
            break
        }
        v.reset(OP_RISCV64_ANDI)
        v.aux_int = int64_to_aux_int(0b00_0000_0001)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_0.aux_int) != math::MAX_FLOAT64 {
            break
        }
        let x = v_1
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_1000_0000)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != +0x1p-1022 {
            break
        }
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_0011_1111)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_0.aux_int) != -0x1p-1022 {
            break
        }
        let x = v_1
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int(0b00_1111_1100)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmaddd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMADDD
function rewrite_value_riscv64_op_riscv64_fmaddd(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FNMSUBD)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGD {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FMSUBD)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmadds cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMADDS
function rewrite_value_riscv64_op_riscv64_fmadds(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FNMSUBS)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGS {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FMSUBS)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmov_dload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMOVDload
function rewrite_value_riscv64_op_riscv64_fmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_FMVDX)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmov_dstore cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMOVDstore
function rewrite_value_riscv64_op_riscv64_fmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmov_wload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMOVWload
function rewrite_value_riscv64_op_riscv64_fmov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_FMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_FMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_FMVSX)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmov_wstore cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMOVWstore
function rewrite_value_riscv64_op_riscv64_fmov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_FMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_FMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmsubd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMSUBD
function rewrite_value_riscv64_op_riscv64_fmsubd(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FNMADDD)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGD {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FMADDD)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fmsubs cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FMSUBS
function rewrite_value_riscv64_op_riscv64_fmsubs(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FNMADDS)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGS {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FMADDS)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fned cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FNED
function rewrite_value_riscv64_op_riscv64_fned(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != math::inf(-1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SEQZ)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int(0b00_0000_0001)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_RISCV64_FMOV_DCONST or aux_int_to_float64(v_1.aux_int) != math::inf(1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SEQZ)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int(0b00_1000_0000)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                v.add_arg(v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fnmaddd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FNMADDD
function rewrite_value_riscv64_op_riscv64_fnmaddd(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FMSUBD)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGD {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FNMSUBD)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fnmadds cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FNMADDS
function rewrite_value_riscv64_op_riscv64_fnmadds(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FMSUBS)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGS {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FNMSUBS)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fnmsubd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FNMSUBD
function rewrite_value_riscv64_op_riscv64_fnmsubd(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FMADDD)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGD {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FNMADDD)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fnmsubs cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FNMSUBS
function rewrite_value_riscv64_op_riscv64_fnmsubs(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let neg = v_0
                if neg.op != OP_RISCV64_FNEGS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = neg.args[0]
                let y = v_1
                let z = v_2
                if not (neg.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_FMADDS)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        let y = v_1
        let neg = v_2
        if neg.op != OP_RISCV64_FNEGS {
            break
        }
        let z = neg.args[0]
        if not (neg.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_FNMADDS)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fsubd cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FSUBD
function rewrite_value_riscv64_op_riscv64_fsubd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable a = v_0
        if v_1.op != OP_RISCV64_FMULD {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_RISCV64_FNMSUBD)
        v.add_arg3(x, y, a)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_FMULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable a = v_1
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_RISCV64_FMSUBD)
        v.add_arg3(x, y, a)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_fsubs cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64FSUBS
function rewrite_value_riscv64_op_riscv64_fsubs(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable a = v_0
        if v_1.op != OP_RISCV64_FMULS {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_RISCV64_FNMSUBS)
        v.add_arg3(x, y, a)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_FMULS {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable a = v_1
        if not a.block.func.use_fma(v) {
            break
        }
        v.reset(OP_RISCV64_FMSUBS)
        v.add_arg3(x, y, a)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_cr cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64LoweredPanicBoundsCR
function rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_cr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_RISCV64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: p.c, cy: c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64LoweredPanicBoundsRC
function rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_RISCV64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64LoweredPanicBoundsRR
function rewrite_value_riscv64_op_riscv64_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        v.reset(OP_RISCV64_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_RISCV64_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_movb_uload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVBUload
function rewrite_value_riscv64_op_riscv64_movb_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_BSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOVB_UREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_movb_ureg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVBUreg
function rewrite_value_riscv64_op_riscv64_movb_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FLES {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FLTS {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FEQS {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FNES {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FLED {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FLTD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FEQD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_FNED {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_SEQZ {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_SNEZ {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_SLT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_SLTU {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as uint8 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c < 0) {
            break
        }
        v.reset(OP_RISCV64_ANDI)
        v.aux_int = int64_to_aux_int(c as uint8 as int64)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint8 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_SELECT0 {
            break
        }
        let x_0 = x.args[0]
        if x_0.op != OP_RISCV64_LOWERED_ATOMIC_LOAD8 {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_SELECT0 {
            break
        }
        let x_0 = x.args[0]
        if x_0.op != OP_RISCV64_LOWERED_ATOMIC_CAS32 {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_SELECT0 {
            break
        }
        let x_0 = x.args[0]
        if x_0.op != OP_RISCV64_LOWERED_ATOMIC_CAS64 {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_RISCV64_MOV_BLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_RISCV64_MOVB_ULOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_bload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVBload
function rewrite_value_riscv64_op_riscv64_mov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_BSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOV_BREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_breg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVBreg
function rewrite_value_riscv64_op_riscv64_mov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as int8 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int8 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_BLOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_BREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_RISCV64_MOVB_ULOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_RISCV64_MOV_BLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_bstore cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVBstore
function rewrite_value_riscv64_op_riscv64_mov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOVB_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_bstorezero cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVBstorezero
function rewrite_value_riscv64_op_riscv64_mov_bstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_dload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVDload
function rewrite_value_riscv64_op_riscv64_mov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_FMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_FMVXD)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_dnop cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVDnop
function rewrite_value_riscv64_op_riscv64_mov_dnop(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_dreg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVDreg
function rewrite_value_riscv64_op_riscv64_mov_dreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_MOV_DNOP)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_dstore cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVDstore
function rewrite_value_riscv64_op_riscv64_mov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_RISCV64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_dstorezero cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVDstorezero
function rewrite_value_riscv64_op_riscv64_mov_dstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_movh_uload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVHUload
function rewrite_value_riscv64_op_riscv64_movh_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_HSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOVH_UREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_movh_ureg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVHUreg
function rewrite_value_riscv64_op_riscv64_movh_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as uint16 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c < 0) {
            break
        }
        v.reset(OP_RISCV64_ANDI)
        v.aux_int = int64_to_aux_int(c as uint16 as int64)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint16 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVH_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVH_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_RISCV64_MOV_HLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_RISCV64_MOVH_ULOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_hload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVHload
function rewrite_value_riscv64_op_riscv64_mov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_HSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOV_HREG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_hreg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVHreg
function rewrite_value_riscv64_op_riscv64_mov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as int16 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int16 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_BLOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_HLOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_BREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_HREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_RISCV64_MOVH_ULOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_RISCV64_MOV_HLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_hstore cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVHstore
function rewrite_value_riscv64_op_riscv64_mov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_RISCV64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_hstorezero cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVHstorezero
function rewrite_value_riscv64_op_riscv64_mov_hstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_movw_uload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVWUload
function rewrite_value_riscv64_op_riscv64_movw_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOVW_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_FMOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOVW_UREG)
        let mutable v0 = b.new_value0(v_1.pos, OP_RISCV64_FMVXS, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_movw_ureg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVWUreg
function rewrite_value_riscv64_op_riscv64_movw_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as uint32 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c < 0) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(c as uint32 as int64)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint32 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVH_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVW_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVH_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVW_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_RISCV64_MOV_WLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_RISCV64_MOVW_ULOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_wload cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVWload
function rewrite_value_riscv64_op_riscv64_mov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_MOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_RISCV64_FMOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_RISCV64_FMVXS)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_wreg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVWreg
function rewrite_value_riscv64_op_riscv64_mov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as int32 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_NEG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_NEGW)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int32 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_BLOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_HLOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVH_ULOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_WLOAD {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_ADDIW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_SUBW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_NEGW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_MULW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_DIVW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_DIVUW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_REMW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_REMUW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_ROLW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_RORW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_RISCV64_RORIW or not (x.type.size() == 8 or (x.type.size() == 4 and x.type.is_signed())) {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_BREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOVB_UREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_HREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_RISCV64_MOV_WREG {
            break
        }
        v.reset(OP_RISCV64_MOV_DREG)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_RISCV64_MOVW_ULOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_RISCV64_MOV_WLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_wstore cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVWstore
function rewrite_value_riscv64_op_riscv64_mov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_RISCV64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_RISCV64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_mov_wstorezero cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64MOVWstorezero
function rewrite_value_riscv64_op_riscv64_mov_wstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_MO_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (base.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_RISCV64_ADDI {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + off2) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_neg cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64NEG
function rewrite_value_riscv64_op_riscv64_neg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_RISCV64_SUB {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SUB)
        v.add_arg2(y, x)
        return true
    }
    loop {
        let t = v.type
        let s = v_0
        if s.op != OP_RISCV64_ADDI {
            break
        }
        let val = aux_int_to_int64(s.aux_int)
        let s_0 = s.args[0]
        if s_0.op != OP_RISCV64_SUB {
            break
        }
        let y = s_0.args[1]
        let x = s_0.args[0]
        if not (s.uses == 1 and is32_bit(-val)) {
            break
        }
        v.reset(OP_RISCV64_ADDI)
        v.aux_int = int64_to_aux_int(-val)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, t)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_NEG {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    loop {
        let s = v_0
        if s.op != OP_RISCV64_ADDI {
            break
        }
        let val = aux_int_to_int64(s.aux_int)
        let s_0 = s.args[0]
        if s_0.op != OP_RISCV64_NEG {
            break
        }
        let x = s_0.args[0]
        if not (s.uses == 1 and is32_bit(-val)) {
            break
        }
        v.reset(OP_RISCV64_ADDI)
        v.aux_int = int64_to_aux_int(-val)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_negw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64NEGW
function rewrite_value_riscv64_op_riscv64_negw(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int((-x) as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_or cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64OR
function rewrite_value_riscv64_op_riscv64_or(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let val = aux_int_to_int64(v_0.aux_int)
                let x = v_1
                if not is32_bit(val) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_ORI)
                v.aux_int = int64_to_aux_int(val)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_ADD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1_0.args[1]
                let mutable v_1_0_0 = v_1_0.args[0]
                let mutable v_1_0_1 = v_1_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if x != v_1_0_0 {
                            (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                            continue
                        }
                        let y = v_1_0_1
                        if cond != v_1.args[1] {
                            (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                            continue
                        }
                        v.reset(OP_RISCV64_ADD)
                        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                        v0.add_arg2(y, cond)
                        v.add_arg2(x, v0)
                        return true
                        (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_SUB {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1_0.args[1]
                if x != v_1_0.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SUB)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                v0.add_arg2(y, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_OR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1_0.args[1]
                let mutable v_1_0_0 = v_1_0.args[0]
                let mutable v_1_0_1 = v_1_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if x != v_1_0_0 {
                            (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                            continue
                        }
                        let y = v_1_0_1
                        if cond != v_1.args[1] {
                            (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                            continue
                        }
                        v.reset(OP_RISCV64_OR)
                        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                        v0.add_arg2(y, cond)
                        v.add_arg2(x, v0)
                        return true
                        (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_XOR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1_0.args[1]
                let mutable v_1_0_0 = v_1_0.args[0]
                let mutable v_1_0_1 = v_1_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if x != v_1_0_0 {
                            (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                            continue
                        }
                        let y = v_1_0_1
                        if cond != v_1.args[1] {
                            (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                            continue
                        }
                        v.reset(OP_RISCV64_XOR)
                        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                        v0.add_arg2(y, cond)
                        v.add_arg2(x, v0)
                        return true
                        (i1, v_1_0_0, v_1_0_1) = (i1 + 1, v_1_0_1, v_1_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_SUBW {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1_0.args[1]
                if x != v_1_0.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SUBW)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                v0.add_arg2(y, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_ADD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let x = v_0_0_0
                        let y = v_0_0_1
                        if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        _ = v_1.args[1]
                        if x != v_1.args[0] or cond != v_1.args[1] {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        v.reset(OP_RISCV64_ADD)
                        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                        v0.add_arg2(y, cond)
                        v.add_arg2(x, v0)
                        return true
                        (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_SUB {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_0_0.args[1]
                let x = v_0_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                if x != v_1.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SUB)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                v0.add_arg2(y, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_OR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let x = v_0_0_0
                        let y = v_0_0_1
                        if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        _ = v_1.args[1]
                        if x != v_1.args[0] or cond != v_1.args[1] {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        v.reset(OP_RISCV64_OR)
                        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                        v0.add_arg2(y, cond)
                        v.add_arg2(x, v0)
                        return true
                        (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_XOR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let x = v_0_0_0
                        let y = v_0_0_1
                        if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        _ = v_1.args[1]
                        if x != v_1.args[0] or cond != v_1.args[1] {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        v.reset(OP_RISCV64_XOR)
                        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                        v0.add_arg2(y, cond)
                        v.add_arg2(x, v0)
                        return true
                        (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_SUBW {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_0_0.args[1]
                let x = v_0_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                if x != v_1.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_SUBW)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                v0.add_arg2(y, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if x.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let cond = x.args[1]
                let z = x.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let y = v_1.args[0]
                if y.op != OP_RISCV64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable y_0 = y.args[0]
                let mutable y_1 = y.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if z != y_0 or cond != v_1.args[1] {
                            (i1, y_0, y_1) = (i1 + 1, y_1, y_0)
                            continue
                        }
                        v.reset(OP_RISCV64_OR)
                        v.add_arg2(y, x)
                        return true
                        (i1, y_0, y_1) = (i1 + 1, y_1, y_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if x.op != OP_RISCV64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable x_0 = x.args[0]
                let mutable x_1 = x.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let z = x_0
                        let y = v_1
                        if y.op != OP_RISCV64_CZERONEZ {
                            (i1, x_0, x_1) = (i1 + 1, x_1, x_0)
                            continue
                        }
                        _ = y.args[1]
                        if z != y.args[0] or cond != y.args[1] {
                            (i1, x_0, x_1) = (i1 + 1, x_1, x_0)
                            continue
                        }
                        v.reset(OP_RISCV64_OR)
                        v.add_arg2(x, y)
                        return true
                        (i1, x_0, x_1) = (i1 + 1, x_1, x_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if x.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let cond = x.args[1]
                let z = x.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let y = v_1.args[0]
                if y.op != OP_RISCV64_ANDI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                if z != y.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_OR)
                v.add_arg2(y, x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if x.op != OP_RISCV64_ANDI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let z = x.args[0]
                let y = v_1
                if y.op != OP_RISCV64_CZERONEZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = y.args[1]
                if z != y.args[0] or cond != y.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_OR)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_ADDI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                if x != v_1_0.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_ADD)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v1.aux_int = int64_to_aux_int(c)
                v0.add_arg2(v1, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_ORI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                if x != v_1_0.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_OR)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v1.aux_int = int64_to_aux_int(c)
                v0.add_arg2(v1, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let x = v_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_RISCV64_XORI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                if x != v_1_0.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_XOR)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZERONEZ, t)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v1.aux_int = int64_to_aux_int(c)
                v0.add_arg2(v1, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_ADDI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                if x != v_1.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_ADD)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v1.aux_int = int64_to_aux_int(c)
                v0.add_arg2(v1, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_ORI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                if x != v_1.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_OR)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v1.aux_int = int64_to_aux_int(c)
                v0.add_arg2(v1, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_CZEROEQZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_0.type
                let cond = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_XORI {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_0.args[0]
                if v_1.op != OP_RISCV64_CZERONEZ or v_1.type != t {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                if x != v_1.args[0] or cond != v_1.args[1] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_XOR)
                let mutable v0 = b.new_value0(v.pos, OP_RISCV64_CZEROEQZ, t)
                let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v1.aux_int = int64_to_aux_int(c)
                v0.add_arg2(v1, cond)
                v.add_arg2(x, v0)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_ori cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ORI
function rewrite_value_riscv64_op_riscv64_ori(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != -1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(x | y)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ORI {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        let z = v_0.args[0]
        v.reset(OP_RISCV64_ORI)
        v.aux_int = int64_to_aux_int(x | y)
        v.add_arg(z)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_orn cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ORN
function rewrite_value_riscv64_op_riscv64_orn(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_rol cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ROL
function rewrite_value_riscv64_op_riscv64_rol(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_RORI)
        v.aux_int = int64_to_aux_int(-val & 63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_NEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_ROR)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_rolw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ROLW
function rewrite_value_riscv64_op_riscv64_rolw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_RORIW)
        v.aux_int = int64_to_aux_int(-val & 31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_NEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_RORW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_ror cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64ROR
function rewrite_value_riscv64_op_riscv64_ror(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_RORI)
        v.aux_int = int64_to_aux_int(val & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_rorw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64RORW
function rewrite_value_riscv64_op_riscv64_rorw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_RORIW)
        v.aux_int = int64_to_aux_int(val & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_seqz cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SEQZ
function rewrite_value_riscv64_op_riscv64_seqz(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_RISCV64_NEG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SEQZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_SEQZ {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SNEZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_SNEZ {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SEQZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_RISCV64_FCLASSD {
            break
        }
        let v_0_0_0 = v_0_0.args[0]
        if v_0_0_0.op != OP_RISCV64_FNEGD {
            break
        }
        let x = v_0_0_0.args[0]
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int((c & 0b11_0000_0000) | ((bits::reverse8(c as uint8) & 0b1111_1111) as int64))
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_RISCV64_FCLASSD {
            break
        }
        let v_0_0_0 = v_0_0.args[0]
        if v_0_0_0.op != OP_RISCV64_FABSD {
            break
        }
        let x = v_0_0_0.args[0]
        v.reset(OP_RISCV64_SEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int((c & 0b11_1111_0000) | ((bits::reverse8(c as uint8) & 0b0000_1111) as int64))
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sll cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLL
function rewrite_value_riscv64_op_riscv64_sll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_SLLI)
        v.aux_int = int64_to_aux_int(val & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_slli cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLLI
function rewrite_value_riscv64_op_riscv64_slli(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        if not is32_bit(y << (x as uint32)) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(y << (x as uint32))
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ADD {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c < t.size() * 8 - 1) {
            break
        }
        v.reset(OP_RISCV64_SLLI)
        v.aux_int = int64_to_aux_int(c + 1)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ADD {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c >= t.size() * 8 - 1) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sllw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLLW
function rewrite_value_riscv64_op_riscv64_sllw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_SLLIW)
        v.aux_int = int64_to_aux_int(val & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_slt cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLT
function rewrite_value_riscv64_op_riscv64_slt(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        if not is12_bit(val) {
            break
        }
        v.reset(OP_RISCV64_SLTI)
        v.aux_int = int64_to_aux_int(val)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_slti cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLTI
function rewrite_value_riscv64_op_riscv64_slti(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(y as int64 < x as int64))
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        if not (y >= 0 and y as int64 < x as int64) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sltiu cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLTIU
function rewrite_value_riscv64_op_riscv64_sltiu(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(y as uint64 < x as uint64))
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        if not (y >= 0 and y as uint64 < x as uint64) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_ORI {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        if not (y >= 0 and y as uint64 >= x as uint64) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sltu cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SLTU
function rewrite_value_riscv64_op_riscv64_sltu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        if not is12_bit(val) {
            break
        }
        v.reset(OP_RISCV64_SLTIU)
        v.aux_int = int64_to_aux_int(val)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_snez cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SNEZ
function rewrite_value_riscv64_op_riscv64_snez(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_RISCV64_NEG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SNEZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_SEQZ {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SEQZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_SNEZ {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_RISCV64_SNEZ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_RISCV64_FCLASSD {
            break
        }
        let v_0_0_0 = v_0_0.args[0]
        if v_0_0_0.op != OP_RISCV64_FNEGD {
            break
        }
        let x = v_0_0_0.args[0]
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int((c & 0b11_0000_0000) | ((bits::reverse8(c as uint8) & 0b1111_1111) as int64))
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_ANDI {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_RISCV64_FCLASSD {
            break
        }
        let v_0_0_0 = v_0_0.args[0]
        if v_0_0_0.op != OP_RISCV64_FABSD {
            break
        }
        let x = v_0_0_0.args[0]
        v.reset(OP_RISCV64_SNEZ)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ANDI, typ.int64)
        v0.aux_int = int64_to_aux_int((c & 0b11_1111_0000) | ((bits::reverse8(c as uint8) & 0b0000_1111) as int64))
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_FCLASSD, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sra cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SRA
function rewrite_value_riscv64_op_riscv64_sra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(val & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_srai cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SRAI
function rewrite_value_riscv64_op_riscv64_srai(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_WREG {
            break
        }
        let y = v_0.args[0]
        if not (x >= 0 and x <= 31) {
            break
        }
        v.reset(OP_RISCV64_SRAIW)
        v.aux_int = int64_to_aux_int(x)
        v.add_arg(y)
        return true
    }
    loop {
        let t = v.type
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_BREG {
            break
        }
        let y = v_0.args[0]
        if not (x >= 8) {
            break
        }
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, t)
        v0.aux_int = int64_to_aux_int(56)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_HREG {
            break
        }
        let y = v_0.args[0]
        if not (x >= 16) {
            break
        }
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLLI, t)
        v0.aux_int = int64_to_aux_int(48)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_WREG {
            break
        }
        let y = v_0.args[0]
        if not (x >= 32) {
            break
        }
        v.reset(OP_RISCV64_SRAIW)
        v.aux_int = int64_to_aux_int(31)
        v.add_arg(y)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int((y as int64) >> (x as uint32))
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sraw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SRAW
function rewrite_value_riscv64_op_riscv64_sraw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_SRAIW)
        v.aux_int = int64_to_aux_int(val & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_srl cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SRL
function rewrite_value_riscv64_op_riscv64_srl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_SRLI)
        v.aux_int = int64_to_aux_int(val & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_srli cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SRLI
function rewrite_value_riscv64_op_riscv64_srli(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVW_UREG {
            break
        }
        let y = v_0.args[0]
        if not (x >= 0 and x <= 31) {
            break
        }
        v.reset(OP_RISCV64_SRLIW)
        v.aux_int = int64_to_aux_int(x)
        v.add_arg(y)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVB_UREG {
            break
        }
        if not (x >= 8) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVH_UREG {
            break
        }
        if not (x >= 16) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOVW_UREG {
            break
        }
        if not (x >= 32) {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let y = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(((y as uint64) >> (x as uint32)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_srlw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SRLW
function rewrite_value_riscv64_op_riscv64_srlw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_RISCV64_SRLIW)
        v.aux_int = int64_to_aux_int(val & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_sub cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SUB
function rewrite_value_riscv64_op_riscv64_sub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_NEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_RISCV64_ADD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_1.aux_int)
        if not is32_bit(-val) {
            break
        }
        v.reset(OP_RISCV64_ADDI)
        v.aux_int = int64_to_aux_int(-val)
        v.add_arg(x)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_RISCV64_MOV_DCONST {
            break
        }
        let val = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not is32_bit(-val) {
            break
        }
        v.reset(OP_RISCV64_NEG)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ADDI, t)
        v0.aux_int = int64_to_aux_int(-val)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_RISCV64_NEG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_subw cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64SUBW
function rewrite_value_riscv64_op_riscv64_subw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        v.reset(OP_RISCV64_ADDIW)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_RISCV64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_RISCV64_NEGW)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_riscv64_xor cmd/compile/internal/ssa.rewriteValueRISCV64_OpRISCV64XOR
function rewrite_value_riscv64_op_riscv64_xor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_RISCV64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let val = aux_int_to_int64(v_0.aux_int)
                let x = v_1
                if not is32_bit(val) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_RISCV64_XORI)
                v.aux_int = int64_to_aux_int(val)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_RISCV64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRotateLeft16
function rewrite_value_riscv64_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ANDI, y.type)
        v1.aux_int = int64_to_aux_int(15)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_ANDI, y.type)
        v4.aux_int = int64_to_aux_int(15)
        let mutable v5 = b.new_value0(v.pos, OP_RISCV64_NEG, y.type)
        v5.add_arg(y)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRotateLeft8
function rewrite_value_riscv64_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_RISCV64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ANDI, y.type)
        v1.aux_int = int64_to_aux_int(7)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_RISCV64_ANDI, y.type)
        v4.aux_int = int64_to_aux_int(7)
        let mutable v5 = b.new_value0(v.pos, OP_RISCV64_NEG, y.type)
        v5.add_arg(y)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16Ux16
function rewrite_value_riscv64_op_rsh16_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16Ux32
function rewrite_value_riscv64_op_rsh16_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16Ux64
function rewrite_value_riscv64_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16Ux8
function rewrite_value_riscv64_op_rsh16_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG16, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16x16
function rewrite_value_riscv64_op_rsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16x32
function rewrite_value_riscv64_op_rsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16x64
function rewrite_value_riscv64_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh16x8
function rewrite_value_riscv64_op_rsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32Ux16
function rewrite_value_riscv64_op_rsh32_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRLW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32Ux32
function rewrite_value_riscv64_op_rsh32_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRLW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32Ux64
function rewrite_value_riscv64_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRLW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32Ux8
function rewrite_value_riscv64_op_rsh32_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG32, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRLW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32x16
function rewrite_value_riscv64_op_rsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32x32
function rewrite_value_riscv64_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32x64
function rewrite_value_riscv64_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh32x8
function rewrite_value_riscv64_op_rsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64Ux16
function rewrite_value_riscv64_op_rsh64_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64Ux32
function rewrite_value_riscv64_op_rsh64_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64Ux64
function rewrite_value_riscv64_op_rsh64_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64Ux8
function rewrite_value_riscv64_op_rsh64_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_NEG64, t)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64x16
function rewrite_value_riscv64_op_rsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64x32
function rewrite_value_riscv64_op_rsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64x64
function rewrite_value_riscv64_op_rsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh64x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh64x8
function rewrite_value_riscv64_op_rsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v1.aux_int = int64_to_aux_int(-1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v2.aux_int = int64_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8Ux16
function rewrite_value_riscv64_op_rsh8_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8Ux32
function rewrite_value_riscv64_op_rsh8_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8Ux64
function rewrite_value_riscv64_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8Ux8
function rewrite_value_riscv64_op_rsh8_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_AND)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_NEG8, t)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, t)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRL)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8x16
function rewrite_value_riscv64_op_rsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8x32
function rewrite_value_riscv64_op_rsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8x64
function rewrite_value_riscv64_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueRISCV64_OpRsh8x8
function rewrite_value_riscv64_op_rsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_OR, y.type)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_ADDI, y.type)
        v2.aux_int = int64_to_aux_int(-1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SLTIU, y.type)
        v3.aux_int = int64_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v2.add_arg(v3)
        v1.add_arg2(y, v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_RISCV64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_select0 cmd/compile/internal/ssa.rewriteValueRISCV64_OpSelect0
function rewrite_value_riscv64_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_ADD64CARRY {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_RISCV64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_ADD, typ.u_int64)
        v0.add_arg2(x, y)
        v.add_arg2(v0, c)
        return true
    }
    loop {
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_RISCV64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SUB, typ.u_int64)
        v0.add_arg2(x, y)
        v.add_arg2(v0, c)
        return true
    }
    loop {
        let m = v_0
        if m.op != OP_RISCV64_LOWERED_MULUHILO {
            break
        }
        let y = m.args[1]
        let x = m.args[0]
        if not (m.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_MULHU)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_select1 cmd/compile/internal/ssa.rewriteValueRISCV64_OpSelect1
function rewrite_value_riscv64_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_ADD64CARRY {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_RISCV64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLTU, typ.u_int64)
        let mutable s = b.new_value0(v.pos, OP_RISCV64_ADD, typ.u_int64)
        s.add_arg2(x, y)
        v0.add_arg2(s, x)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTU, typ.u_int64)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_ADD, typ.u_int64)
        v3.add_arg2(s, c)
        v2.add_arg2(v3, s)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_RISCV64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_SLTU, typ.u_int64)
        let mutable s = b.new_value0(v.pos, OP_RISCV64_SUB, typ.u_int64)
        s.add_arg2(x, y)
        v0.add_arg2(x, s)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_SLTU, typ.u_int64)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_SUB, typ.u_int64)
        v3.add_arg2(s, c)
        v2.add_arg2(s, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let m = v_0
        if m.op != OP_RISCV64_LOWERED_MULUHILO {
            break
        }
        let y = m.args[1]
        let x = m.args[0]
        if not (m.uses == 1) {
            break
        }
        v.reset(OP_RISCV64_MUL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_slicemask cmd/compile/internal/ssa.rewriteValueRISCV64_OpSlicemask
function rewrite_value_riscv64_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_RISCV64_SRAI)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_NEG, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_riscv64_op_store cmd/compile/internal/ssa.rewriteValueRISCV64_OpStore
function rewrite_value_riscv64_op_store(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 1) {
            break
        }
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 2) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 4 and not t.is_float()) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 8 and not t.is_float()) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 4 and t.is_float()) {
            break
        }
        v.reset(OP_RISCV64_FMOV_WSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 8 and t.is_float()) {
            break
        }
        v.reset(OP_RISCV64_FMOV_DSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_riscv64_op_zero cmd/compile/internal/ssa.rewriteValueRISCV64_OpZero
function rewrite_value_riscv64_op_zero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let mem = v_1
        v.copy_of(mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_RISCV64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(1)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v3.add_arg3(ptr, v0, mem)
        v2.add_arg3(ptr, v0, v3)
        v1.add_arg3(ptr, v0, v2)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 8 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_DSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 4 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_WSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v2.aux_int = int32_to_aux_int(2)
        let mutable v3 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v3.add_arg3(ptr, v0, mem)
        v2.add_arg3(ptr, v0, v3)
        v1.add_arg3(ptr, v0, v2)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_RISCV64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_BSTORE, types::type_mem)
        v2.add_arg3(ptr, v0, mem)
        v1.add_arg3(ptr, v0, v2)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (t.alignment() % 2 == 0) {
            break
        }
        v.reset(OP_RISCV64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(2)
        let mutable v2 = b.new_value0(v.pos, OP_RISCV64_MOV_HSTORE, types::type_mem)
        v2.add_arg3(ptr, v0, mem)
        v1.add_arg3(ptr, v0, v2)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (s <= 24 * move_size(t.alignment(), config)) {
            break
        }
        v.reset(OP_RISCV64_LOWERED_ZERO)
        v.aux_int = int64_to_aux_int(s)
        v.aux = int64_to_aux(t.alignment())
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let mem = v_1
        if not (s > 24 * move_size(t.alignment(), config)) {
            break
        }
        v.reset(OP_RISCV64_LOWERED_ZERO_LOOP)
        v.aux_int = int64_to_aux_int(s)
        v.aux = int64_to_aux(t.alignment())
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_block_riscv64 cmd/compile/internal/ssa.rewriteBlockRISCV64
function rewrite_block_riscv64(mutable b: &Block) -> boolean {
    let typ = &b.func.config.types
    when b.kind is {
        BLOCK_RISCV64_BEQ => {
            while b.controls[0].op == OP_RISCV64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_RISCV64_BEQZ, cond)
                return true
            }
            while b.controls[1].op == OP_RISCV64_MOV_DCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_RISCV64_BEQZ, cond)
                return true
            }
        }
        BLOCK_RISCV64_BEQZ => {
            while b.controls[0].op == OP_RISCV64_SEQZ {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_RISCV64_BNEZ, x)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SNEZ {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_RISCV64_BEQZ, x)
                return true
            }
            while b.controls[0].op == OP_RISCV64_NEG {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_RISCV64_BEQZ, x)
                return true
            }
            while b.controls[0].op == OP_RISCV64_FNES {
                let v_0 = b.controls[0]
                let t = v_0.type
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        let y = v_0_1
                        let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_FEQS, t)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_RISCV64_BNEZ, v0)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
            }
            while b.controls[0].op == OP_RISCV64_FNED {
                let v_0 = b.controls[0]
                let t = v_0.type
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        let y = v_0_1
                        let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_FEQD, t)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_RISCV64_BNEZ, v0)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
            }
            while b.controls[0].op == OP_RISCV64_SUB {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_RISCV64_BEQ, x, y)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLT {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_RISCV64_BGE, x, y)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLTU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_RISCV64_BGEU, x, y)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLTI {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(x)
                b.reset_with_control2(BLOCK_RISCV64_BGE, y, v0)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLTIU {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(x)
                b.reset_with_control2(BLOCK_RISCV64_BGEU, y, v0)
                return true
            }
            while b.controls[0].op == OP_RISCV64_ANDI {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_FCLASSD {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_RISCV64_FNEGD {
                    break
                }
                let x = v_0_0_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int((c & 0b11_0000_0000) | ((bits::reverse8(c as uint8) & 0b1111_1111) as int64))
                let mutable v1 = b.new_value0(v_0.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                b.reset_with_control(BLOCK_RISCV64_BEQZ, v0)
                return true
            }
            while b.controls[0].op == OP_RISCV64_ANDI {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_FCLASSD {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_RISCV64_FABSD {
                    break
                }
                let x = v_0_0_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int((c & 0b11_1111_0000) | ((bits::reverse8(c as uint8) & 0b0000_1111) as int64))
                let mutable v1 = b.new_value0(v_0.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                b.reset_with_control(BLOCK_RISCV64_BEQZ, v0)
                return true
            }
        }
        BLOCK_RISCV64_BGE => {
            while b.controls[0].op == OP_RISCV64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_RISCV64_BLEZ, cond)
                return true
            }
            while b.controls[1].op == OP_RISCV64_MOV_DCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_RISCV64_BGEZ, cond)
                return true
            }
        }
        BLOCK_RISCV64_BGEU => {
            while b.controls[0].op == OP_RISCV64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_RISCV64_BEQZ, cond)
                return true
            }
        }
        BLOCK_RISCV64_BLT => {
            while b.controls[0].op == OP_RISCV64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_RISCV64_BGTZ, cond)
                return true
            }
            while b.controls[1].op == OP_RISCV64_MOV_DCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_RISCV64_BLTZ, cond)
                return true
            }
        }
        BLOCK_RISCV64_BLTU => {
            while b.controls[0].op == OP_RISCV64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_RISCV64_BNEZ, cond)
                return true
            }
        }
        BLOCK_RISCV64_BNE => {
            while b.controls[0].op == OP_RISCV64_MOV_DCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_RISCV64_BNEZ, cond)
                return true
            }
            while b.controls[1].op == OP_RISCV64_MOV_DCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_RISCV64_BNEZ, cond)
                return true
            }
        }
        BLOCK_RISCV64_BNEZ => {
            while b.controls[0].op == OP_RISCV64_SEQZ {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_RISCV64_BEQZ, x)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SNEZ {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_RISCV64_BNEZ, x)
                return true
            }
            while b.controls[0].op == OP_RISCV64_NEG {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_RISCV64_BNEZ, x)
                return true
            }
            while b.controls[0].op == OP_RISCV64_FNES {
                let v_0 = b.controls[0]
                let t = v_0.type
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        let y = v_0_1
                        let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_FEQS, t)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_RISCV64_BEQZ, v0)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
            }
            while b.controls[0].op == OP_RISCV64_FNED {
                let v_0 = b.controls[0]
                let t = v_0.type
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = v_0_0
                        let y = v_0_1
                        let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_FEQD, t)
                        v0.add_arg2(x, y)
                        b.reset_with_control(BLOCK_RISCV64_BEQZ, v0)
                        return true
                        (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    }
                }
            }
            while b.controls[0].op == OP_RISCV64_SUB {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_RISCV64_BNE, x, y)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLT {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_RISCV64_BLT, x, y)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLTU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_RISCV64_BLTU, x, y)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLTI {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(x)
                b.reset_with_control2(BLOCK_RISCV64_BLT, y, v0)
                return true
            }
            while b.controls[0].op == OP_RISCV64_SLTIU {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_RISCV64_MOV_DCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(x)
                b.reset_with_control2(BLOCK_RISCV64_BLTU, y, v0)
                return true
            }
            while b.controls[0].op == OP_RISCV64_ANDI {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_FCLASSD {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_RISCV64_FNEGD {
                    break
                }
                let x = v_0_0_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int((c & 0b11_0000_0000) | ((bits::reverse8(c as uint8) & 0b1111_1111) as int64))
                let mutable v1 = b.new_value0(v_0.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                b.reset_with_control(BLOCK_RISCV64_BNEZ, v0)
                return true
            }
            while b.controls[0].op == OP_RISCV64_ANDI {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_RISCV64_FCLASSD {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_RISCV64_FABSD {
                    break
                }
                let x = v_0_0_0.args[0]
                let mutable v0 = b.new_value0(v_0.pos, OP_RISCV64_ANDI, typ.int64)
                v0.aux_int = int64_to_aux_int((c & 0b11_1111_0000) | ((bits::reverse8(c as uint8) & 0b0000_1111) as int64))
                let mutable v1 = b.new_value0(v_0.pos, OP_RISCV64_FCLASSD, typ.int64)
                v1.add_arg(x)
                v0.add_arg(v1)
                b.reset_with_control(BLOCK_RISCV64_BNEZ, v0)
                return true
            }
        }
        BLOCK_IF => {
            loop {
                let cond = b.controls[0]
                let mutable v0 = b.new_value0(cond.pos, OP_RISCV64_MOVB_UREG, typ.u_int64)
                v0.add_arg(cond)
                b.reset_with_control(BLOCK_RISCV64_BNEZ, v0)
                return true
            }
        }
    }
    return false
}
