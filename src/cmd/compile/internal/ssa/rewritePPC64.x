// Code generated from _gen/PPC64.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewritePPC64.go
module ssa

import internal.buildcfg
import math
import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_ppc64 cmd/compile/internal/ssa.rewriteValuePPC64
function rewrite_value_ppc64(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ABS => {
            v.op = OP_PPC64_FABS
            return true
        }
        OP_ADD16 => {
            v.op = OP_PPC64_ADD
            return true
        }
        OP_ADD32 => {
            v.op = OP_PPC64_ADD
            return true
        }
        OP_ADD32_F => {
            v.op = OP_PPC64_FADDS
            return true
        }
        OP_ADD64 => {
            v.op = OP_PPC64_ADD
            return true
        }
        OP_ADD64_F => {
            v.op = OP_PPC64_FADD
            return true
        }
        OP_ADD8 => {
            v.op = OP_PPC64_ADD
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_PPC64_ADD
            return true
        }
        OP_ADDR => {
            return rewrite_value_ppc64_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_PPC64_AND
            return true
        }
        OP_AND32 => {
            v.op = OP_PPC64_AND
            return true
        }
        OP_AND64 => {
            v.op = OP_PPC64_AND
            return true
        }
        OP_AND8 => {
            v.op = OP_PPC64_AND
            return true
        }
        OP_AND_B => {
            v.op = OP_PPC64_AND
            return true
        }
        OP_ATOMIC_ADD32 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_ADD32
            return true
        }
        OP_ATOMIC_ADD64 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_ADD64
            return true
        }
        OP_ATOMIC_AND32 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_AND32
            return true
        }
        OP_ATOMIC_AND8 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_AND8
            return true
        }
        OP_ATOMIC_COMPARE_AND_SWAP32 => {
            return rewrite_value_ppc64_op_atomic_compare_and_swap32(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP64 => {
            return rewrite_value_ppc64_op_atomic_compare_and_swap64(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP_REL32 => {
            return rewrite_value_ppc64_op_atomic_compare_and_swap_rel32(v)
        }
        OP_ATOMIC_EXCHANGE32 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_EXCHANGE32
            return true
        }
        OP_ATOMIC_EXCHANGE64 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_EXCHANGE64
            return true
        }
        OP_ATOMIC_EXCHANGE8 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_EXCHANGE8
            return true
        }
        OP_ATOMIC_LOAD32 => {
            return rewrite_value_ppc64_op_atomic_load32(v)
        }
        OP_ATOMIC_LOAD64 => {
            return rewrite_value_ppc64_op_atomic_load64(v)
        }
        OP_ATOMIC_LOAD8 => {
            return rewrite_value_ppc64_op_atomic_load8(v)
        }
        OP_ATOMIC_LOAD_ACQ32 => {
            return rewrite_value_ppc64_op_atomic_load_acq32(v)
        }
        OP_ATOMIC_LOAD_ACQ64 => {
            return rewrite_value_ppc64_op_atomic_load_acq64(v)
        }
        OP_ATOMIC_LOAD_PTR => {
            return rewrite_value_ppc64_op_atomic_load_ptr(v)
        }
        OP_ATOMIC_OR32 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_OR32
            return true
        }
        OP_ATOMIC_OR8 => {
            v.op = OP_PPC64_LOWERED_ATOMIC_OR8
            return true
        }
        OP_ATOMIC_STORE32 => {
            return rewrite_value_ppc64_op_atomic_store32(v)
        }
        OP_ATOMIC_STORE64 => {
            return rewrite_value_ppc64_op_atomic_store64(v)
        }
        OP_ATOMIC_STORE8 => {
            return rewrite_value_ppc64_op_atomic_store8(v)
        }
        OP_ATOMIC_STORE_REL32 => {
            return rewrite_value_ppc64_op_atomic_store_rel32(v)
        }
        OP_ATOMIC_STORE_REL64 => {
            return rewrite_value_ppc64_op_atomic_store_rel64(v)
        }
        OP_AVG64U => {
            return rewrite_value_ppc64_op_avg64u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_ppc64_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_ppc64_op_bit_len32(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_value_ppc64_op_bit_len64(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_ppc64_op_bit_len8(v)
        }
        OP_BSWAP16 => {
            return rewrite_value_ppc64_op_bswap16(v)
        }
        OP_BSWAP32 => {
            return rewrite_value_ppc64_op_bswap32(v)
        }
        OP_BSWAP64 => {
            return rewrite_value_ppc64_op_bswap64(v)
        }
        OP_CEIL => {
            v.op = OP_PPC64_FCEIL
            return true
        }
        OP_CLOSURE_CALL => {
            v.op = OP_PPC64_CAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            return rewrite_value_ppc64_op_com16(v)
        }
        OP_COM32 => {
            return rewrite_value_ppc64_op_com32(v)
        }
        OP_COM64 => {
            return rewrite_value_ppc64_op_com64(v)
        }
        OP_COM8 => {
            return rewrite_value_ppc64_op_com8(v)
        }
        OP_COND_SELECT => {
            return rewrite_value_ppc64_op_cond_select(v)
        }
        OP_CONST16 => {
            return rewrite_value_ppc64_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_ppc64_op_const32(v)
        }
        OP_CONST32_F => {
            v.op = OP_PPC64_FMOV_SCONST
            return true
        }
        OP_CONST64 => {
            return rewrite_value_ppc64_op_const64(v)
        }
        OP_CONST64_F => {
            v.op = OP_PPC64_FMOV_DCONST
            return true
        }
        OP_CONST8 => {
            return rewrite_value_ppc64_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_ppc64_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_ppc64_op_const_nil(v)
        }
        OP_COPYSIGN => {
            return rewrite_value_ppc64_op_copysign(v)
        }
        OP_CTZ16 => {
            return rewrite_value_ppc64_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ32 => {
            return rewrite_value_ppc64_op_ctz32(v)
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ64 => {
            return rewrite_value_ppc64_op_ctz64(v)
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_ppc64_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CVT32_FTO32 => {
            return rewrite_value_ppc64_op_cvt32_fto32(v)
        }
        OP_CVT32_FTO64 => {
            return rewrite_value_ppc64_op_cvt32_fto64(v)
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_COPY
            return true
        }
        OP_CVT32TO32_F => {
            return rewrite_value_ppc64_op_cvt32to32_f(v)
        }
        OP_CVT32TO64_F => {
            return rewrite_value_ppc64_op_cvt32to64_f(v)
        }
        OP_CVT64_FTO32 => {
            return rewrite_value_ppc64_op_cvt64_fto32(v)
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_PPC64_FRSP
            return true
        }
        OP_CVT64_FTO64 => {
            return rewrite_value_ppc64_op_cvt64_fto64(v)
        }
        OP_CVT64TO32_F => {
            return rewrite_value_ppc64_op_cvt64to32_f(v)
        }
        OP_CVT64TO64_F => {
            return rewrite_value_ppc64_op_cvt64to64_f(v)
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_ppc64_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_ppc64_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_ppc64_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_PPC64_FDIVS
            return true
        }
        OP_DIV32U => {
            v.op = OP_PPC64_DIVWU
            return true
        }
        OP_DIV64 => {
            return rewrite_value_ppc64_op_div64(v)
        }
        OP_DIV64_F => {
            v.op = OP_PPC64_FDIV
            return true
        }
        OP_DIV64U => {
            v.op = OP_PPC64_DIVDU
            return true
        }
        OP_DIV8 => {
            return rewrite_value_ppc64_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_ppc64_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value_ppc64_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_ppc64_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value_ppc64_op_eq32_f(v)
        }
        OP_EQ64 => {
            return rewrite_value_ppc64_op_eq64(v)
        }
        OP_EQ64_F => {
            return rewrite_value_ppc64_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value_ppc64_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_ppc64_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_ppc64_op_eq_ptr(v)
        }
        OP_FMA => {
            v.op = OP_PPC64_FMADD
            return true
        }
        OP_FLOOR => {
            v.op = OP_PPC64_FFLOOR
            return true
        }
        OP_GET_CALLER_PC => {
            v.op = OP_PPC64_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_PPC64_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_PPC64_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_HMUL32 => {
            v.op = OP_PPC64_MULHW
            return true
        }
        OP_HMUL32U => {
            v.op = OP_PPC64_MULHWU
            return true
        }
        OP_HMUL64 => {
            v.op = OP_PPC64_MULHD
            return true
        }
        OP_HMUL64U => {
            v.op = OP_PPC64_MULHDU
            return true
        }
        OP_INTER_CALL => {
            v.op = OP_PPC64_CAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value_ppc64_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value_ppc64_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value_ppc64_op_is_slice_in_bounds(v)
        }
        OP_LEQ16 => {
            return rewrite_value_ppc64_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_ppc64_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_ppc64_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value_ppc64_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value_ppc64_op_leq32_u(v)
        }
        OP_LEQ64 => {
            return rewrite_value_ppc64_op_leq64(v)
        }
        OP_LEQ64_F => {
            return rewrite_value_ppc64_op_leq64_f(v)
        }
        OP_LEQ64_U => {
            return rewrite_value_ppc64_op_leq64_u(v)
        }
        OP_LEQ8 => {
            return rewrite_value_ppc64_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_ppc64_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_ppc64_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_ppc64_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_ppc64_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value_ppc64_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value_ppc64_op_less32_u(v)
        }
        OP_LESS64 => {
            return rewrite_value_ppc64_op_less64(v)
        }
        OP_LESS64_F => {
            return rewrite_value_ppc64_op_less64_f(v)
        }
        OP_LESS64_U => {
            return rewrite_value_ppc64_op_less64_u(v)
        }
        OP_LESS8 => {
            return rewrite_value_ppc64_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_ppc64_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_ppc64_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_ppc64_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value_ppc64_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_ppc64_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value_ppc64_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value_ppc64_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_ppc64_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_ppc64_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value_ppc64_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value_ppc64_op_lsh32x8(v)
        }
        OP_LSH64X16 => {
            return rewrite_value_ppc64_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_value_ppc64_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_value_ppc64_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_value_ppc64_op_lsh64x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_ppc64_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_ppc64_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value_ppc64_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value_ppc64_op_lsh8x8(v)
        }
        OP_MAX32_F => {
            return rewrite_value_ppc64_op_max32_f(v)
        }
        OP_MAX64_F => {
            return rewrite_value_ppc64_op_max64_f(v)
        }
        OP_MIN32_F => {
            return rewrite_value_ppc64_op_min32_f(v)
        }
        OP_MIN64_F => {
            return rewrite_value_ppc64_op_min64_f(v)
        }
        OP_MOD16 => {
            return rewrite_value_ppc64_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_ppc64_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_ppc64_op_mod32(v)
        }
        OP_MOD32U => {
            return rewrite_value_ppc64_op_mod32u(v)
        }
        OP_MOD64 => {
            return rewrite_value_ppc64_op_mod64(v)
        }
        OP_MOD64U => {
            return rewrite_value_ppc64_op_mod64u(v)
        }
        OP_MOD8 => {
            return rewrite_value_ppc64_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_ppc64_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_ppc64_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_PPC64_MULLW
            return true
        }
        OP_MUL32 => {
            v.op = OP_PPC64_MULLW
            return true
        }
        OP_MUL32_F => {
            v.op = OP_PPC64_FMULS
            return true
        }
        OP_MUL64 => {
            v.op = OP_PPC64_MULLD
            return true
        }
        OP_MUL64_F => {
            v.op = OP_PPC64_FMUL
            return true
        }
        OP_MUL8 => {
            v.op = OP_PPC64_MULLW
            return true
        }
        OP_NEG16 => {
            v.op = OP_PPC64_NEG
            return true
        }
        OP_NEG32 => {
            v.op = OP_PPC64_NEG
            return true
        }
        OP_NEG32_F => {
            v.op = OP_PPC64_FNEG
            return true
        }
        OP_NEG64 => {
            v.op = OP_PPC64_NEG
            return true
        }
        OP_NEG64_F => {
            v.op = OP_PPC64_FNEG
            return true
        }
        OP_NEG8 => {
            v.op = OP_PPC64_NEG
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_ppc64_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_ppc64_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value_ppc64_op_neq32_f(v)
        }
        OP_NEQ64 => {
            return rewrite_value_ppc64_op_neq64(v)
        }
        OP_NEQ64_F => {
            return rewrite_value_ppc64_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value_ppc64_op_neq8(v)
        }
        OP_NEQ_B => {
            v.op = OP_PPC64_XOR
            return true
        }
        OP_NEQ_PTR => {
            return rewrite_value_ppc64_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_PPC64_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value_ppc64_op_not(v)
        }
        OP_OFF_PTR => {
            return rewrite_value_ppc64_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP_PPC64_OR
            return true
        }
        OP_OR32 => {
            v.op = OP_PPC64_OR
            return true
        }
        OP_OR64 => {
            v.op = OP_PPC64_OR
            return true
        }
        OP_OR8 => {
            v.op = OP_PPC64_OR
            return true
        }
        OP_OR_B => {
            v.op = OP_PPC64_OR
            return true
        }
        OP_PPC64_ADD => {
            return rewrite_value_ppc64_op_ppc64_add(v)
        }
        OP_PPC64_ADDC => {
            return rewrite_value_ppc64_op_ppc64_addc(v)
        }
        OP_PPC64_ADDE => {
            return rewrite_value_ppc64_op_ppc64_adde(v)
        }
        OP_PPC64_AD_DCONST => {
            return rewrite_value_ppc64_op_ppc64_ad_dconst(v)
        }
        OP_PPC64_AND => {
            return rewrite_value_ppc64_op_ppc64_and(v)
        }
        OP_PPC64_ANDN => {
            return rewrite_value_ppc64_op_ppc64_andn(v)
        }
        OP_PPC64_AN_DCONST => {
            return rewrite_value_ppc64_op_ppc64_an_dconst(v)
        }
        OP_PPC64_BRD => {
            return rewrite_value_ppc64_op_ppc64_brd(v)
        }
        OP_PPC64_BRH => {
            return rewrite_value_ppc64_op_ppc64_brh(v)
        }
        OP_PPC64_BRW => {
            return rewrite_value_ppc64_op_ppc64_brw(v)
        }
        OP_PPC64_CLRLSLDI => {
            return rewrite_value_ppc64_op_ppc64_clrlsldi(v)
        }
        OP_PPC64_CMP => {
            return rewrite_value_ppc64_op_ppc64_cmp(v)
        }
        OP_PPC64_CMPU => {
            return rewrite_value_ppc64_op_ppc64_cmpu(v)
        }
        OP_PPC64_CMP_UCONST => {
            return rewrite_value_ppc64_op_ppc64_cmp_uconst(v)
        }
        OP_PPC64_CMPW => {
            return rewrite_value_ppc64_op_ppc64_cmpw(v)
        }
        OP_PPC64_CMPWU => {
            return rewrite_value_ppc64_op_ppc64_cmpwu(v)
        }
        OP_PPC64_CMPW_UCONST => {
            return rewrite_value_ppc64_op_ppc64_cmpw_uconst(v)
        }
        OP_PPC64_CMP_WCONST => {
            return rewrite_value_ppc64_op_ppc64_cmp_wconst(v)
        }
        OP_PPC64_CM_PCONST => {
            return rewrite_value_ppc64_op_ppc64_cm_pconst(v)
        }
        OP_PPC64_EQUAL => {
            return rewrite_value_ppc64_op_ppc64_equal(v)
        }
        OP_PPC64_FABS => {
            return rewrite_value_ppc64_op_ppc64_fabs(v)
        }
        OP_PPC64_FADD => {
            return rewrite_value_ppc64_op_ppc64_fadd(v)
        }
        OP_PPC64_FADDS => {
            return rewrite_value_ppc64_op_ppc64_fadds(v)
        }
        OP_PPC64_FCEIL => {
            return rewrite_value_ppc64_op_ppc64_fceil(v)
        }
        OP_PPC64_FFLOOR => {
            return rewrite_value_ppc64_op_ppc64_ffloor(v)
        }
        OP_PPC64_F_GREATER_EQUAL => {
            return rewrite_value_ppc64_op_ppc64_f_greater_equal(v)
        }
        OP_PPC64_F_GREATER_THAN => {
            return rewrite_value_ppc64_op_ppc64_f_greater_than(v)
        }
        OP_PPC64_F_LESS_EQUAL => {
            return rewrite_value_ppc64_op_ppc64_f_less_equal(v)
        }
        OP_PPC64_F_LESS_THAN => {
            return rewrite_value_ppc64_op_ppc64_f_less_than(v)
        }
        OP_PPC64_FMOV_DLOAD => {
            return rewrite_value_ppc64_op_ppc64_fmov_dload(v)
        }
        OP_PPC64_FMOV_DSTORE => {
            return rewrite_value_ppc64_op_ppc64_fmov_dstore(v)
        }
        OP_PPC64_FMOV_SLOAD => {
            return rewrite_value_ppc64_op_ppc64_fmov_sload(v)
        }
        OP_PPC64_FMOV_SSTORE => {
            return rewrite_value_ppc64_op_ppc64_fmov_sstore(v)
        }
        OP_PPC64_FNEG => {
            return rewrite_value_ppc64_op_ppc64_fneg(v)
        }
        OP_PPC64_FSQRT => {
            return rewrite_value_ppc64_op_ppc64_fsqrt(v)
        }
        OP_PPC64_FSUB => {
            return rewrite_value_ppc64_op_ppc64_fsub(v)
        }
        OP_PPC64_FSUBS => {
            return rewrite_value_ppc64_op_ppc64_fsubs(v)
        }
        OP_PPC64_FTRUNC => {
            return rewrite_value_ppc64_op_ppc64_ftrunc(v)
        }
        OP_PPC64_GREATER_EQUAL => {
            return rewrite_value_ppc64_op_ppc64_greater_equal(v)
        }
        OP_PPC64_GREATER_THAN => {
            return rewrite_value_ppc64_op_ppc64_greater_than(v)
        }
        OP_PPC64_ISEL => {
            return rewrite_value_ppc64_op_ppc64_isel(v)
        }
        OP_PPC64_LESS_EQUAL => {
            return rewrite_value_ppc64_op_ppc64_less_equal(v)
        }
        OP_PPC64_LESS_THAN => {
            return rewrite_value_ppc64_op_ppc64_less_than(v)
        }
        OP_PPC64_LOWERED_PANIC_BOUNDS_CR => {
            return rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_cr(v)
        }
        OP_PPC64_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_rc(v)
        }
        OP_PPC64_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_rr(v)
        }
        OP_PPC64_MFVSRD => {
            return rewrite_value_ppc64_op_ppc64_mfvsrd(v)
        }
        OP_PPC64_MOVB_ZLOAD => {
            return rewrite_value_ppc64_op_ppc64_movb_zload(v)
        }
        OP_PPC64_MOVB_ZLOADIDX => {
            return rewrite_value_ppc64_op_ppc64_movb_zloadidx(v)
        }
        OP_PPC64_MOVB_ZREG => {
            return rewrite_value_ppc64_op_ppc64_movb_zreg(v)
        }
        OP_PPC64_MOV_BREG => {
            return rewrite_value_ppc64_op_ppc64_mov_breg(v)
        }
        OP_PPC64_MOV_BSTORE => {
            return rewrite_value_ppc64_op_ppc64_mov_bstore(v)
        }
        OP_PPC64_MOV_BSTOREIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_bstoreidx(v)
        }
        OP_PPC64_MOV_BSTOREZERO => {
            return rewrite_value_ppc64_op_ppc64_mov_bstorezero(v)
        }
        OP_PPC64_MOV_DADDR => {
            return rewrite_value_ppc64_op_ppc64_mov_daddr(v)
        }
        OP_PPC64_MOV_DLOAD => {
            return rewrite_value_ppc64_op_ppc64_mov_dload(v)
        }
        OP_PPC64_MOV_DLOADIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_dloadidx(v)
        }
        OP_PPC64_MOV_DSTORE => {
            return rewrite_value_ppc64_op_ppc64_mov_dstore(v)
        }
        OP_PPC64_MOV_DSTOREIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_dstoreidx(v)
        }
        OP_PPC64_MOV_DSTOREZERO => {
            return rewrite_value_ppc64_op_ppc64_mov_dstorezero(v)
        }
        OP_PPC64_MOVHB_RSTORE => {
            return rewrite_value_ppc64_op_ppc64_movhb_rstore(v)
        }
        OP_PPC64_MOVH_ZLOAD => {
            return rewrite_value_ppc64_op_ppc64_movh_zload(v)
        }
        OP_PPC64_MOVH_ZLOADIDX => {
            return rewrite_value_ppc64_op_ppc64_movh_zloadidx(v)
        }
        OP_PPC64_MOVH_ZREG => {
            return rewrite_value_ppc64_op_ppc64_movh_zreg(v)
        }
        OP_PPC64_MOV_HLOAD => {
            return rewrite_value_ppc64_op_ppc64_mov_hload(v)
        }
        OP_PPC64_MOV_HLOADIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_hloadidx(v)
        }
        OP_PPC64_MOV_HREG => {
            return rewrite_value_ppc64_op_ppc64_mov_hreg(v)
        }
        OP_PPC64_MOV_HSTORE => {
            return rewrite_value_ppc64_op_ppc64_mov_hstore(v)
        }
        OP_PPC64_MOV_HSTOREIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_hstoreidx(v)
        }
        OP_PPC64_MOV_HSTOREZERO => {
            return rewrite_value_ppc64_op_ppc64_mov_hstorezero(v)
        }
        OP_PPC64_MOVWB_RSTORE => {
            return rewrite_value_ppc64_op_ppc64_movwb_rstore(v)
        }
        OP_PPC64_MOVW_ZLOAD => {
            return rewrite_value_ppc64_op_ppc64_movw_zload(v)
        }
        OP_PPC64_MOVW_ZLOADIDX => {
            return rewrite_value_ppc64_op_ppc64_movw_zloadidx(v)
        }
        OP_PPC64_MOVW_ZREG => {
            return rewrite_value_ppc64_op_ppc64_movw_zreg(v)
        }
        OP_PPC64_MOV_WLOAD => {
            return rewrite_value_ppc64_op_ppc64_mov_wload(v)
        }
        OP_PPC64_MOV_WLOADIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_wloadidx(v)
        }
        OP_PPC64_MOV_WREG => {
            return rewrite_value_ppc64_op_ppc64_mov_wreg(v)
        }
        OP_PPC64_MOV_WSTORE => {
            return rewrite_value_ppc64_op_ppc64_mov_wstore(v)
        }
        OP_PPC64_MOV_WSTOREIDX => {
            return rewrite_value_ppc64_op_ppc64_mov_wstoreidx(v)
        }
        OP_PPC64_MOV_WSTOREZERO => {
            return rewrite_value_ppc64_op_ppc64_mov_wstorezero(v)
        }
        OP_PPC64_MTVSRD => {
            return rewrite_value_ppc64_op_ppc64_mtvsrd(v)
        }
        OP_PPC64_MULLD => {
            return rewrite_value_ppc64_op_ppc64_mulld(v)
        }
        OP_PPC64_MULLW => {
            return rewrite_value_ppc64_op_ppc64_mullw(v)
        }
        OP_PPC64_NEG => {
            return rewrite_value_ppc64_op_ppc64_neg(v)
        }
        OP_PPC64_NOR => {
            return rewrite_value_ppc64_op_ppc64_nor(v)
        }
        OP_PPC64_NOT_EQUAL => {
            return rewrite_value_ppc64_op_ppc64_not_equal(v)
        }
        OP_PPC64_OR => {
            return rewrite_value_ppc64_op_ppc64_or(v)
        }
        OP_PPC64_ORN => {
            return rewrite_value_ppc64_op_ppc64_orn(v)
        }
        OP_PPC64_O_RCONST => {
            return rewrite_value_ppc64_op_ppc64_o_rconst(v)
        }
        OP_PPC64_RLWINM => {
            return rewrite_value_ppc64_op_ppc64_rlwinm(v)
        }
        OP_PPC64_ROTL => {
            return rewrite_value_ppc64_op_ppc64_rotl(v)
        }
        OP_PPC64_ROTLW => {
            return rewrite_value_ppc64_op_ppc64_rotlw(v)
        }
        OP_PPC64_ROTL_WCONST => {
            return rewrite_value_ppc64_op_ppc64_rotl_wconst(v)
        }
        OP_PPC64_SETBC => {
            return rewrite_value_ppc64_op_ppc64_setbc(v)
        }
        OP_PPC64_SETBCR => {
            return rewrite_value_ppc64_op_ppc64_setbcr(v)
        }
        OP_PPC64_SLD => {
            return rewrite_value_ppc64_op_ppc64_sld(v)
        }
        OP_PPC64_SL_DCONST => {
            return rewrite_value_ppc64_op_ppc64_sl_dconst(v)
        }
        OP_PPC64_SLW => {
            return rewrite_value_ppc64_op_ppc64_slw(v)
        }
        OP_PPC64_SL_WCONST => {
            return rewrite_value_ppc64_op_ppc64_sl_wconst(v)
        }
        OP_PPC64_SRAD => {
            return rewrite_value_ppc64_op_ppc64_srad(v)
        }
        OP_PPC64_SRAW => {
            return rewrite_value_ppc64_op_ppc64_sraw(v)
        }
        OP_PPC64_SRD => {
            return rewrite_value_ppc64_op_ppc64_srd(v)
        }
        OP_PPC64_SRW => {
            return rewrite_value_ppc64_op_ppc64_srw(v)
        }
        OP_PPC64_SR_WCONST => {
            return rewrite_value_ppc64_op_ppc64_sr_wconst(v)
        }
        OP_PPC64_SUB => {
            return rewrite_value_ppc64_op_ppc64_sub(v)
        }
        OP_PPC64_SUBE => {
            return rewrite_value_ppc64_op_ppc64_sube(v)
        }
        OP_PPC64_SUBF_CCONST => {
            return rewrite_value_ppc64_op_ppc64_subf_cconst(v)
        }
        OP_PPC64_XOR => {
            return rewrite_value_ppc64_op_ppc64_xor(v)
        }
        OP_PPC64_XO_RCONST => {
            return rewrite_value_ppc64_op_ppc64_xo_rconst(v)
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_PPC64_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_POP_COUNT16 => {
            return rewrite_value_ppc64_op_pop_count16(v)
        }
        OP_POP_COUNT32 => {
            return rewrite_value_ppc64_op_pop_count32(v)
        }
        OP_POP_COUNT64 => {
            v.op = OP_PPC64_POPCNTD
            return true
        }
        OP_POP_COUNT8 => {
            return rewrite_value_ppc64_op_pop_count8(v)
        }
        OP_PREFETCH_CACHE => {
            return rewrite_value_ppc64_op_prefetch_cache(v)
        }
        OP_PREFETCH_CACHE_STREAMED => {
            return rewrite_value_ppc64_op_prefetch_cache_streamed(v)
        }
        OP_PUB_BARRIER => {
            v.op = OP_PPC64_LOWERED_PUB_BARRIER
            return true
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_ppc64_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            v.op = OP_PPC64_ROTLW
            return true
        }
        OP_ROTATE_LEFT64 => {
            v.op = OP_PPC64_ROTL
            return true
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_ppc64_op_rotate_left8(v)
        }
        OP_ROUND => {
            v.op = OP_PPC64_FROUND
            return true
        }
        OP_ROUND32_F => {
            v.op = OP_PPC64_LOWERED_ROUND32_F
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_PPC64_LOWERED_ROUND64_F
            return true
        }
        OP_RSH16_UX16 => {
            return rewrite_value_ppc64_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_ppc64_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_ppc64_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_ppc64_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_ppc64_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_ppc64_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_ppc64_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_ppc64_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_ppc64_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_ppc64_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_ppc64_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_ppc64_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_ppc64_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_ppc64_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_ppc64_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_ppc64_op_rsh32x8(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_value_ppc64_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_value_ppc64_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_value_ppc64_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_value_ppc64_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_value_ppc64_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_value_ppc64_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_value_ppc64_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_value_ppc64_op_rsh64x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_ppc64_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_ppc64_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_ppc64_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_ppc64_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_ppc64_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_ppc64_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_ppc64_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_ppc64_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value_ppc64_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_ppc64_op_select1(v)
        }
        OP_SELECT_N => {
            return rewrite_value_ppc64_op_select_n(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_PPC64_MOV_HREG
            return true
        }
        OP_SIGN_EXT16TO64 => {
            v.op = OP_PPC64_MOV_HREG
            return true
        }
        OP_SIGN_EXT32TO64 => {
            v.op = OP_PPC64_MOV_WREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_PPC64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_PPC64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO64 => {
            v.op = OP_PPC64_MOV_BREG
            return true
        }
        OP_SLICEMASK => {
            return rewrite_value_ppc64_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_PPC64_FSQRT
            return true
        }
        OP_SQRT32 => {
            v.op = OP_PPC64_FSQRTS
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_PPC64_CAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_ppc64_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_PPC64_SUB
            return true
        }
        OP_SUB32 => {
            v.op = OP_PPC64_SUB
            return true
        }
        OP_SUB32_F => {
            v.op = OP_PPC64_FSUBS
            return true
        }
        OP_SUB64 => {
            v.op = OP_PPC64_SUB
            return true
        }
        OP_SUB64_F => {
            v.op = OP_PPC64_FSUB
            return true
        }
        OP_SUB8 => {
            v.op = OP_PPC64_SUB
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_PPC64_SUB
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_PPC64_CAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_PPC64_CAL_LTAILINTER
            return true
        }
        OP_TRUNC => {
            v.op = OP_PPC64_FTRUNC
            return true
        }
        OP_TRUNC16TO8 => {
            return rewrite_value_ppc64_op_trunc16to8(v)
        }
        OP_TRUNC32TO16 => {
            return rewrite_value_ppc64_op_trunc32to16(v)
        }
        OP_TRUNC32TO8 => {
            return rewrite_value_ppc64_op_trunc32to8(v)
        }
        OP_TRUNC64TO16 => {
            return rewrite_value_ppc64_op_trunc64to16(v)
        }
        OP_TRUNC64TO32 => {
            return rewrite_value_ppc64_op_trunc64to32(v)
        }
        OP_TRUNC64TO8 => {
            return rewrite_value_ppc64_op_trunc64to8(v)
        }
        OP_WB => {
            v.op = OP_PPC64_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_PPC64_XOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_PPC64_XOR
            return true
        }
        OP_XOR64 => {
            v.op = OP_PPC64_XOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_PPC64_XOR
            return true
        }
        OP_ZERO => {
            return rewrite_value_ppc64_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_PPC64_MOVH_ZREG
            return true
        }
        OP_ZERO_EXT16TO64 => {
            v.op = OP_PPC64_MOVH_ZREG
            return true
        }
        OP_ZERO_EXT32TO64 => {
            v.op = OP_PPC64_MOVW_ZREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_PPC64_MOVB_ZREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_PPC64_MOVB_ZREG
            return true
        }
        OP_ZERO_EXT8TO64 => {
            v.op = OP_PPC64_MOVB_ZREG
            return true
        }
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_addr cmd/compile/internal/ssa.rewriteValuePPC64_OpAddr
function rewrite_value_ppc64_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_PPC64_MOV_DADDR)
        v.aux_int = int32_to_aux_int(0)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_compare_and_swap32 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicCompareAndSwap32
function rewrite_value_ppc64_op_atomic_compare_and_swap32(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let old = v_1
        let new_ = v_2
        let mem = v_3
        v.reset(OP_PPC64_LOWERED_ATOMIC_CAS32)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg4(ptr, old, new_, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_compare_and_swap64 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicCompareAndSwap64
function rewrite_value_ppc64_op_atomic_compare_and_swap64(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let old = v_1
        let new_ = v_2
        let mem = v_3
        v.reset(OP_PPC64_LOWERED_ATOMIC_CAS64)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg4(ptr, old, new_, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_compare_and_swap_rel32 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicCompareAndSwapRel32
function rewrite_value_ppc64_op_atomic_compare_and_swap_rel32(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let old = v_1
        let new_ = v_2
        let mem = v_3
        v.reset(OP_PPC64_LOWERED_ATOMIC_CAS32)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg4(ptr, old, new_, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_load32 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicLoad32
function rewrite_value_ppc64_op_atomic_load32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_ATOMIC_LOAD32)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_load64 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicLoad64
function rewrite_value_ppc64_op_atomic_load64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_ATOMIC_LOAD64)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_load8 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicLoad8
function rewrite_value_ppc64_op_atomic_load8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_ATOMIC_LOAD8)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_load_acq32 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicLoadAcq32
function rewrite_value_ppc64_op_atomic_load_acq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_ATOMIC_LOAD32)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_load_acq64 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicLoadAcq64
function rewrite_value_ppc64_op_atomic_load_acq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_ATOMIC_LOAD64)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_load_ptr cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicLoadPtr
function rewrite_value_ppc64_op_atomic_load_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_ATOMIC_LOAD_PTR)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_store32 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicStore32
function rewrite_value_ppc64_op_atomic_store32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_ATOMIC_STORE32)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_store64 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicStore64
function rewrite_value_ppc64_op_atomic_store64(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_ATOMIC_STORE64)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_store8 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicStore8
function rewrite_value_ppc64_op_atomic_store8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_ATOMIC_STORE8)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_store_rel32 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicStoreRel32
function rewrite_value_ppc64_op_atomic_store_rel32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_ATOMIC_STORE32)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_atomic_store_rel64 cmd/compile/internal/ssa.rewriteValuePPC64_OpAtomicStoreRel64
function rewrite_value_ppc64_op_atomic_store_rel64(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_ATOMIC_STORE64)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_avg64u cmd/compile/internal/ssa.rewriteValuePPC64_OpAvg64u
function rewrite_value_ppc64_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_DCONST, t)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SUB, t)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_bit_len16 cmd/compile/internal/ssa.rewriteValuePPC64_OpBitLen16
function rewrite_value_ppc64_op_bit_len16(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_ppc64_op_bit_len32 cmd/compile/internal/ssa.rewriteValuePPC64_OpBitLen32
function rewrite_value_ppc64_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_SUBF_CCONST)
        v.aux_int = int64_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CNTLZW, typ.int)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_bit_len64 cmd/compile/internal/ssa.rewriteValuePPC64_OpBitLen64
function rewrite_value_ppc64_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_SUBF_CCONST)
        v.aux_int = int64_to_aux_int(64)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CNTLZD, typ.int)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_bit_len8 cmd/compile/internal/ssa.rewriteValuePPC64_OpBitLen8
function rewrite_value_ppc64_op_bit_len8(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_ppc64_op_bswap16 cmd/compile/internal/ssa.rewriteValuePPC64_OpBswap16
function rewrite_value_ppc64_op_bswap16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 10) {
            break
        }
        v.reset(OP_PPC64_BRH)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOVHB_RLOAD, typ.u_int16)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOADIDX {
            break
        }
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVHB_RLOADIDX, typ.int16)
        v.copy_of(v0)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_bswap32 cmd/compile/internal/ssa.rewriteValuePPC64_OpBswap32
function rewrite_value_ppc64_op_bswap32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 10) {
            break
        }
        v.reset(OP_PPC64_BRW)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVW_ZLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOVWB_RLOAD, typ.u_int32)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVW_ZLOADIDX {
            break
        }
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVWB_RLOADIDX, typ.int32)
        v.copy_of(v0)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_bswap64 cmd/compile/internal/ssa.rewriteValuePPC64_OpBswap64
function rewrite_value_ppc64_op_bswap64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 10) {
            break
        }
        v.reset(OP_PPC64_BRD)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_DLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOVDB_RLOAD, typ.u_int64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_DLOADIDX {
            break
        }
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVDB_RLOADIDX, typ.int64)
        v.copy_of(v0)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_com16 cmd/compile/internal/ssa.rewriteValuePPC64_OpCom16
function rewrite_value_ppc64_op_com16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_PPC64_NOR)
        v.add_arg2(x, x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_com32 cmd/compile/internal/ssa.rewriteValuePPC64_OpCom32
function rewrite_value_ppc64_op_com32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_PPC64_NOR)
        v.add_arg2(x, x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_com64 cmd/compile/internal/ssa.rewriteValuePPC64_OpCom64
function rewrite_value_ppc64_op_com64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_PPC64_NOR)
        v.add_arg2(x, x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_com8 cmd/compile/internal/ssa.rewriteValuePPC64_OpCom8
function rewrite_value_ppc64_op_com8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_PPC64_NOR)
        v.add_arg2(x, x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cond_select cmd/compile/internal/ssa.rewriteValuePPC64_OpCondSelect
function rewrite_value_ppc64_op_cond_select(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_SETBC {
            break
        }
        let a = aux_int_to_int32(v_2.aux_int)
        let cmp = v_2.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(a)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_SETBCR {
            break
        }
        let a = aux_int_to_int32(v_2.aux_int)
        let cmp = v_2.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(a + 4)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        let bool_val = v_2
        if not (flag_arg(bool_val) == nil) {
            break
        }
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v1.aux_int = int64_to_aux_int(1)
        v1.add_arg(bool_val)
        v0.add_arg(v1)
        v.add_arg3(x, y, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_const16 cmd/compile/internal/ssa.rewriteValuePPC64_OpConst16
function rewrite_value_ppc64_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_const32 cmd/compile/internal/ssa.rewriteValuePPC64_OpConst32
function rewrite_value_ppc64_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_const64 cmd/compile/internal/ssa.rewriteValuePPC64_OpConst64
function rewrite_value_ppc64_op_const64(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int64(v.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_const8 cmd/compile/internal/ssa.rewriteValuePPC64_OpConst8
function rewrite_value_ppc64_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_const_bool cmd/compile/internal/ssa.rewriteValuePPC64_OpConstBool
function rewrite_value_ppc64_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let t = aux_int_to_bool(v.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(t))
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_const_nil cmd/compile/internal/ssa.rewriteValuePPC64_OpConstNil
function rewrite_value_ppc64_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_copysign cmd/compile/internal/ssa.rewriteValuePPC64_OpCopysign
function rewrite_value_ppc64_op_copysign(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_FCPSGN)
        v.add_arg2(y, x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ctz16 cmd/compile/internal/ssa.rewriteValuePPC64_OpCtz16
function rewrite_value_ppc64_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_POPCNTW)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ANDN, typ.int16)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_AD_DCONST, typ.int16)
        v2.aux_int = int64_to_aux_int(-1)
        v2.add_arg(x)
        v1.add_arg2(v2, x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_CNTTZD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(1 << 16)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ctz32 cmd/compile/internal/ssa.rewriteValuePPC64_OpCtz32
function rewrite_value_ppc64_op_ctz32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_POPCNTW)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVW_ZREG, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ANDN, typ.int)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_AD_DCONST, typ.int)
        v2.aux_int = int64_to_aux_int(-1)
        v2.add_arg(x)
        v1.add_arg2(v2, x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_CNTTZW)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVW_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ctz64 cmd/compile/internal/ssa.rewriteValuePPC64_OpCtz64
function rewrite_value_ppc64_op_ctz64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_POPCNTD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_ANDN, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_AD_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(-1)
        v1.add_arg(x)
        v0.add_arg2(v1, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_CNTTZD)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ctz8 cmd/compile/internal/ssa.rewriteValuePPC64_OpCtz8
function rewrite_value_ppc64_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_POPCNTB)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ANDN, typ.u_int8)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_AD_DCONST, typ.u_int8)
        v2.aux_int = int64_to_aux_int(-1)
        v2.add_arg(x)
        v1.add_arg2(v2, x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_CNTTZD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(1 << 8)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_cvt32_fto32 cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt32Fto32
function rewrite_value_ppc64_op_cvt32_fto32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_MFVSRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCTIWZ, typ.float64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt32_fto64 cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt32Fto64
function rewrite_value_ppc64_op_cvt32_fto64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_MFVSRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCTIDZ, typ.float64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt32to32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt32to32F
function rewrite_value_ppc64_op_cvt32to32_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_FCFIDS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MTVSRD, typ.float64)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt32to64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt32to64F
function rewrite_value_ppc64_op_cvt32to64_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_FCFID)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MTVSRD, typ.float64)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt64_fto32 cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt64Fto32
function rewrite_value_ppc64_op_cvt64_fto32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_MFVSRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCTIWZ, typ.float64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt64_fto64 cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt64Fto64
function rewrite_value_ppc64_op_cvt64_fto64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_MFVSRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCTIDZ, typ.float64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt64to32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt64to32F
function rewrite_value_ppc64_op_cvt64to32_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_FCFIDS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MTVSRD, typ.float64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_cvt64to64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpCvt64to64F
function rewrite_value_ppc64_op_cvt64to64_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_FCFID)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MTVSRD, typ.float64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_div16 cmd/compile/internal/ssa.rewriteValuePPC64_OpDiv16
function rewrite_value_ppc64_op_div16(mutable v: &Value) -> boolean {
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
        v.reset(OP_PPC64_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_div16u cmd/compile/internal/ssa.rewriteValuePPC64_OpDiv16u
function rewrite_value_ppc64_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_DIVWU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_div32 cmd/compile/internal/ssa.rewriteValuePPC64_OpDiv32
function rewrite_value_ppc64_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_DIVW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_div64 cmd/compile/internal/ssa.rewriteValuePPC64_OpDiv64
function rewrite_value_ppc64_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_bool(v.aux_int) != false {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_DIVD)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_div8 cmd/compile/internal/ssa.rewriteValuePPC64_OpDiv8
function rewrite_value_ppc64_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_div8u cmd/compile/internal/ssa.rewriteValuePPC64_OpDiv8u
function rewrite_value_ppc64_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_DIVWU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq16 cmd/compile/internal/ssa.rewriteValuePPC64_OpEq16
function rewrite_value_ppc64_op_eq16(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0
                let mutable y = v_1
                if not (x.type.is_signed() and y.type.is_signed()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_EQUAL)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
                v1.add_arg(x)
                let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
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
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq32 cmd/compile/internal/ssa.rewriteValuePPC64_OpEq32
function rewrite_value_ppc64_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpEq32F
function rewrite_value_ppc64_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq64 cmd/compile/internal/ssa.rewriteValuePPC64_OpEq64
function rewrite_value_ppc64_op_eq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpEq64F
function rewrite_value_ppc64_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq8 cmd/compile/internal/ssa.rewriteValuePPC64_OpEq8
function rewrite_value_ppc64_op_eq8(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0
                let mutable y = v_1
                if not (x.type.is_signed() and y.type.is_signed()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_EQUAL)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
                v1.add_arg(x)
                let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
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
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq_b cmd/compile/internal/ssa.rewriteValuePPC64_OpEqB
function rewrite_value_ppc64_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_AN_DCONST)
        v.aux_int = int64_to_aux_int(1)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_EQV, typ.int64)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_eq_ptr cmd/compile/internal/ssa.rewriteValuePPC64_OpEqPtr
function rewrite_value_ppc64_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_is_in_bounds cmd/compile/internal/ssa.rewriteValuePPC64_OpIsInBounds
function rewrite_value_ppc64_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPU, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_is_non_nil cmd/compile/internal/ssa.rewriteValuePPC64_OpIsNonNil
function rewrite_value_ppc64_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(0)
        v0.add_arg(ptr)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValuePPC64_OpIsSliceInBounds
function rewrite_value_ppc64_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPU, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq16 cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq16
function rewrite_value_ppc64_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq16_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq16U
function rewrite_value_ppc64_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq32 cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq32
function rewrite_value_ppc64_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq32F
function rewrite_value_ppc64_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_F_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq32_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq32U
function rewrite_value_ppc64_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq64 cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq64
function rewrite_value_ppc64_op_leq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq64F
function rewrite_value_ppc64_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_F_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq64_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq64U
function rewrite_value_ppc64_op_leq64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq8 cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq8
function rewrite_value_ppc64_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_leq8_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLeq8U
function rewrite_value_ppc64_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less16 cmd/compile/internal/ssa.rewriteValuePPC64_OpLess16
function rewrite_value_ppc64_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less16_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLess16U
function rewrite_value_ppc64_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less32 cmd/compile/internal/ssa.rewriteValuePPC64_OpLess32
function rewrite_value_ppc64_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpLess32F
function rewrite_value_ppc64_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_F_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less32_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLess32U
function rewrite_value_ppc64_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less64 cmd/compile/internal/ssa.rewriteValuePPC64_OpLess64
function rewrite_value_ppc64_op_less64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpLess64F
function rewrite_value_ppc64_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_F_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less64_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLess64U
function rewrite_value_ppc64_op_less64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less8 cmd/compile/internal/ssa.rewriteValuePPC64_OpLess8
function rewrite_value_ppc64_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_less8_u cmd/compile/internal/ssa.rewriteValuePPC64_OpLess8U
function rewrite_value_ppc64_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_LESS_THAN)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_load cmd/compile/internal/ssa.rewriteValuePPC64_OpLoad
function rewrite_value_ppc64_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) or is_ptr(t)) {
            break
        }
        v.reset(OP_PPC64_MOV_DLOAD)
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
        v.reset(OP_PPC64_MOV_WLOAD)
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
        v.reset(OP_PPC64_MOVW_ZLOAD)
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
        v.reset(OP_PPC64_MOV_HLOAD)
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
        v.reset(OP_PPC64_MOVH_ZLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_boolean() {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOAD)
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
        v.reset(OP_PPC64_MOV_BREG)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZLOAD, typ.u_int8)
        v0.add_arg2(ptr, mem)
        v.add_arg(v0)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is8_bit_int(t) and not t.is_signed()) {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOAD)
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
        v.reset(OP_PPC64_FMOV_SLOAD)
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
        v.reset(OP_PPC64_FMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_local_addr cmd/compile/internal/ssa.rewriteValuePPC64_OpLocalAddr
function rewrite_value_ppc64_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP_PPC64_MOV_DADDR)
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
        v.reset(OP_PPC64_MOV_DADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_lsh16x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh16x16
function rewrite_value_ppc64_op_lsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0xFFF0)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh16x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh16x32
function rewrite_value_ppc64_op_lsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(16)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh16x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh16x64
function rewrite_value_ppc64_op_lsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_PPC64_SL_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(16)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh16x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh16x8
function rewrite_value_ppc64_op_lsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0x00F0)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh32x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh32x16
function rewrite_value_ppc64_op_lsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0xFFE0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh32x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh32x32
function rewrite_value_ppc64_op_lsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh32x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh32x64
function rewrite_value_ppc64_op_lsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_PPC64_SL_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh32x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh32x8
function rewrite_value_ppc64_op_lsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0x00E0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh64x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh64x16
function rewrite_value_ppc64_op_lsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0xFFC0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh64x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh64x32
function rewrite_value_ppc64_op_lsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh64x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh64x64
function rewrite_value_ppc64_op_lsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_PPC64_SL_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh64x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh64x8
function rewrite_value_ppc64_op_lsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0x00C0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh8x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh8x16
function rewrite_value_ppc64_op_lsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0xFFF8)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh8x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh8x32
function rewrite_value_ppc64_op_lsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(8)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh8x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh8x64
function rewrite_value_ppc64_op_lsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_PPC64_SL_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(8)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_lsh8x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpLsh8x8
function rewrite_value_ppc64_op_lsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SLD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0x00F8)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_max32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpMax32F
function rewrite_value_ppc64_op_max32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_XSMAXJDP)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_max64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpMax64F
function rewrite_value_ppc64_op_max64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_XSMAXJDP)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_min32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpMin32F
function rewrite_value_ppc64_op_min32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_XSMINJDP)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_min64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpMin64F
function rewrite_value_ppc64_op_min64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_XSMINJDP)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_mod16 cmd/compile/internal/ssa.rewriteValuePPC64_OpMod16
function rewrite_value_ppc64_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MOD32)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_mod16u cmd/compile/internal/ssa.rewriteValuePPC64_OpMod16u
function rewrite_value_ppc64_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MOD32U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_mod32 cmd/compile/internal/ssa.rewriteValuePPC64_OpMod32
function rewrite_value_ppc64_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_MODSW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MULLW, typ.int32)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_DIVW, typ.int32)
        v1.add_arg2(x, y)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_mod32u cmd/compile/internal/ssa.rewriteValuePPC64_OpMod32u
function rewrite_value_ppc64_op_mod32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_MODUW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MULLW, typ.int32)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_DIVWU, typ.int32)
        v1.add_arg2(x, y)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_mod64 cmd/compile/internal/ssa.rewriteValuePPC64_OpMod64
function rewrite_value_ppc64_op_mod64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_MODSD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MULLD, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_DIVD, typ.int64)
        v1.add_arg2(x, y)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_mod64u cmd/compile/internal/ssa.rewriteValuePPC64_OpMod64u
function rewrite_value_ppc64_op_mod64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_MODUD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_SUB)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MULLD, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_DIVDU, typ.int64)
        v1.add_arg2(x, y)
        v0.add_arg2(y, v1)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_mod8 cmd/compile/internal/ssa.rewriteValuePPC64_OpMod8
function rewrite_value_ppc64_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MOD32)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_mod8u cmd/compile/internal/ssa.rewriteValuePPC64_OpMod8u
function rewrite_value_ppc64_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_MOD32U)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_move cmd/compile/internal/ssa.rewriteValuePPC64_OpMove
function rewrite_value_ppc64_op_move(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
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
        v.reset(OP_PPC64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZLOAD, typ.u_int8)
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
        v.reset(OP_PPC64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZLOAD, typ.u_int16)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_PPC64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVW_ZLOAD, typ.u_int32)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_PPC64_MOV_DSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DLOAD, typ.int64)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_HLOAD, typ.int16)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOVW_ZLOAD, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZLOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOVW_ZLOAD, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 7 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(6)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOVH_ZLOAD, typ.u_int16)
        v2.aux_int = int32_to_aux_int(4)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_MOV_WSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_MOVW_ZLOAD, typ.u_int32)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
        v1.add_arg3(dst, v2, v3)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 8 and buildcfg::goppc64 <= 8 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_PPC64_LOWERED_MOVE)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 8 and s <= 64 and buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_LOWERED_QUAD_MOVE_SHORT)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 8 and buildcfg::goppc64 >= 9 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_PPC64_LOWERED_QUAD_MOVE)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_neq16 cmd/compile/internal/ssa.rewriteValuePPC64_OpNeq16
function rewrite_value_ppc64_op_neq16(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0
                let mutable y = v_1
                if not (x.type.is_signed() and y.type.is_signed()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_NOT_EQUAL)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
                v1.add_arg(x)
                let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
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
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_neq32 cmd/compile/internal/ssa.rewriteValuePPC64_OpNeq32
function rewrite_value_ppc64_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_neq32_f cmd/compile/internal/ssa.rewriteValuePPC64_OpNeq32F
function rewrite_value_ppc64_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_neq64 cmd/compile/internal/ssa.rewriteValuePPC64_OpNeq64
function rewrite_value_ppc64_op_neq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_neq64_f cmd/compile/internal/ssa.rewriteValuePPC64_OpNeq64F
function rewrite_value_ppc64_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_FCMPU, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_neq8 cmd/compile/internal/ssa.rewriteValuePPC64_OpNeq8
function rewrite_value_ppc64_op_neq8(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0
                let mutable y = v_1
                if not (x.type.is_signed() and y.type.is_signed()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_NOT_EQUAL)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
                let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
                v1.add_arg(x)
                let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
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
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_neq_ptr cmd/compile/internal/ssa.rewriteValuePPC64_OpNeqPtr
function rewrite_value_ppc64_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_not cmd/compile/internal/ssa.rewriteValuePPC64_OpNot
function rewrite_value_ppc64_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_PPC64_XO_RCONST)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_off_ptr cmd/compile/internal/ssa.rewriteValuePPC64_OpOffPtr
function rewrite_value_ppc64_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_PPC64_ADD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(off)
        v.add_arg2(v0, ptr)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_add cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ADD
function rewrite_value_ppc64_op_ppc64_add(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let z = v_0
                let l = v_1
                if l.op != OP_PPC64_MULLD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = l.args[1]
                let x = l.args[0]
                if not (buildcfg::goppc64 >= 9 and l.uses == 1 and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_MADDLD)
                v.add_arg3(x, y, z)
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
                let z = v_0
                let l = v_1
                if l.op != OP_PPC64_MULL_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mt = l.type
                let x = aux_int_to_int32(l.aux_int)
                let y = l.args[0]
                if not (buildcfg::goppc64 >= 9 and l.uses == 1 and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_MADDLD)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, mt)
                v0.aux_int = int64_to_aux_int(x as int64)
                v.add_arg3(v0, y, z)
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
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is32_bit(c) and not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_AD_DCONST)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_addc cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ADDC
function rewrite_value_ppc64_op_ppc64_addc(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = aux_int_to_int64(v_1.aux_int)
                if not is16_bit(y) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_ADD_CCONST)
                v.aux_int = int64_to_aux_int(y)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_adde cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ADDE
function rewrite_value_ppc64_op_ppc64_adde(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 or v_2.type != typ.u_int64 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_ADD_CCONST or aux_int_to_int64(v_2_0.aux_int) != -1 {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_2_0_0.aux_int) != 0 {
            break
        }
        v.reset(OP_PPC64_ADDC)
        v.add_arg2(x, y)
        return true
    }
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1
                let c = v_2
                v.reset(OP_PPC64_ADDZE)
                v.add_arg2(y, c)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_ad_dconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ADDconst
function rewrite_value_ppc64_op_ppc64_ad_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let at = v.type
        let z = aux_int_to_int64(v.aux_int)
        let l = v_0
        if l.op != OP_PPC64_MULLD {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (buildcfg::goppc64 >= 9 and l.uses == 1 and clobber(l)) {
            break
        }
        v.reset(OP_PPC64_MADDLD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, at)
        v0.aux_int = int64_to_aux_int(z as int64)
        v.add_arg3(x, y, v0)
        return true
    }
    loop {
        let at = v.type
        let z = aux_int_to_int64(v.aux_int)
        let l = v_0
        if l.op != OP_PPC64_MULL_DCONST {
            break
        }
        let mt = l.type
        let x = aux_int_to_int32(l.aux_int)
        let y = l.args[0]
        if not (buildcfg::goppc64 >= 9 and l.uses == 1 and clobber(l)) {
            break
        }
        v.reset(OP_PPC64_MADDLD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, mt)
        v0.aux_int = int64_to_aux_int(x as int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, at)
        v1.aux_int = int64_to_aux_int(z as int64)
        v.add_arg3(v0, y, v1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c + d) {
            break
        }
        v.reset(OP_PPC64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c + d)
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
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DADDR {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        if not is32_bit(c + (d as int64)) {
            break
        }
        v.reset(OP_PPC64_MOV_DADDR)
        v.aux_int = int32_to_aux_int((c + (d as int64)) as int32)
        v.aux = sym_to_aux(sym)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if x.op != OP_SP or not is32_bit(c) {
            break
        }
        v.reset(OP_PPC64_MOV_DADDR)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SUBF_CCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c + d) {
            break
        }
        v.reset(OP_PPC64_SUBF_CCONST)
        v.aux_int = int64_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_and cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64AND
function rewrite_value_ppc64_op_ppc64_and(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_1.aux_int)
                if not (t.is_unsigned() and t.size() == 1 and m != m as uint8 as int64) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_AN_DCONST)
                v.aux_int = int64_to_aux_int(m as uint8 as int64)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_1.aux_int)
                if not (t.is_unsigned() and t.size() == 2 and m != m as uint16 as int64) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_AN_DCONST)
                v.aux_int = int64_to_aux_int(m as uint16 as int64)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_ROTL_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let r = aux_int_to_int64(v_1.aux_int)
                let x = v_1.args[0]
                if not is_ppc64_word_rotate_mask(m) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(r, m, 32))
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_ROTLW {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let r = v_1.args[1]
                let x = v_1.args[0]
                if not is_ppc64_word_rotate_mask(m) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLWNM)
                v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(0, m, 32))
                v.add_arg2(x, r)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_SR_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let s = aux_int_to_int64(v_1.aux_int)
                if not (merge_ppc64_r_shift_mask(m, s, 32) == 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(0)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_SR_WCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let s = aux_int_to_int64(v_1.aux_int)
                let x = v_1.args[0]
                if not (merge_ppc64_and_srwi(m, s) != 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(merge_ppc64_and_srwi(m, s))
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_SR_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let s = aux_int_to_int64(v_1.aux_int)
                let x = v_1.args[0]
                if not (merge_ppc64_and_srdi(m, s) != 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(merge_ppc64_and_srdi(m, s))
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_SL_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let s = aux_int_to_int64(v_1.aux_int)
                let x = v_1.args[0]
                if not (merge_ppc64_and_sldi(m, s) != 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(merge_ppc64_and_sldi(m, s))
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
                if v_1.op != OP_PPC64_NOR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                if y != v_1.args[0] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_ANDN)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_PPC64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(c & d)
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
                if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != -1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.copy_of(x)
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
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_u16_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_AN_DCONST)
                v.aux_int = int64_to_aux_int(c)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                let y = v_1
                if y.op != OP_PPC64_MOVW_ZREG or not (c & 0xFFFFFFFF == 0xFFFFFFFF) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.copy_of(y)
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
                if v_0.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_0.aux_int) != 0xFFFFFFFF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1
                if y.op != OP_PPC64_MOV_WREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = y.args[0]
                v.reset(OP_PPC64_MOVW_ZREG)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                let x = v_1
                if x.op != OP_PPC64_MOVB_ZLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_AN_DCONST)
                v.aux_int = int64_to_aux_int(c & 0xFF)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_andn cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ANDN
function rewrite_value_ppc64_op_ppc64_andn(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c & ~d)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_an_dconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ANDconst
function rewrite_value_ppc64_op_ppc64_an_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_ROTL_WCONST {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is_ppc64_word_rotate_mask(m) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(r, m, 32))
        v.add_arg(x)
        return true
    }
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_ROTLW {
            break
        }
        let r = v_0.args[1]
        let x = v_0.args[0]
        if not is_ppc64_word_rotate_mask(m) {
            break
        }
        v.reset(OP_PPC64_RLWNM)
        v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(0, m, 32))
        v.add_arg2(x, r)
        return true
    }
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        if not (merge_ppc64_r_shift_mask(m, s, 32) == 0) {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_and_srwi(m, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_srwi(m, s))
        v.add_arg(x)
        return true
    }
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_and_srdi(m, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_srdi(m, s))
        v.add_arg(x)
        return true
    }
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SL_DCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_and_sldi(m, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_sldi(m, s))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_PPC64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & d)
        v.add_arg(x)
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
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_PPC64_MOVB_ZREG or not (c & 0xFF == 0xFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0xFF or v_0.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_MOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let y = v_0
        if y.op != OP_PPC64_MOVH_ZREG or not (c & 0xFFFF == 0xFFFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0xFFFF or v_0.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_MOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & 0xFF)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & 0xFFFF)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & 0xFFFFFFFF)
        v.add_arg(x)
        return true
    }
    loop {
        let m = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_RLWINM {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let y = v_0.args[0]
        if not (merge_ppc64_and_rlwinm(m as uint32, r) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_rlwinm(m as uint32, r))
        v.add_arg(y)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 1 {
            break
        }
        let z = v_0
        if z.op != OP_PPC64_SRA_DCONST or aux_int_to_int64(z.aux_int) != 63 {
            break
        }
        let x = z.args[0]
        if not (z.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_brd cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64BRD
function rewrite_value_ppc64_op_ppc64_brd(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_DLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOVDB_RLOAD, typ.u_int64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_DLOADIDX {
            break
        }
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVDB_RLOADIDX, typ.int64)
        v.copy_of(v0)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_brh cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64BRH
function rewrite_value_ppc64_op_ppc64_brh(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOVHB_RLOAD, typ.u_int16)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOADIDX {
            break
        }
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVHB_RLOADIDX, typ.int16)
        v.copy_of(v0)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_brw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64BRW
function rewrite_value_ppc64_op_ppc64_brw(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVW_ZLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOVWB_RLOAD, typ.u_int32)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg(ptr)
        v0.add_arg2(v1, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVW_ZLOADIDX {
            break
        }
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVWB_RLOADIDX, typ.int32)
        v.copy_of(v0)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_clrlsldi cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CLRLSLDI
function rewrite_value_ppc64_op_ppc64_clrlsldi(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_clrlsldi_srw(c as int64, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_clrlsldi_srw(c as int64, s))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_clrlsldi_srd(c as int64, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_clrlsldi_srd(c as int64, s))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let i = v_0
        if i.op != OP_PPC64_RLWINM {
            break
        }
        let s = aux_int_to_int64(i.aux_int)
        let x = i.args[0]
        if not (merge_ppc64_clrlsldi_rlwinm(c, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_clrlsldi_rlwinm(c, s))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmp cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMP
function rewrite_value_ppc64_op_ppc64_cmp(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is16_bit(c) {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not is16_bit(c) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmpu cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPU
function rewrite_value_ppc64_op_ppc64_cmpu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_u16_bit(c) {
            break
        }
        v.reset(OP_PPC64_CMP_UCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not is_u16_bit(c) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPU, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmp_uconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPUconst
function rewrite_value_ppc64_op_ppc64_cmp_uconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if not (d as uint64 > c as uint64) {
            break
        }
        v.reset(OP_PPC64_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x == y) {
            break
        }
        v.reset(OP_PPC64_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint64 < y as uint64) {
            break
        }
        v.reset(OP_PPC64_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint64 > y as uint64) {
            break
        }
        v.reset(OP_PPC64_FLAG_GT)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let a = v_0
        if a.op != OP_PPC64_AN_DCONST {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmpw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPW
function rewrite_value_ppc64_op_ppc64_cmpw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_PPC64_CMPW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_0.args[0]
        let y = v_1
        v.reset(OP_PPC64_CMPW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is16_bit(c) {
            break
        }
        v.reset(OP_PPC64_CMP_WCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not is16_bit(c) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMP_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmpwu cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPWU
function rewrite_value_ppc64_op_ppc64_cmpwu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_PPC64_CMPWU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        let y = v_1
        v.reset(OP_PPC64_CMPWU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_u16_bit(c) {
            break
        }
        v.reset(OP_PPC64_CMPW_UCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        if not is_u16_bit(c) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_PPC64_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CMPWU, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmpw_uconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPWUconst
function rewrite_value_ppc64_op_ppc64_cmpw_uconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if not (d as uint64 > c as uint64) {
            break
        }
        v.reset(OP_PPC64_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 == y as int32) {
            break
        }
        v.reset(OP_PPC64_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint32 < y as uint32) {
            break
        }
        v.reset(OP_PPC64_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint32 > y as uint32) {
            break
        }
        v.reset(OP_PPC64_FLAG_GT)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let a = v_0
        if a.op != OP_PPC64_AN_DCONST {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cmp_wconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPWconst
function rewrite_value_ppc64_op_ppc64_cmp_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 == y as int32) {
            break
        }
        v.reset(OP_PPC64_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 < y as int32) {
            break
        }
        v.reset(OP_PPC64_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 > y as int32) {
            break
        }
        v.reset(OP_PPC64_FLAG_GT)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let a = v_0
        if a.op != OP_PPC64_AN_DCONST {
            break
        }
        v.reset(OP_PPC64_CM_PCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(a)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_cm_pconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64CMPconst
function rewrite_value_ppc64_op_ppc64_cm_pconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x == y) {
            break
        }
        v.reset(OP_PPC64_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x < y) {
            break
        }
        v.reset(OP_PPC64_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x > y) {
            break
        }
        v.reset(OP_PPC64_FLAG_GT)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_equal cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64Equal
function rewrite_value_ppc64_op_ppc64_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_EQUAL)
        v.add_arg(x)
        return true
    }
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(2)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_fabs cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FABS
function rewrite_value_ppc64_op_ppc64_fabs(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMOV_DCONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        v.reset(OP_PPC64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(math::abs(x))
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fadd cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FADD
function rewrite_value_ppc64_op_ppc64_fadd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_PPC64_FMUL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let mutable x = v_0_0
                        let y = v_0_1
                        let z = v_1
                        if not x.block.func.use_fma(v) {
                            (i1, v_0_0, v_0_1) = (i1 + 1, v_0_1, v_0_0)
                            continue
                        }
                        v.reset(OP_PPC64_FMADD)
                        v.add_arg3(x, y, z)
                        return true
                        (i1, v_0_0, v_0_1) = (i1 + 1, v_0_1, v_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fadds cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FADDS
function rewrite_value_ppc64_op_ppc64_fadds(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_PPC64_FMULS {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0.args[1]
                let mutable v_0_0 = v_0.args[0]
                let mutable v_0_1 = v_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        let mutable x = v_0_0
                        let y = v_0_1
                        let z = v_1
                        if not x.block.func.use_fma(v) {
                            (i1, v_0_0, v_0_1) = (i1 + 1, v_0_1, v_0_0)
                            continue
                        }
                        v.reset(OP_PPC64_FMADDS)
                        v.add_arg3(x, y, z)
                        return true
                        (i1, v_0_0, v_0_1) = (i1 + 1, v_0_1, v_0_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fceil cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FCEIL
function rewrite_value_ppc64_op_ppc64_fceil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMOV_DCONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        v.reset(OP_PPC64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(math::ceil(x))
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_ffloor cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FFLOOR
function rewrite_value_ppc64_op_ppc64_ffloor(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMOV_DCONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        v.reset(OP_PPC64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(math::floor(x))
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_f_greater_equal cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FGreaterEqual
function rewrite_value_ppc64_op_ppc64_f_greater_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SETBC, typ.int32)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg(cmp)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SETBC, typ.int32)
        v1.aux_int = int32_to_aux_int(1)
        v1.add_arg(cmp)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_f_greater_than cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FGreaterThan
function rewrite_value_ppc64_op_ppc64_f_greater_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_f_less_equal cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FLessEqual
function rewrite_value_ppc64_op_ppc64_f_less_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SETBC, typ.int32)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg(cmp)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SETBC, typ.int32)
        v1.aux_int = int32_to_aux_int(0)
        v1.add_arg(cmp)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_f_less_than cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FLessThan
function rewrite_value_ppc64_op_ppc64_f_less_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_fmov_dload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FMOVDload
function rewrite_value_ppc64_op_ppc64_fmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_PPC64_MTVSRD)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_FMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fmov_dstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FMOVDstore
function rewrite_value_ppc64_op_ppc64_fmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MTVSRD {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fmov_sload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FMOVSload
function rewrite_value_ppc64_op_ppc64_fmov_sload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_FMOV_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fmov_sstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FMOVSstore
function rewrite_value_ppc64_op_ppc64_fmov_sstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_FMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fneg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FNEG
function rewrite_value_ppc64_op_ppc64_fneg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FABS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_FNABS)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FNABS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_FABS)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fsqrt cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FSQRT
function rewrite_value_ppc64_op_ppc64_fsqrt(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMOV_DCONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        if not (x >= 0) {
            break
        }
        v.reset(OP_PPC64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(math::sqrt(x))
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fsub cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FSUB
function rewrite_value_ppc64_op_ppc64_fsub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMUL {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0_0
                let y = v_0_1
                let z = v_1
                if not x.block.func.use_fma(v) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_PPC64_FMSUB)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_fsubs cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FSUBS
function rewrite_value_ppc64_op_ppc64_fsubs(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMULS {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let mutable x = v_0_0
                let y = v_0_1
                let z = v_1
                if not x.block.func.use_fma(v) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_PPC64_FMSUBS)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_ftrunc cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64FTRUNC
function rewrite_value_ppc64_op_ppc64_ftrunc(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FMOV_DCONST {
            break
        }
        let x = aux_int_to_float64(v_0.aux_int)
        v.reset(OP_PPC64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(math::trunc(x))
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_greater_equal cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64GreaterEqual
function rewrite_value_ppc64_op_ppc64_greater_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_LESS_EQUAL)
        v.add_arg(x)
        return true
    }
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_greater_than cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64GreaterThan
function rewrite_value_ppc64_op_ppc64_greater_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_LESS_THAN)
        v.add_arg(x)
        return true
    }
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_isel cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ISEL
function rewrite_value_ppc64_op_ppc64_isel(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_2.aux_int) != 0 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_2_0.aux_int) != 1 {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_PPC64_SETBC {
            break
        }
        let c = aux_int_to_int32(v_2_0_0.aux_int)
        let cmp = v_2_0_0.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_2.aux_int) != 0 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_SETBC {
            break
        }
        let c = aux_int_to_int32(v_2_0.aux_int)
        let cmp = v_2_0.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_CMP_WCONST or aux_int_to_int32(v_2.aux_int) != 0 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_SETBC {
            break
        }
        let c = aux_int_to_int32(v_2_0.aux_int)
        let cmp = v_2_0.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_2.aux_int) != 0 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_SETBCR {
            break
        }
        let c = aux_int_to_int32(v_2_0.aux_int)
        let cmp = v_2_0.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(c + 4)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_CMP_WCONST or aux_int_to_int32(v_2.aux_int) != 0 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_SETBCR {
            break
        }
        let c = aux_int_to_int32(v_2_0.aux_int)
        let cmp = v_2_0.args[0]
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(c + 4)
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_LT {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_GT {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_LT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 6 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_GT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_GT {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_LT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 5 {
            break
        }
        let x = v_1
        if v_2.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 5 {
            break
        }
        let x = v_1
        if v_2.op != OP_PPC64_FLAG_LT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 5 {
            break
        }
        let y = v_0
        if v_2.op != OP_PPC64_FLAG_GT {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_LT {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_GT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 4 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 4 {
            break
        }
        let x = v_0
        if v_2.op != OP_PPC64_FLAG_GT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 4 {
            break
        }
        let y = v_1
        if v_2.op != OP_PPC64_FLAG_LT {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_2.args[0]
        if not (n % 4 == 0) {
            break
        }
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(n + 1)
        v.add_arg3(x, y, bool_val)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_2.args[0]
        if not (n % 4 == 1) {
            break
        }
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(n - 1)
        v.add_arg3(x, y, bool_val)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let x = v_0
        let y = v_1
        if v_2.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_2.args[0]
        if not (n % 4 == 2) {
            break
        }
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg3(x, y, bool_val)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_less_equal cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64LessEqual
function rewrite_value_ppc64_op_ppc64_less_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_GREATER_EQUAL)
        v.add_arg(x)
        return true
    }
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_less_than cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64LessThan
function rewrite_value_ppc64_op_ppc64_less_than(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_GREATER_THAN)
        v.add_arg(x)
        return true
    }
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_cr cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64LoweredPanicBoundsCR
function rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_cr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: p.c, cy: c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64LoweredPanicBoundsRC
function rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_PPC64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64LoweredPanicBoundsRR
function rewrite_value_ppc64_op_ppc64_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_PPC64_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mfvsrd cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MFVSRD
function rewrite_value_ppc64_op_ppc64_mfvsrd(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_PPC64_FMOV_DCONST {
            break
        }
        let c = aux_int_to_float64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(math::float64bits(c) as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_FMOV_DLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_MOV_DLOAD, typ.int64)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movb_zload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBZload
function rewrite_value_ppc64_op_ppc64_movb_zload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let mem = v_1
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movb_zloadidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBZloadidx
function rewrite_value_ppc64_op_ppc64_movb_zloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOVB_ZLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movb_zreg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBZreg
function rewrite_value_ppc64_op_ppc64_movb_zreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let y = v_0
        if y.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(y.aux_int)
        if not (c as uint64 <= 0xFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mutable x = v_0.args[0]
        if not (x.type.size() == 8) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 56) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 24) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVB_ZREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_MOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let s = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_and_srwi(0xFF, s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_srwi(0xFF, s))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_RLWINM {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let y = v_0.args[0]
        if not (merge_ppc64_and_rlwinm(0xFF, r) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_rlwinm(0xFF, r))
        v.add_arg(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_OR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_XOR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_XOR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_AND {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_AND, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_OR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVH_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_XOR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVH_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_XOR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_AND {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVH_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_AND, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_OR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVB_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_XOR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVB_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_XOR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_AND {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVB_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVB_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_AND, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let z_0 = z.args[0]
        if z_0.op != OP_PPC64_MOVB_ZLOAD {
            break
        }
        v.copy_of(z)
        return true
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AND {
            break
        }
        _ = z.args[1]
        let mutable z_0 = z.args[0]
        let mutable z_1 = z.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if z_1.op != OP_PPC64_MOVB_ZLOAD {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                v.copy_of(z)
                return true
                (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVB_ZLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVB_ZLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_SELECT0 {
            break
        }
        let x_0 = x.args[0]
        if x_0.op != OP_PPC64_LOWERED_ATOMIC_LOAD8 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (is8_bit_int(t) and not t.is_signed()) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint8 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_breg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBreg
function rewrite_value_ppc64_op_ppc64_mov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let y = v_0
        if y.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(y.aux_int)
        if not (c as uint64 <= 0x7F) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mutable x = v_0.args[0]
        if not (x.type.size() == 8) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c > 56) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c == 56) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 56) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c > 24) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c == 24) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 24) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_BREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_MOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (is8_bit_int(t) and t.is_signed()) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int8 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_bstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBstore
function rewrite_value_ppc64_op_ppc64_mov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_1_0.args[0]
        let mem = v_2
        if not (c <= 8) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_1_0.args[0]
        let mem = v_2
        if not (c <= 8) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_1_0.args[0]
        let mem = v_2
        if not (c <= 24) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_1_0.args[0]
        let mem = v_2
        if not (c <= 24) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_bstoreidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBstoreidx
function rewrite_value_ppc64_op_ppc64_mov_bstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_2_0.args[0]
        let mem = v_3
        if not (c <= 8) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg4(ptr, idx, v0, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_2_0.args[0]
        let mem = v_3
        if not (c <= 8) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg4(ptr, idx, v0, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_2_0.args[0]
        let mem = v_3
        if not (c <= 24) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg4(ptr, idx, v0, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_2.aux_int)
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_2_0.args[0]
        let mem = v_3
        if not (c <= 24) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SR_WCONST, typ.u_int32)
        v0.aux_int = int64_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg4(ptr, idx, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_bstorezero cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVBstorezero
function rewrite_value_ppc64_op_ppc64_mov_bstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not ((supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2)) or is16_bit((off1 as int64) + off2)) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let x = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (x.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_daddr cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVDaddr
function rewrite_value_ppc64_op_ppc64_mov_daddr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        if not (sym == nil and n == 0) {
            break
        }
        v.copy_of(p)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if not (sym == nil and n == 0 and (ptr.op == OP_ARG_INT_REG or ptr.op == OP_PHI)) {
            break
        }
        v.copy_of(ptr)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_dload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVDload
function rewrite_value_ppc64_op_ppc64_mov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_FMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_PPC64_MFVSRD)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let mem = v_1
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_DLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_dloadidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVDloadidx
function rewrite_value_ppc64_op_ppc64_mov_dloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not ((is16_bit(c) and c % 4 == 0) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not ((is16_bit(c) and c % 4 == 0) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_dstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVDstore
function rewrite_value_ppc64_op_ppc64_mov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MFVSRD {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_FMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let r = v_1
        if r.op != OP_PPC64_BRD {
            break
        }
        let val = r.args[0]
        let mem = v_2
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVDB_RSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg(ptr)
        v.add_arg3(v0, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_BSWAP64 {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVDB_RSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg(ptr)
        v.add_arg3(v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_dstoreidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVDstoreidx
function rewrite_value_ppc64_op_ppc64_mov_dstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not ((is16_bit(c) and c % 4 == 0) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        if not ((is16_bit(c) and c % 4 == 0) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        let r = v_2
        if r.op != OP_PPC64_BRD {
            break
        }
        let val = r.args[0]
        let mem = v_3
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVDB_RSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_BSWAP64 {
            break
        }
        let val = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOVDB_RSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_dstorezero cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVDstorezero
function rewrite_value_ppc64_op_ppc64_mov_dstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not ((supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2)) or is16_bit((off1 as int64) + off2)) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let x = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (x.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movhb_rstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHBRstore
function rewrite_value_ppc64_op_ppc64_movhb_rstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVHB_RSTORE)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVHB_RSTORE)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVHB_RSTORE)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVHB_RSTORE)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movh_zload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHZload
function rewrite_value_ppc64_op_ppc64_movh_zload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOVH_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOVH_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let mem = v_1
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVH_ZLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movh_zloadidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHZloadidx
function rewrite_value_ppc64_op_ppc64_movh_zloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOVH_ZLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOVH_ZLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movh_zreg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHZreg
function rewrite_value_ppc64_op_ppc64_movh_zreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let y = v_0
        if y.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(y.aux_int)
        if not (c as uint64 <= 0xFFFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mutable x = v_0.args[0]
        if not (x.type.size() <= 16) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 48) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 16) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_RLWINM {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let y = v_0.args[0]
        if not (merge_ppc64_and_rlwinm(0xFFFF, r) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_rlwinm(0xFFFF, r))
        v.add_arg(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVH_ZREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVB_ZREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVHB_RLOAD {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = y.args[0]
        v.reset(OP_PPC64_MOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_OR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVH_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_XOR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVH_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_XOR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_AND {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVH_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_AND, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_OR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVH_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVH_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_XOR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVH_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVH_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_XOR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_AND {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVH_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVH_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_AND, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let z_0 = z.args[0]
        if z_0.op != OP_PPC64_MOVB_ZLOAD {
            break
        }
        v.copy_of(z)
        return true
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AND {
            break
        }
        _ = z.args[1]
        let mutable z_0 = z.args[0]
        let mutable z_1 = z.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if z_1.op != OP_PPC64_MOVH_ZLOAD {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                v.copy_of(z)
                return true
                (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
            }
        }
        break
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let z_0 = z.args[0]
        if z_0.op != OP_PPC64_MOVH_ZLOAD {
            break
        }
        v.copy_of(z)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVB_ZLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVB_ZLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not ((is8_bit_int(t) or is16_bit_int(t)) and not t.is_signed()) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint16 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_hload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHload
function rewrite_value_ppc64_op_ppc64_mov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let mem = v_1
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_HLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_hloadidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHloadidx
function rewrite_value_ppc64_op_ppc64_mov_hloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_hreg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHreg
function rewrite_value_ppc64_op_ppc64_mov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let y = v_0
        if y.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(y.aux_int)
        if not (c as uint64 <= 0x7FFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mutable x = v_0.args[0]
        if not (x.type.size() <= 16) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c > 48) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c == 48) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 48) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c > 16) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 16) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c == 16) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_HREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_BREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = y.args[0]
        v.reset(OP_PPC64_MOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_HLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_HLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not ((is8_bit_int(t) or is16_bit_int(t)) and t.is_signed()) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int16 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_hstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHstore
function rewrite_value_ppc64_op_ppc64_mov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_PPC64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let r = v_1
        if r.op != OP_PPC64_BRH {
            break
        }
        let val = r.args[0]
        let mem = v_2
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVHB_RSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg(ptr)
        v.add_arg3(v0, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_BSWAP16 {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVHB_RSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg(ptr)
        v.add_arg3(v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_hstoreidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHstoreidx
function rewrite_value_ppc64_op_ppc64_mov_hstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        let r = v_2
        if r.op != OP_PPC64_BRH {
            break
        }
        let val = r.args[0]
        let mem = v_3
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVHB_RSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_BSWAP16 {
            break
        }
        let val = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOVHB_RSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_hstorezero cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVHstorezero
function rewrite_value_ppc64_op_ppc64_mov_hstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not ((supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2)) or is16_bit((off1 as int64) + off2)) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let x = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (x.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movwb_rstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWBRstore
function rewrite_value_ppc64_op_ppc64_movwb_rstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVWB_RSTORE)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVWB_RSTORE)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movw_zload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWZload
function rewrite_value_ppc64_op_ppc64_movw_zload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOVW_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOVW_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let mem = v_1
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVW_ZLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movw_zloadidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWZloadidx
function rewrite_value_ppc64_op_ppc64_movw_zloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOVW_ZLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOVW_ZLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_movw_zreg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWZreg
function rewrite_value_ppc64_op_ppc64_movw_zreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let y = v_0
        if y.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(y.aux_int)
        if not (c as uint64 <= 0xFFFFFFFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_AND {
            break
        }
        let mutable y_0 = y.args[0]
        let mutable y_1 = y.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if y_0.op != OP_PPC64_MOV_DCONST {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let c = aux_int_to_int64(y_0.aux_int)
                if not (c as uint64 <= 0xFFFFFFFF) {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                v.copy_of(y)
                return true
                (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVW_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mutable x = v_0.args[0]
        if not (x.type.size() <= 32) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 32) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_RLWINM {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let y = v_0.args[0]
        if not (merge_ppc64_movwzreg_rlwinm(r) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_movwzreg_rlwinm(r))
        v.add_arg(y)
        return true
    }
    loop {
        let w = v_0
        if w.op != OP_PPC64_SL_WCONST {
            break
        }
        v.copy_of(w)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVW_ZREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVH_ZREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVB_ZREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVHB_RLOAD {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVWB_RLOAD {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = y.args[0]
        v.reset(OP_PPC64_MOVW_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_OR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVW_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_OR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_XOR {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVW_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_XOR, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_AND {
            break
        }
        let t = v_0.type
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                if v_0_1.op != OP_PPC64_MOVW_ZREG {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let y = v_0_1.args[0]
                v.reset(OP_PPC64_MOVW_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_PPC64_AND, t)
                v0.add_arg2(x, y)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let z_0 = z.args[0]
        if z_0.op != OP_PPC64_MOVB_ZLOAD {
            break
        }
        v.copy_of(z)
        return true
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AND {
            break
        }
        _ = z.args[1]
        let mutable z_0 = z.args[0]
        let mutable z_1 = z.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if z_1.op != OP_PPC64_MOVW_ZLOAD {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                v.copy_of(z)
                return true
                (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
            }
        }
        break
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let z_0 = z.args[0]
        if z_0.op != OP_PPC64_MOVH_ZLOAD {
            break
        }
        v.copy_of(z)
        return true
    }
    loop {
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let z_0 = z.args[0]
        if z_0.op != OP_PPC64_MOVW_ZLOAD {
            break
        }
        v.copy_of(z)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVB_ZLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVB_ZLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVH_ZLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVW_ZLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOVW_ZLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_SELECT0 {
            break
        }
        let x_0 = x.args[0]
        if x_0.op != OP_PPC64_LOWERED_ATOMIC_LOAD32 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not ((is8_bit_int(t) or is16_bit_int(t) or is32_bit_int(t)) and not t.is_signed()) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_wload cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWload
function rewrite_value_ppc64_op_ppc64_mov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let mem = v_1
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_WLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_wloadidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWloadidx
function rewrite_value_ppc64_op_ppc64_mov_wloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not ((is16_bit(c) and c % 4 == 0) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not ((is16_bit(c) and c % 4 == 0) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_wreg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWreg
function rewrite_value_ppc64_op_ppc64_mov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let y = v_0
        if y.op != OP_PPC64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(y.aux_int)
        if not (c as uint64 <= 0xFFFF) {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_AND {
            break
        }
        let mutable y_0 = y.args[0]
        let mutable y_1 = y.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if y_0.op != OP_PPC64_MOV_DCONST {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let c = aux_int_to_int64(y_0.aux_int)
                if not (c as uint64 <= 0x7FFFFFFF) {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                v.copy_of(y)
                return true
                (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOV_BREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOV_HREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_WREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_WCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mutable x = v_0.args[0]
        if not (x.type.size() <= 32) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c > 32) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SRA_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c >= 32) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SR_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (c == 32) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_WREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_HREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOV_BREG {
            break
        }
        v.copy_of(y)
        return true
    }
    loop {
        let y = v_0
        if y.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = y.args[0]
        v.reset(OP_PPC64_MOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_HLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_HLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_WLOAD {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_WLOADIDX {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not ((is8_bit_int(t) or is16_bit_int(t) or is32_bit_int(t)) and t.is_signed()) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_wstore cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWstore
function rewrite_value_ppc64_op_ppc64_mov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is16_bit((off1 as int64) + off2) or (supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2))) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (ptr.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != 0 {
            break
        }
        let mem = v_2
        v.reset(OP_PPC64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let sym = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_ADD {
            break
        }
        let idx = p.args[1]
        let ptr = p.args[0]
        let val = v_1
        let mem = v_2
        if not (sym == nil and p.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let r = v_1
        if r.op != OP_PPC64_BRW {
            break
        }
        let val = r.args[0]
        let mem = v_2
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVWB_RSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg(ptr)
        v.add_arg3(v0, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_BSWAP32 {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_PPC64_MOVWB_RSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DADDR, ptr.type)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg(ptr)
        v.add_arg3(v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_wstoreidx cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWstoreidx
function rewrite_value_ppc64_op_ppc64_mov_wstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let val = v_2
        let mem = v_3
        if not (is16_bit(c) or (buildcfg::goppc64 >= 10 and is32_bit(c))) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        let r = v_2
        if r.op != OP_PPC64_BRW {
            break
        }
        let val = r.args[0]
        let mem = v_3
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_PPC64_MOVWB_RSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_BSWAP32 {
            break
        }
        let val = v_2.args[0]
        let mem = v_3
        v.reset(OP_PPC64_MOVWB_RSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mov_wstorezero cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MOVWstorezero
function rewrite_value_ppc64_op_ppc64_mov_wstorezero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        let mem = v_1
        if not ((supports_ppc64_pc_rel() and is32_bit((off1 as int64) + off2)) or is16_bit((off1 as int64) + off2)) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let p = v_0
        if p.op != OP_PPC64_MOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(p.aux_int)
        let sym2 = aux_to_sym(p.aux)
        let x = p.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and ((is16_bit((off1 + off2) as int64) and (x.op != OP_SB or p.uses == 1)) or (supports_ppc64_pc_rel() and is32_bit((off1 + off2) as int64)))) {
            break
        }
        v.reset(OP_PPC64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mtvsrd cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MTVSRD
function rewrite_value_ppc64_op_ppc64_mtvsrd(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if not (not math::is_nan(math::float64frombits(c as uint64))) {
            break
        }
        v.reset(OP_PPC64_FMOV_DCONST)
        v.aux_int = float64_to_aux_int(math::float64frombits(c as uint64))
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_PPC64_MOV_DLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_PPC64_FMOV_DLOAD, typ.float64)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mulld cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MULLD
function rewrite_value_ppc64_op_ppc64_mulld(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is16_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_MULL_DCONST)
                v.aux_int = int32_to_aux_int(c as int32)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_mullw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64MULLW
function rewrite_value_ppc64_op_ppc64_mullw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is16_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_MULL_WCONST)
                v.aux_int = int32_to_aux_int(c as int32)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_neg cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64NEG
function rewrite_value_ppc64_op_ppc64_neg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_AD_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(-c) {
            break
        }
        v.reset(OP_PPC64_SUBF_CCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SUBF_CCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(-c) {
            break
        }
        v.reset(OP_PPC64_AD_DCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SUB {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_PPC64_SUB)
        v.add_arg2(y, x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_NEG {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_nor cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64NOR
function rewrite_value_ppc64_op_ppc64_nor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_PPC64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(~(c | d))
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_not_equal cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64NotEqual
function rewrite_value_ppc64_op_ppc64_not_equal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_NOT_EQUAL)
        v.add_arg(x)
        return true
    }
    loop {
        let cmp = v_0
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(2)
        v.add_arg(cmp)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_ppc64_or cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64OR
function rewrite_value_ppc64_op_ppc64_or(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_1.aux_int)
                if not (t.is_unsigned() and t.size() == 1 and m != m as uint8 as int64) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_O_RCONST)
                v.aux_int = int64_to_aux_int(m as uint8 as int64)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_1.aux_int)
                if not (t.is_unsigned() and t.size() == 2 and m != m as uint16 as int64) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_O_RCONST)
                v.aux_int = int64_to_aux_int(m as uint16 as int64)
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
                if v_1.op != OP_PPC64_NOR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                if y != v_1.args[0] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_ORN)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_PPC64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(c | d)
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
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_u32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_O_RCONST)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_orn cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ORN
function rewrite_value_ppc64_op_ppc64_orn(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(c | ~d)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_o_rconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ORconst
function rewrite_value_ppc64_op_ppc64_o_rconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_O_RCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_PPC64_O_RCONST)
        v.aux_int = int64_to_aux_int(c | d)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != -1 {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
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
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_rlwinm cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64RLWINM
function rewrite_value_ppc64_op_ppc64_rlwinm(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let r = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let u = v_0.args[0]
        if not (merge_ppc64_rlwinm_and(r, 0xFFFF) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_rlwinm_and(r, 0xFFFF))
        v.add_arg(u)
        return true
    }
    loop {
        let r = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let a = aux_int_to_int64(v_0.aux_int)
        let u = v_0.args[0]
        if not (merge_ppc64_rlwinm_and(r, a as uint32) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_rlwinm_and(r, a as uint32))
        v.add_arg(u)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_rotl cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ROTL
function rewrite_value_ppc64_op_ppc64_rotl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_ROT_LCONST)
        v.aux_int = int64_to_aux_int(c & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_rotlw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ROTLW
function rewrite_value_ppc64_op_ppc64_rotlw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_ROTL_WCONST)
        v.aux_int = int64_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_rotl_wconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64ROTLWconst
function rewrite_value_ppc64_op_ppc64_rotl_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let r = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AND {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let m = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_1
                if not is_ppc64_word_rotate_mask(m) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(r, rotate_left32(m, r), 32))
                v.add_arg(x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let r = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let m = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is_ppc64_word_rotate_mask(m) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(encode_ppc64_rotate_mask(r, rotate_left32(m, r), 32))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_setbc cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SETBC
function rewrite_value_ppc64_op_ppc64_setbc(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(bool_val)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(bool_val)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(2)
        v.add_arg(bool_val)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg(bool_val)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let a = v_0.args[0]
        if a.op != OP_PPC64_AN_DCONST or aux_int_to_int64(a.aux_int) != 1 {
            break
        }
        v.reset(OP_PPC64_XO_RCONST)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg(a)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let a = v_0.args[0]
        if a.op != OP_PPC64_AND {
            break
        }
        let z = a.args[1]
        let y = a.args[0]
        if not (a.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
        v1.add_arg2(y, z)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let o = v_0.args[0]
        if o.op != OP_PPC64_OR {
            break
        }
        let z = o.args[1]
        let y = o.args[0]
        if not (o.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
        v1.add_arg2(y, z)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let a = v_0.args[0]
        if a.op != OP_PPC64_XOR {
            break
        }
        let z = a.args[1]
        let y = a.args[0]
        if not (a.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
        v1.add_arg2(y, z)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_setbcr cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SETBCR
function rewrite_value_ppc64_op_ppc64_setbcr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_FLAG_EQ {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_FLAG_LT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_FLAG_GT {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(bool_val)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 or v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(0)
        v.add_arg(bool_val)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(2)
        v.add_arg(bool_val)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_PPC64_INVERT_FLAGS {
            break
        }
        let bool_val = v_0.args[0]
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg(bool_val)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let a = v_0.args[0]
        if a.op != OP_PPC64_AN_DCONST or aux_int_to_int64(a.aux_int) != 1 {
            break
        }
        v.copy_of(a)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let a = v_0.args[0]
        if a.op != OP_PPC64_AND {
            break
        }
        let z = a.args[1]
        let y = a.args[0]
        if not (a.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
        v1.add_arg2(y, z)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let o = v_0.args[0]
        if o.op != OP_PPC64_OR {
            break
        }
        let z = o.args[1]
        let y = o.args[0]
        if not (o.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
        v1.add_arg2(y, z)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 2 or v_0.op != OP_PPC64_CM_PCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let a = v_0.args[0]
        if a.op != OP_PPC64_XOR {
            break
        }
        let z = a.args[1]
        let y = a.args[0]
        if not (a.uses == 1) {
            break
        }
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
        v1.add_arg2(y, z)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sld cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SLD
function rewrite_value_ppc64_op_ppc64_sld(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_SL_DCONST)
        v.aux_int = int64_to_aux_int((c & 63) | (((c >> 6) & 1) * 63))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sl_dconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SLDconst
function rewrite_value_ppc64_op_ppc64_sl_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let l = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SR_WCONST {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_sldi_srw(l, r) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_sldi_srw(l, r))
        v.add_arg(x)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_RLWINM {
            break
        }
        let r = aux_int_to_int64(v_0.aux_int)
        let y = v_0.args[0]
        if not (merge_ppc64_sldi_rlwinm(s, r) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_sldi_rlwinm(s, r))
        v.add_arg(y)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = z.args[0]
        if not (c < 8 and z.uses == 1) {
            break
        }
        v.reset(OP_PPC64_CLRLSLDI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 56, 63, 64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = z.args[0]
        if not (c < 16 and z.uses == 1) {
            break
        }
        v.reset(OP_PPC64_CLRLSLDI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 48, 63, 64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let x = z.args[0]
        if not (c < 32 and z.uses == 1) {
            break
        }
        v.reset(OP_PPC64_CLRLSLDI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 32, 63, 64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let d = aux_int_to_int64(z.aux_int)
        let x = z.args[0]
        if not (z.uses == 1 and is_ppc64_valid_shift_mask(d) and c <= 64 - get_ppc64_shift_mask_length(d)) {
            break
        }
        v.reset(OP_PPC64_CLRLSLDI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 64 - get_ppc64_shift_mask_length(d), 63, 64))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_AND {
            break
        }
        _ = z.args[1]
        let mutable z_0 = z.args[0]
        let mutable z_1 = z.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if z_0.op != OP_PPC64_MOV_DCONST {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                let d = aux_int_to_int64(z_0.aux_int)
                let x = z_1
                if not (z.uses == 1 and is_ppc64_valid_shift_mask(d) and c <= 64 - get_ppc64_shift_mask_length(d)) {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                v.reset(OP_PPC64_CLRLSLDI)
                v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 64 - get_ppc64_shift_mask_length(d), 63, 64))
                v.add_arg(x)
                return true
                (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
            }
        }
        break
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_ADD {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c < 63) {
            break
        }
        v.reset(OP_PPC64_SL_DCONST)
        v.aux_int = int64_to_aux_int(c + 1)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = z.args[0]
        if not (c < 32 and buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_EXTSWS_LCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_slw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SLW
function rewrite_value_ppc64_op_ppc64_slw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_SL_WCONST)
        v.aux_int = int64_to_aux_int((c & 31) | (((c >> 5) & 1) * 31))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sl_wconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SLWconst
function rewrite_value_ppc64_op_ppc64_sl_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_MOVW_ZREG {
            break
        }
        let w = v_0.args[0]
        v.reset(OP_PPC64_SL_WCONST)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg(w)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOVB_ZREG {
            break
        }
        let x = z.args[0]
        if not (z.uses == 1 and c < 8) {
            break
        }
        v.reset(OP_PPC64_CLRLSLWI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 24, 31, 32))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOVH_ZREG {
            break
        }
        let x = z.args[0]
        if not (z.uses == 1 and c < 16) {
            break
        }
        v.reset(OP_PPC64_CLRLSLWI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 16, 31, 32))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_AN_DCONST {
            break
        }
        let d = aux_int_to_int64(z.aux_int)
        let x = z.args[0]
        if not (z.uses == 1 and is_ppc64_valid_shift_mask(d) and c <= 32 - get_ppc64_shift_mask_length(d)) {
            break
        }
        v.reset(OP_PPC64_CLRLSLWI)
        v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 32 - get_ppc64_shift_mask_length(d), 31, 32))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_AND {
            break
        }
        _ = z.args[1]
        let mutable z_0 = z.args[0]
        let mutable z_1 = z.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if z_0.op != OP_PPC64_MOV_DCONST {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                let d = aux_int_to_int64(z_0.aux_int)
                let x = z_1
                if not (z.uses == 1 and is_ppc64_valid_shift_mask(d) and c <= 32 - get_ppc64_shift_mask_length(d)) {
                    (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    continue
                }
                v.reset(OP_PPC64_CLRLSLWI)
                v.aux_int = int32_to_aux_int(new_ppc64_shift_aux_int(c, 32 - get_ppc64_shift_mask_length(d), 31, 32))
                v.add_arg(x)
                return true
                (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
            }
        }
        break
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_ADD {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c < 31) {
            break
        }
        v.reset(OP_PPC64_SL_WCONST)
        v.aux_int = int64_to_aux_int(c + 1)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let z = v_0
        if z.op != OP_PPC64_MOV_WREG {
            break
        }
        let x = z.args[0]
        if not (c < 32 and buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_EXTSWS_LCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_srad cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SRAD
function rewrite_value_ppc64_op_ppc64_srad(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int((c & 63) | (((c >> 6) & 1) * 63))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sraw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SRAW
function rewrite_value_ppc64_op_ppc64_sraw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int((c & 31) | (((c >> 5) & 1) * 31))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_srd cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SRD
function rewrite_value_ppc64_op_ppc64_srd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int((c & 63) | (((c >> 6) & 1) * 63))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_srw cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SRW
function rewrite_value_ppc64_op_ppc64_srw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int((c & 31) | (((c >> 5) & 1) * 31))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sr_wconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SRWconst
function rewrite_value_ppc64_op_ppc64_sr_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let m = aux_int_to_int64(v_0.aux_int)
        if not (merge_ppc64_r_shift_mask(m >> (s as uint), s, 32) == 0) {
            break
        }
        v.reset(OP_PPC64_MOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AN_DCONST {
            break
        }
        let m = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (merge_ppc64_and_srwi(m >> (s as uint), s) != 0) {
            break
        }
        v.reset(OP_PPC64_RLWINM)
        v.aux_int = int64_to_aux_int(merge_ppc64_and_srwi(m >> (s as uint), s))
        v.add_arg(x)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AND {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let m = aux_int_to_int64(v_0_0.aux_int)
                if not (merge_ppc64_r_shift_mask(m >> (s as uint), s, 32) == 0) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_PPC64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_AND {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let m = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_1
                if not (merge_ppc64_and_srwi(m >> (s as uint), s) != 0) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_PPC64_RLWINM)
                v.aux_int = int64_to_aux_int(merge_ppc64_and_srwi(m >> (s as uint), s))
                v.add_arg(x)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sub cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SUB
function rewrite_value_ppc64_op_ppc64_sub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is32_bit(-c) {
            break
        }
        v.reset(OP_PPC64_AD_DCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        if not is32_bit(c) {
            break
        }
        v.reset(OP_PPC64_SUBF_CCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_sube cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SUBE
function rewrite_value_ppc64_op_ppc64_sube(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 or v_2.type != typ.u_int64 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_PPC64_SUB_CCONST or aux_int_to_int64(v_2_0.aux_int) != 0 {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_PPC64_MOV_DCONST or aux_int_to_int64(v_2_0_0.aux_int) != 0 {
            break
        }
        v.reset(OP_PPC64_SUBC)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_subf_cconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64SUBFCconst
function rewrite_value_ppc64_op_ppc64_subf_cconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_NEG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_PPC64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_SUBF_CCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c - d) {
            break
        }
        v.reset(OP_PPC64_AD_DCONST)
        v.aux_int = int64_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP_PPC64_NEG)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_xor cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64XOR
function rewrite_value_ppc64_op_ppc64_xor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_1.aux_int)
                if not (t.is_unsigned() and t.size() == 1 and m != m as uint8 as int64) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_XO_RCONST)
                v.aux_int = int64_to_aux_int(m as uint8 as int64)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let mutable t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let m = aux_int_to_int64(v_1.aux_int)
                if not (t.is_unsigned() and t.size() == 2 and m != m as uint16 as int64) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_XO_RCONST)
                v.aux_int = int64_to_aux_int(m as uint16 as int64)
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
                if v_0.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_PPC64_MOV_DCONST)
                v.aux_int = int64_to_aux_int(c ^ d)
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
                if v_1.op != OP_PPC64_MOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_u32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_PPC64_XO_RCONST)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_ppc64_xo_rconst cmd/compile/internal/ssa.rewriteValuePPC64_OpPPC64XORconst
function rewrite_value_ppc64_op_ppc64_xo_rconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_PPC64_XO_RCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_PPC64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c ^ d)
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
        if aux_int_to_int64(v.aux_int) != 1 or v_0.op != OP_PPC64_SETBCR {
            break
        }
        let n = aux_int_to_int32(v_0.aux_int)
        let cmp = v_0.args[0]
        v.reset(OP_PPC64_SETBC)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg(cmp)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 1 or v_0.op != OP_PPC64_SETBC {
            break
        }
        let n = aux_int_to_int32(v_0.aux_int)
        let cmp = v_0.args[0]
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg(cmp)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_pop_count16 cmd/compile/internal/ssa.rewriteValuePPC64_OpPopCount16
function rewrite_value_ppc64_op_pop_count16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_POPCNTW)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_pop_count32 cmd/compile/internal/ssa.rewriteValuePPC64_OpPopCount32
function rewrite_value_ppc64_op_pop_count32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_POPCNTW)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVW_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_pop_count8 cmd/compile/internal/ssa.rewriteValuePPC64_OpPopCount8
function rewrite_value_ppc64_op_pop_count8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_PPC64_POPCNTB)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_prefetch_cache cmd/compile/internal/ssa.rewriteValuePPC64_OpPrefetchCache
function rewrite_value_ppc64_op_prefetch_cache(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_DCBT)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_prefetch_cache_streamed cmd/compile/internal/ssa.rewriteValuePPC64_OpPrefetchCacheStreamed
function rewrite_value_ppc64_op_prefetch_cache_streamed(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_DCBT)
        v.aux_int = int64_to_aux_int(16)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rotate_left16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRotateLeft16
function rewrite_value_ppc64_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v3.aux_int = int64_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_rotate_left8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRotateLeft8
function rewrite_value_ppc64_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v3.aux_int = int64_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16Ux16
function rewrite_value_ppc64_op_rsh16_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0xFFF0)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16Ux32
function rewrite_value_ppc64_op_rsh16_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(16)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16Ux64
function rewrite_value_ppc64_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(16)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16Ux8
function rewrite_value_ppc64_op_rsh16_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVH_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0x00F0)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16x16
function rewrite_value_ppc64_op_rsh16x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(15)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0xFFF0)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16x32
function rewrite_value_ppc64_op_rsh16x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(15)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(16)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16x64
function rewrite_value_ppc64_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 16) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(15)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(16)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh16x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh16x8
function rewrite_value_ppc64_op_rsh16x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_HREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(15)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0x00F0)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32Ux16
function rewrite_value_ppc64_op_rsh32_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0xFFE0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32Ux32
function rewrite_value_ppc64_op_rsh32_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32Ux64
function rewrite_value_ppc64_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32Ux8
function rewrite_value_ppc64_op_rsh32_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0x00E0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32x16
function rewrite_value_ppc64_op_rsh32x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_WCONST, t)
        v1.aux_int = int64_to_aux_int(31)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0xFFE0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32x32
function rewrite_value_ppc64_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_WCONST, t)
        v1.aux_int = int64_to_aux_int(31)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32x64
function rewrite_value_ppc64_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_WCONST, t)
        v1.aux_int = int64_to_aux_int(31)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(32)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh32x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh32x8
function rewrite_value_ppc64_op_rsh32x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_WCONST, t)
        v1.aux_int = int64_to_aux_int(31)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0x00E0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64Ux16
function rewrite_value_ppc64_op_rsh64_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0xFFC0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64Ux32
function rewrite_value_ppc64_op_rsh64_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64Ux64
function rewrite_value_ppc64_op_rsh64_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_PPC64_SR_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64Ux8
function rewrite_value_ppc64_op_rsh64_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0x00C0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64x16
function rewrite_value_ppc64_op_rsh64x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v1.aux_int = int64_to_aux_int(63)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0xFFC0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64x32
function rewrite_value_ppc64_op_rsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v1.aux_int = int64_to_aux_int(63)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64x64
function rewrite_value_ppc64_op_rsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 64) {
            break
        }
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v1.aux_int = int64_to_aux_int(63)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh64x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh64x8
function rewrite_value_ppc64_op_rsh64x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v1.aux_int = int64_to_aux_int(63)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v3.aux_int = int64_to_aux_int(0x00C0)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8Ux16
function rewrite_value_ppc64_op_rsh8_ux16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0xFFF8)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8Ux32
function rewrite_value_ppc64_op_rsh8_ux32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(8)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8Ux64
function rewrite_value_ppc64_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_PPC64_SR_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(8)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8Ux8
function rewrite_value_ppc64_op_rsh8_ux8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOVB_ZREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DCONST, typ.int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0x00F8)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8x16 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8x16
function rewrite_value_ppc64_op_rsh8x16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(7)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0xFFF8)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8x32 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8x32
function rewrite_value_ppc64_op_rsh8x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(7)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(8)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8x64 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8x64
function rewrite_value_ppc64_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 8) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP_PPC64_SRA_WCONST)
        v.aux_int = int64_to_aux_int(c)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO32, typ.int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(0)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(7)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CMP_UCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(8)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_rsh8x8 cmd/compile/internal/ssa.rewriteValuePPC64_OpRsh8x8
function rewrite_value_ppc64_op_rsh8x8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_PPC64_SRAD)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_PPC64_ISEL)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SRAD, t)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_BREG, typ.int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SRA_DCONST, t)
        v2.aux_int = int64_to_aux_int(7)
        v2.add_arg(v1)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v3.aux_int = int64_to_aux_int(0)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_AN_DCONST, typ.int)
        v4.aux_int = int64_to_aux_int(0x00F8)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_select0 cmd/compile/internal/ssa.rewriteValuePPC64_OpSelect0
function rewrite_value_ppc64_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_PPC64_MULHDU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_MUL64UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_PPC64_MULLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_ADD64CARRY {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_SELECT0)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_ADDE, types::new_tuple(typ.u_int64, typ.u_int64))
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_ADD_CCONST, types::new_tuple(typ.u_int64, typ.u_int64))
        v2.aux_int = int64_to_aux_int(-1)
        v2.add_arg(c)
        v1.add_arg(v2)
        v0.add_arg3(x, y, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_SELECT0)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SUBE, types::new_tuple(typ.u_int64, typ.u_int64))
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SUB_CCONST, types::new_tuple(typ.u_int64, typ.u_int64))
        v2.aux_int = int64_to_aux_int(0)
        v2.add_arg(c)
        v1.add_arg(v2)
        v0.add_arg3(x, y, v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_select1 cmd/compile/internal/ssa.rewriteValuePPC64_OpSelect1
function rewrite_value_ppc64_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_PPC64_MULLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_MUL64UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_PPC64_SETBCR)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_CM_PCONST, types::type_flags)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MULHDU, x.type)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_ADD64CARRY {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_PPC64_ADDZ_EZERO)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_ADDE, types::new_tuple(typ.u_int64, typ.u_int64))
        let mutable v2 = b.new_value0(v.pos, OP_SELECT1, typ.u_int64)
        let mutable v3 = b.new_value0(v.pos, OP_PPC64_ADD_CCONST, types::new_tuple(typ.u_int64, typ.u_int64))
        v3.aux_int = int64_to_aux_int(-1)
        v3.add_arg(c)
        v2.add_arg(v3)
        v1.add_arg3(x, y, v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_ADD_CCONST or aux_int_to_int64(v_0.aux_int) != -1 {
            break
        }
        let n = v_0.args[0]
        if n.op != OP_PPC64_ADDZ_EZERO {
            break
        }
        let x = n.args[0]
        if not (n.uses <= 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_PPC64_NEG)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_SUBZ_EZERO, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_SUBE, types::new_tuple(typ.u_int64, typ.u_int64))
        let mutable v3 = b.new_value0(v.pos, OP_SELECT1, typ.u_int64)
        let mutable v4 = b.new_value0(v.pos, OP_PPC64_SUB_CCONST, types::new_tuple(typ.u_int64, typ.u_int64))
        v4.aux_int = int64_to_aux_int(0)
        v4.add_arg(c)
        v3.add_arg(v4)
        v2.add_arg3(x, y, v3)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_PPC64_SUB_CCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let n = v_0.args[0]
        if n.op != OP_PPC64_NEG {
            break
        }
        let n_0 = n.args[0]
        if n_0.op != OP_PPC64_SUBZ_EZERO {
            break
        }
        let x = n_0.args[0]
        if not (n.uses <= 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_select_n cmd/compile/internal/ssa.rewriteValuePPC64_OpSelectN
function rewrite_value_ppc64_op_select_n(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let call = v_0
        if call.op != OP_PPC64_CAL_LSTATIC or call.args.length() != 1 {
            break
        }
        let sym = aux_to_call(call.aux)
        let s1 = call.args[0]
        if s1.op != OP_PPC64_MOV_DSTORE {
            break
        }
        _ = s1.args[2]
        let s1_1 = s1.args[1]
        if s1_1.op != OP_PPC64_MOV_DCONST {
            break
        }
        let sz = aux_int_to_int64(s1_1.aux_int)
        let s2 = s1.args[2]
        if s2.op != OP_PPC64_MOV_DSTORE {
            break
        }
        _ = s2.args[2]
        let src = s2.args[1]
        let s3 = s2.args[2]
        if s3.op != OP_PPC64_MOV_DSTORE {
            break
        }
        let mem = s3.args[2]
        let dst = s3.args[1]
        if not (sz >= 0 and is_same_call(sym, "runtime.memmove") and s1.uses == 1 and s2.uses == 1 and s3.uses == 1 and is_inlinable_memmove_inner(dst, src, sz, config) and clobber(s1, s2, s3, call)) {
            break
        }
        v.reset(OP_MOVE)
        v.aux_int = int64_to_aux_int(sz)
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let call = v_0
        if call.op != OP_PPC64_CAL_LSTATIC or call.args.length() != 4 {
            break
        }
        let sym = aux_to_call(call.aux)
        let mem = call.args[3]
        let dst = call.args[0]
        let src = call.args[1]
        let call_2 = call.args[2]
        if call_2.op != OP_PPC64_MOV_DCONST {
            break
        }
        let sz = aux_int_to_int64(call_2.aux_int)
        if not (sz >= 0 and is_same_call(sym, "runtime.memmove") and call.uses == 1 and is_inlinable_memmove_inner(dst, src, sz, config) and clobber(call)) {
            break
        }
        v.reset(OP_MOVE)
        v.aux_int = int64_to_aux_int(sz)
        v.add_arg3(dst, src, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_slicemask cmd/compile/internal/ssa.rewriteValuePPC64_OpSlicemask
function rewrite_value_ppc64_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_PPC64_SRA_DCONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_NEG, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_store cmd/compile/internal/ssa.rewriteValuePPC64_OpStore
function rewrite_value_ppc64_op_store(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 8 and t.is_float()) {
            break
        }
        v.reset(OP_PPC64_FMOV_DSTORE)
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
        v.reset(OP_PPC64_FMOV_SSTORE)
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
        v.reset(OP_PPC64_MOV_DSTORE)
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
        v.reset(OP_PPC64_MOV_WSTORE)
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
        v.reset(OP_PPC64_MOV_HSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let mutable t = aux_to_type(v.aux)
        let ptr = v_0
        let val = v_1
        let mem = v_2
        if not (t.size() == 1) {
            break
        }
        v.reset(OP_PPC64_MOV_BSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_ppc64_op_trunc16to8 cmd/compile/internal/ssa.rewriteValuePPC64_OpTrunc16to8
function rewrite_value_ppc64_op_trunc16to8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let x = v_0
        if not t.is_signed() {
            break
        }
        v.reset(OP_PPC64_MOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_PPC64_MOVB_ZREG)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_trunc32to16 cmd/compile/internal/ssa.rewriteValuePPC64_OpTrunc32to16
function rewrite_value_ppc64_op_trunc32to16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let x = v_0
        if not t.is_signed() {
            break
        }
        v.reset(OP_PPC64_MOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_PPC64_MOVH_ZREG)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_trunc32to8 cmd/compile/internal/ssa.rewriteValuePPC64_OpTrunc32to8
function rewrite_value_ppc64_op_trunc32to8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let x = v_0
        if not t.is_signed() {
            break
        }
        v.reset(OP_PPC64_MOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_PPC64_MOVB_ZREG)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_trunc64to16 cmd/compile/internal/ssa.rewriteValuePPC64_OpTrunc64to16
function rewrite_value_ppc64_op_trunc64to16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let x = v_0
        if not t.is_signed() {
            break
        }
        v.reset(OP_PPC64_MOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_PPC64_MOVH_ZREG)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_trunc64to32 cmd/compile/internal/ssa.rewriteValuePPC64_OpTrunc64to32
function rewrite_value_ppc64_op_trunc64to32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let x = v_0
        if not t.is_signed() {
            break
        }
        v.reset(OP_PPC64_MOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_PPC64_MOVW_ZREG)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_trunc64to8 cmd/compile/internal/ssa.rewriteValuePPC64_OpTrunc64to8
function rewrite_value_ppc64_op_trunc64to8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let x = v_0
        if not t.is_signed() {
            break
        }
        v.reset(OP_PPC64_MOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        v.reset(OP_PPC64_MOVB_ZREG)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_ppc64_op_zero cmd/compile/internal/ssa.rewriteValuePPC64_OpZero
function rewrite_value_ppc64_op_zero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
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
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_HSTOREZERO)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HSTOREZERO, types::type_mem)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_WSTOREZERO)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_WSTOREZERO, types::type_mem)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_HSTOREZERO)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_WSTOREZERO, types::type_mem)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 7 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_BSTOREZERO)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_HSTOREZERO, types::type_mem)
        v0.aux_int = int32_to_aux_int(4)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_WSTOREZERO, types::type_mem)
        v1.add_arg2(destptr, mem)
        v0.add_arg2(destptr, v1)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 12 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_WSTOREZERO)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v0.aux_int = int32_to_aux_int(0)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v0.aux_int = int32_to_aux_int(0)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 24 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(16)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v0.aux_int = int32_to_aux_int(8)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v1.aux_int = int32_to_aux_int(0)
        v1.add_arg2(destptr, mem)
        v0.add_arg2(destptr, v1)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 32 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_PPC64_MOV_DSTOREZERO)
        v.aux_int = int32_to_aux_int(24)
        let mutable v0 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v0.aux_int = int32_to_aux_int(16)
        let mutable v1 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v1.aux_int = int32_to_aux_int(8)
        let mutable v2 = b.new_value0(v.pos, OP_PPC64_MOV_DSTOREZERO, types::type_mem)
        v2.aux_int = int32_to_aux_int(0)
        v2.add_arg2(destptr, mem)
        v1.add_arg2(destptr, v2)
        v0.add_arg2(destptr, v1)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (buildcfg::goppc64 <= 8 and s < 64) {
            break
        }
        v.reset(OP_PPC64_LOWERED_ZERO_SHORT)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (buildcfg::goppc64 <= 8) {
            break
        }
        v.reset(OP_PPC64_LOWERED_ZERO)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (s < 128 and buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_LOWERED_QUAD_ZERO_SHORT)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (buildcfg::goppc64 >= 9) {
            break
        }
        v.reset(OP_PPC64_LOWERED_QUAD_ZERO)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_block_ppc64 cmd/compile/internal/ssa.rewriteBlockPPC64
function rewrite_block_ppc64(mutable b: &Block) -> boolean {
    let typ = &b.func.config.types
    when b.kind is {
        BLOCK_PPC64_EQ => {
            while b.controls[0].op == OP_PPC64_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_LT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_GT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_EQ, cmp)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_AND {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_OR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_XOR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_EQ, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
        }
        BLOCK_PPC64_GE => {
            while b.controls[0].op == OP_PPC64_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_LT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_GT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_LE, cmp)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_AND {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_GE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_OR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_GE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_XOR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_GE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
        }
        BLOCK_PPC64_GT => {
            while b.controls[0].op == OP_PPC64_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_LT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_GT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_LT, cmp)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_AND {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_GT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_OR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_GT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_XOR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_GT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
        }
        BLOCK_IF => {
            while b.controls[0].op == OP_PPC64_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_EQ, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_NOT_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_NE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_LESS_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_LT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_LESS_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_LE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_GREATER_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_GT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_GREATER_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_GE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_F_LESS_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FLT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_F_LESS_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FLE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_F_GREATER_THAN {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FGT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_F_GREATER_EQUAL {
                let v_0 = b.controls[0]
                let cc = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FGE, cc)
                return true
            }
            loop {
                let cond = b.controls[0]
                let mutable v0 = b.new_value0(cond.pos, OP_PPC64_CM_PCONST, types::type_flags)
                v0.aux_int = int64_to_aux_int(0)
                let mutable v1 = b.new_value0(cond.pos, OP_PPC64_AN_DCONST, typ.int)
                v1.aux_int = int64_to_aux_int(1)
                v1.add_arg(cond)
                v0.add_arg(v1)
                b.reset_with_control(BLOCK_PPC64_NE, v0)
                return true
            }
        }
        BLOCK_PPC64_LE => {
            while b.controls[0].op == OP_PPC64_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_LT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_GT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_GE, cmp)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_AND {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_LE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_OR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_LE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_XOR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_LE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
        }
        BLOCK_PPC64_LT => {
            while b.controls[0].op == OP_PPC64_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_LT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_GT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_GT, cmp)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_AND {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_LT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_OR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_LT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_XOR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_LT, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
        }
        BLOCK_PPC64_NE => {
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_EQUAL {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_EQ, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_NOT_EQUAL {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_NE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_LESS_THAN {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_LT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_LESS_EQUAL {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_LE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_GREATER_THAN {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_GT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_GREATER_EQUAL {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_GE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_F_LESS_THAN {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FLT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_F_LESS_EQUAL {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FLE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_F_GREATER_THAN {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FGT, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_PPC64_AN_DCONST or aux_int_to_int64(v_0_0.aux_int) != 1 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_PPC64_F_GREATER_EQUAL {
                    break
                }
                let cc = v_0_0_0.args[0]
                b.reset_with_control(BLOCK_PPC64_FGE, cc)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_LT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_FLAG_GT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_PPC64_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_PPC64_NE, cmp)
                return true
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_AND {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ANDCC, types::new_tuple(typ.int64, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_OR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_ORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
            while b.controls[0].op == OP_PPC64_CM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let z = v_0.args[0]
                if z.op != OP_PPC64_XOR {
                    break
                }
                _ = z.args[1]
                let mutable z_0 = z.args[0]
                let mutable z_1 = z.args[1]
                {
                    let mutable i0 = 0
                    while i0 <= 1 {
                        let x = z_0
                        let y = z_1
                        if not (z.uses == 1) {
                            (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                            continue
                        }
                        let mutable v0 = b.new_value0(v_0.pos, OP_SELECT1, types::type_flags)
                        let mutable v1 = b.new_value0(v_0.pos, OP_PPC64_XORCC, types::new_tuple(typ.int, types::type_flags))
                        v1.add_arg2(x, y)
                        v0.add_arg(v1)
                        b.reset_with_control(BLOCK_PPC64_NE, v0)
                        return true
                        (i0, z_0, z_1) = (i0 + 1, z_1, z_0)
                    }
                }
                break
            }
        }
    }
    return false
}
