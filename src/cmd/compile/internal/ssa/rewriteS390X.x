// Code generated from _gen/S390X.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteS390X.go
module ssa

import math
import cmd.compile.internal.types
import cmd.internal.obj.s390x
import unsafe as _

//go:linkname rewrite_value_s390_x cmd/compile/internal/ssa.rewriteValueS390X
function rewrite_value_s390_x(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ADD16 => {
            v.op = OP_S390_XADDW
            return true
        }
        OP_ADD32 => {
            v.op = OP_S390_XADDW
            return true
        }
        OP_ADD32_F => {
            return rewrite_value_s390_x_op_add32_f(v)
        }
        OP_ADD64 => {
            v.op = OP_S390_XADD
            return true
        }
        OP_ADD64_F => {
            return rewrite_value_s390_x_op_add64_f(v)
        }
        OP_ADD8 => {
            v.op = OP_S390_XADDW
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_S390_XADD
            return true
        }
        OP_ADDR => {
            return rewrite_value_s390_x_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_S390_XANDW
            return true
        }
        OP_AND32 => {
            v.op = OP_S390_XANDW
            return true
        }
        OP_AND64 => {
            v.op = OP_S390_XAND
            return true
        }
        OP_AND8 => {
            v.op = OP_S390_XANDW
            return true
        }
        OP_AND_B => {
            v.op = OP_S390_XANDW
            return true
        }
        OP_ATOMIC_ADD32 => {
            return rewrite_value_s390_x_op_atomic_add32(v)
        }
        OP_ATOMIC_ADD64 => {
            return rewrite_value_s390_x_op_atomic_add64(v)
        }
        OP_ATOMIC_AND32 => {
            v.op = OP_S390_XLAN
            return true
        }
        OP_ATOMIC_AND8 => {
            return rewrite_value_s390_x_op_atomic_and8(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP32 => {
            return rewrite_value_s390_x_op_atomic_compare_and_swap32(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP64 => {
            return rewrite_value_s390_x_op_atomic_compare_and_swap64(v)
        }
        OP_ATOMIC_EXCHANGE32 => {
            return rewrite_value_s390_x_op_atomic_exchange32(v)
        }
        OP_ATOMIC_EXCHANGE64 => {
            return rewrite_value_s390_x_op_atomic_exchange64(v)
        }
        OP_ATOMIC_LOAD32 => {
            return rewrite_value_s390_x_op_atomic_load32(v)
        }
        OP_ATOMIC_LOAD64 => {
            return rewrite_value_s390_x_op_atomic_load64(v)
        }
        OP_ATOMIC_LOAD8 => {
            return rewrite_value_s390_x_op_atomic_load8(v)
        }
        OP_ATOMIC_LOAD_ACQ32 => {
            return rewrite_value_s390_x_op_atomic_load_acq32(v)
        }
        OP_ATOMIC_LOAD_PTR => {
            return rewrite_value_s390_x_op_atomic_load_ptr(v)
        }
        OP_ATOMIC_OR32 => {
            v.op = OP_S390_XLAO
            return true
        }
        OP_ATOMIC_OR8 => {
            return rewrite_value_s390_x_op_atomic_or8(v)
        }
        OP_ATOMIC_STORE32 => {
            return rewrite_value_s390_x_op_atomic_store32(v)
        }
        OP_ATOMIC_STORE64 => {
            return rewrite_value_s390_x_op_atomic_store64(v)
        }
        OP_ATOMIC_STORE8 => {
            return rewrite_value_s390_x_op_atomic_store8(v)
        }
        OP_ATOMIC_STORE_PTR_NO_WB => {
            return rewrite_value_s390_x_op_atomic_store_ptr_no_wb(v)
        }
        OP_ATOMIC_STORE_REL32 => {
            return rewrite_value_s390_x_op_atomic_store_rel32(v)
        }
        OP_AVG64U => {
            return rewrite_value_s390_x_op_avg64u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_s390_x_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_s390_x_op_bit_len32(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_value_s390_x_op_bit_len64(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_s390_x_op_bit_len8(v)
        }
        OP_BSWAP16 => {
            return rewrite_value_s390_x_op_bswap16(v)
        }
        OP_BSWAP32 => {
            v.op = OP_S390_XMOVWBR
            return true
        }
        OP_BSWAP64 => {
            v.op = OP_S390_XMOVDBR
            return true
        }
        OP_CEIL => {
            return rewrite_value_s390_x_op_ceil(v)
        }
        OP_CLOSURE_CALL => {
            v.op = OP_S390_XCAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            v.op = OP_S390_XNOTW
            return true
        }
        OP_COM32 => {
            v.op = OP_S390_XNOTW
            return true
        }
        OP_COM64 => {
            v.op = OP_S390_XNOT
            return true
        }
        OP_COM8 => {
            v.op = OP_S390_XNOTW
            return true
        }
        OP_CONST16 => {
            return rewrite_value_s390_x_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_s390_x_op_const32(v)
        }
        OP_CONST32_F => {
            v.op = OP_S390_XFMOV_SCONST
            return true
        }
        OP_CONST64 => {
            return rewrite_value_s390_x_op_const64(v)
        }
        OP_CONST64_F => {
            v.op = OP_S390_XFMOV_DCONST
            return true
        }
        OP_CONST8 => {
            return rewrite_value_s390_x_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_s390_x_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_s390_x_op_const_nil(v)
        }
        OP_CTZ16 => {
            return rewrite_value_s390_x_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ32 => {
            return rewrite_value_s390_x_op_ctz32(v)
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ64 => {
            return rewrite_value_s390_x_op_ctz64(v)
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_s390_x_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_S390_XCFEBRA
            return true
        }
        OP_CVT32_FTO32_U => {
            v.op = OP_S390_XCLFEBR
            return true
        }
        OP_CVT32_FTO64 => {
            v.op = OP_S390_XCGEBRA
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_S390_XLDEBR
            return true
        }
        OP_CVT32_FTO64_U => {
            v.op = OP_S390_XCLGEBR
            return true
        }
        OP_CVT32_UTO32_F => {
            v.op = OP_S390_XCELFBR
            return true
        }
        OP_CVT32_UTO64_F => {
            v.op = OP_S390_XCDLFBR
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP_S390_XCEFBRA
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP_S390_XCDFBRA
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP_S390_XCFDBRA
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_S390_XLEDBR
            return true
        }
        OP_CVT64_FTO32_U => {
            v.op = OP_S390_XCLFDBR
            return true
        }
        OP_CVT64_FTO64 => {
            v.op = OP_S390_XCGDBRA
            return true
        }
        OP_CVT64_FTO64_U => {
            v.op = OP_S390_XCLGDBR
            return true
        }
        OP_CVT64_UTO32_F => {
            v.op = OP_S390_XCELGBR
            return true
        }
        OP_CVT64_UTO64_F => {
            v.op = OP_S390_XCDLGBR
            return true
        }
        OP_CVT64TO32_F => {
            v.op = OP_S390_XCEGBRA
            return true
        }
        OP_CVT64TO64_F => {
            v.op = OP_S390_XCDGBRA
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_s390_x_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_s390_x_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_s390_x_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_S390_XFDIVS
            return true
        }
        OP_DIV32U => {
            return rewrite_value_s390_x_op_div32u(v)
        }
        OP_DIV64 => {
            return rewrite_value_s390_x_op_div64(v)
        }
        OP_DIV64_F => {
            v.op = OP_S390_XFDIV
            return true
        }
        OP_DIV64U => {
            v.op = OP_S390_XDIVDU
            return true
        }
        OP_DIV8 => {
            return rewrite_value_s390_x_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_s390_x_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value_s390_x_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_s390_x_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value_s390_x_op_eq32_f(v)
        }
        OP_EQ64 => {
            return rewrite_value_s390_x_op_eq64(v)
        }
        OP_EQ64_F => {
            return rewrite_value_s390_x_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value_s390_x_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_s390_x_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_s390_x_op_eq_ptr(v)
        }
        OP_FMA => {
            return rewrite_value_s390_x_op_fma(v)
        }
        OP_FLOOR => {
            return rewrite_value_s390_x_op_floor(v)
        }
        OP_GET_CALLER_PC => {
            v.op = OP_S390_X_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_S390_X_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_S390_X_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_GET_G => {
            v.op = OP_S390_X_LOWERED_GET_G
            return true
        }
        OP_HMUL32 => {
            return rewrite_value_s390_x_op_hmul32(v)
        }
        OP_HMUL32U => {
            return rewrite_value_s390_x_op_hmul32u(v)
        }
        OP_HMUL64 => {
            v.op = OP_S390_XMULHD
            return true
        }
        OP_HMUL64U => {
            v.op = OP_S390_XMULHDU
            return true
        }
        OP_I_TAB => {
            return rewrite_value_s390_x_op_i_tab(v)
        }
        OP_INTER_CALL => {
            v.op = OP_S390_XCAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value_s390_x_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value_s390_x_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value_s390_x_op_is_slice_in_bounds(v)
        }
        OP_LEQ16 => {
            return rewrite_value_s390_x_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_s390_x_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_s390_x_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value_s390_x_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value_s390_x_op_leq32_u(v)
        }
        OP_LEQ64 => {
            return rewrite_value_s390_x_op_leq64(v)
        }
        OP_LEQ64_F => {
            return rewrite_value_s390_x_op_leq64_f(v)
        }
        OP_LEQ64_U => {
            return rewrite_value_s390_x_op_leq64_u(v)
        }
        OP_LEQ8 => {
            return rewrite_value_s390_x_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_s390_x_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_s390_x_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_s390_x_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_s390_x_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value_s390_x_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value_s390_x_op_less32_u(v)
        }
        OP_LESS64 => {
            return rewrite_value_s390_x_op_less64(v)
        }
        OP_LESS64_F => {
            return rewrite_value_s390_x_op_less64_f(v)
        }
        OP_LESS64_U => {
            return rewrite_value_s390_x_op_less64_u(v)
        }
        OP_LESS8 => {
            return rewrite_value_s390_x_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_s390_x_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_s390_x_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_s390_x_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value_s390_x_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_s390_x_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value_s390_x_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value_s390_x_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_s390_x_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_s390_x_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value_s390_x_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value_s390_x_op_lsh32x8(v)
        }
        OP_LSH64X16 => {
            return rewrite_value_s390_x_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_value_s390_x_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_value_s390_x_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_value_s390_x_op_lsh64x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_s390_x_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_s390_x_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value_s390_x_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value_s390_x_op_lsh8x8(v)
        }
        OP_MAX32_F => {
            v.op = OP_S390_XWFMAXSB
            return true
        }
        OP_MAX64_F => {
            v.op = OP_S390_XWFMAXDB
            return true
        }
        OP_MIN32_F => {
            v.op = OP_S390_XWFMINSB
            return true
        }
        OP_MIN64_F => {
            v.op = OP_S390_XWFMINDB
            return true
        }
        OP_MOD16 => {
            return rewrite_value_s390_x_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_s390_x_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_s390_x_op_mod32(v)
        }
        OP_MOD32U => {
            return rewrite_value_s390_x_op_mod32u(v)
        }
        OP_MOD64 => {
            return rewrite_value_s390_x_op_mod64(v)
        }
        OP_MOD64U => {
            v.op = OP_S390_XMODDU
            return true
        }
        OP_MOD8 => {
            return rewrite_value_s390_x_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_s390_x_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_s390_x_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_S390_XMULLW
            return true
        }
        OP_MUL32 => {
            v.op = OP_S390_XMULLW
            return true
        }
        OP_MUL32_F => {
            v.op = OP_S390_XFMULS
            return true
        }
        OP_MUL64 => {
            v.op = OP_S390_XMULLD
            return true
        }
        OP_MUL64_F => {
            v.op = OP_S390_XFMUL
            return true
        }
        OP_MUL64UHILO => {
            v.op = OP_S390_XMLGR
            return true
        }
        OP_MUL8 => {
            v.op = OP_S390_XMULLW
            return true
        }
        OP_NEG16 => {
            v.op = OP_S390_XNEGW
            return true
        }
        OP_NEG32 => {
            v.op = OP_S390_XNEGW
            return true
        }
        OP_NEG32_F => {
            v.op = OP_S390_XFNEGS
            return true
        }
        OP_NEG64 => {
            v.op = OP_S390_XNEG
            return true
        }
        OP_NEG64_F => {
            v.op = OP_S390_XFNEG
            return true
        }
        OP_NEG8 => {
            v.op = OP_S390_XNEGW
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_s390_x_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_s390_x_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value_s390_x_op_neq32_f(v)
        }
        OP_NEQ64 => {
            return rewrite_value_s390_x_op_neq64(v)
        }
        OP_NEQ64_F => {
            return rewrite_value_s390_x_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value_s390_x_op_neq8(v)
        }
        OP_NEQ_B => {
            return rewrite_value_s390_x_op_neq_b(v)
        }
        OP_NEQ_PTR => {
            return rewrite_value_s390_x_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_S390_X_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value_s390_x_op_not(v)
        }
        OP_OFF_PTR => {
            return rewrite_value_s390_x_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP_S390_XORW
            return true
        }
        OP_OR32 => {
            v.op = OP_S390_XORW
            return true
        }
        OP_OR64 => {
            v.op = OP_S390_XOR
            return true
        }
        OP_OR8 => {
            v.op = OP_S390_XORW
            return true
        }
        OP_OR_B => {
            v.op = OP_S390_XORW
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_S390_X_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_POP_COUNT16 => {
            return rewrite_value_s390_x_op_pop_count16(v)
        }
        OP_POP_COUNT32 => {
            return rewrite_value_s390_x_op_pop_count32(v)
        }
        OP_POP_COUNT64 => {
            return rewrite_value_s390_x_op_pop_count64(v)
        }
        OP_POP_COUNT8 => {
            return rewrite_value_s390_x_op_pop_count8(v)
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_s390_x_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            v.op = OP_S390_XRLL
            return true
        }
        OP_ROTATE_LEFT64 => {
            v.op = OP_S390_XRLLG
            return true
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_s390_x_op_rotate_left8(v)
        }
        OP_ROUND => {
            return rewrite_value_s390_x_op_round(v)
        }
        OP_ROUND32_F => {
            v.op = OP_S390_X_LOWERED_ROUND32_F
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_S390_X_LOWERED_ROUND64_F
            return true
        }
        OP_ROUND_TO_EVEN => {
            return rewrite_value_s390_x_op_round_to_even(v)
        }
        OP_RSH16_UX16 => {
            return rewrite_value_s390_x_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_s390_x_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_s390_x_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_s390_x_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_s390_x_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_s390_x_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_s390_x_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_s390_x_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_s390_x_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_s390_x_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_s390_x_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_s390_x_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_s390_x_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_s390_x_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_s390_x_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_s390_x_op_rsh32x8(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_value_s390_x_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_value_s390_x_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_value_s390_x_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_value_s390_x_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_value_s390_x_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_value_s390_x_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_value_s390_x_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_value_s390_x_op_rsh64x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_s390_x_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_s390_x_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_s390_x_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_s390_x_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_s390_x_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_s390_x_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_s390_x_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_s390_x_op_rsh8x8(v)
        }
        OP_S390_XADD => {
            return rewrite_value_s390_x_op_s390_xadd(v)
        }
        OP_S390_XADDC => {
            return rewrite_value_s390_x_op_s390_xaddc(v)
        }
        OP_S390_XADDE => {
            return rewrite_value_s390_x_op_s390_xadde(v)
        }
        OP_S390_XADDW => {
            return rewrite_value_s390_x_op_s390_xaddw(v)
        }
        OP_S390_XADD_WCONST => {
            return rewrite_value_s390_x_op_s390_xadd_wconst(v)
        }
        OP_S390_XADD_WLOAD => {
            return rewrite_value_s390_x_op_s390_xadd_wload(v)
        }
        OP_S390_XAD_DCONST => {
            return rewrite_value_s390_x_op_s390_xad_dconst(v)
        }
        OP_S390_XAD_DLOAD => {
            return rewrite_value_s390_x_op_s390_xad_dload(v)
        }
        OP_S390_XAND => {
            return rewrite_value_s390_x_op_s390_xand(v)
        }
        OP_S390_XANDW => {
            return rewrite_value_s390_x_op_s390_xandw(v)
        }
        OP_S390_XAND_WCONST => {
            return rewrite_value_s390_x_op_s390_xand_wconst(v)
        }
        OP_S390_XAND_WLOAD => {
            return rewrite_value_s390_x_op_s390_xand_wload(v)
        }
        OP_S390_XAN_DCONST => {
            return rewrite_value_s390_x_op_s390_xan_dconst(v)
        }
        OP_S390_XAN_DLOAD => {
            return rewrite_value_s390_x_op_s390_xan_dload(v)
        }
        OP_S390_XCMP => {
            return rewrite_value_s390_x_op_s390_xcmp(v)
        }
        OP_S390_XCMPU => {
            return rewrite_value_s390_x_op_s390_xcmpu(v)
        }
        OP_S390_XCMP_UCONST => {
            return rewrite_value_s390_x_op_s390_xcmp_uconst(v)
        }
        OP_S390_XCMPW => {
            return rewrite_value_s390_x_op_s390_xcmpw(v)
        }
        OP_S390_XCMPWU => {
            return rewrite_value_s390_x_op_s390_xcmpwu(v)
        }
        OP_S390_XCMPW_UCONST => {
            return rewrite_value_s390_x_op_s390_xcmpw_uconst(v)
        }
        OP_S390_XCMP_WCONST => {
            return rewrite_value_s390_x_op_s390_xcmp_wconst(v)
        }
        OP_S390_XCM_PCONST => {
            return rewrite_value_s390_x_op_s390_xcm_pconst(v)
        }
        OP_S390_XCPSDR => {
            return rewrite_value_s390_x_op_s390_xcpsdr(v)
        }
        OP_S390_XFCMP => {
            return rewrite_value_s390_x_op_s390_xfcmp(v)
        }
        OP_S390_XFCMPS => {
            return rewrite_value_s390_x_op_s390_xfcmps(v)
        }
        OP_S390_XFMOV_DLOAD => {
            return rewrite_value_s390_x_op_s390_xfmov_dload(v)
        }
        OP_S390_XFMOV_DSTORE => {
            return rewrite_value_s390_x_op_s390_xfmov_dstore(v)
        }
        OP_S390_XFMOV_SLOAD => {
            return rewrite_value_s390_x_op_s390_xfmov_sload(v)
        }
        OP_S390_XFMOV_SSTORE => {
            return rewrite_value_s390_x_op_s390_xfmov_sstore(v)
        }
        OP_S390_XFNEG => {
            return rewrite_value_s390_x_op_s390_xfneg(v)
        }
        OP_S390_XFNEGS => {
            return rewrite_value_s390_x_op_s390_xfnegs(v)
        }
        OP_S390_XLDGR => {
            return rewrite_value_s390_x_op_s390_xldgr(v)
        }
        OP_S390_XLEDBR => {
            return rewrite_value_s390_x_op_s390_xledbr(v)
        }
        OP_S390_XLGDR => {
            return rewrite_value_s390_x_op_s390_xlgdr(v)
        }
        OP_S390_XLOCGR => {
            return rewrite_value_s390_x_op_s390_xlocgr(v)
        }
        OP_S390_XLTDBR => {
            return rewrite_value_s390_x_op_s390_xltdbr(v)
        }
        OP_S390_XLTEBR => {
            return rewrite_value_s390_x_op_s390_xltebr(v)
        }
        OP_S390_X_LOWERED_PANIC_BOUNDS_CR => {
            return rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_cr(v)
        }
        OP_S390_X_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_rc(v)
        }
        OP_S390_X_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_rr(v)
        }
        OP_S390_X_LOWERED_ROUND32_F => {
            return rewrite_value_s390_x_op_s390_x_lowered_round32_f(v)
        }
        OP_S390_X_LOWERED_ROUND64_F => {
            return rewrite_value_s390_x_op_s390_x_lowered_round64_f(v)
        }
        OP_S390_XMOVB_ZLOAD => {
            return rewrite_value_s390_x_op_s390_xmovb_zload(v)
        }
        OP_S390_XMOVB_ZREG => {
            return rewrite_value_s390_x_op_s390_xmovb_zreg(v)
        }
        OP_S390_XMOV_BLOAD => {
            return rewrite_value_s390_x_op_s390_xmov_bload(v)
        }
        OP_S390_XMOV_BREG => {
            return rewrite_value_s390_x_op_s390_xmov_breg(v)
        }
        OP_S390_XMOV_BSTORE => {
            return rewrite_value_s390_x_op_s390_xmov_bstore(v)
        }
        OP_S390_XMOV_BSTORECONST => {
            return rewrite_value_s390_x_op_s390_xmov_bstoreconst(v)
        }
        OP_S390_XMOVDBR => {
            return rewrite_value_s390_x_op_s390_xmovdbr(v)
        }
        OP_S390_XMOV_DADDRIDX => {
            return rewrite_value_s390_x_op_s390_xmov_daddridx(v)
        }
        OP_S390_XMOV_DLOAD => {
            return rewrite_value_s390_x_op_s390_xmov_dload(v)
        }
        OP_S390_XMOV_DSTORE => {
            return rewrite_value_s390_x_op_s390_xmov_dstore(v)
        }
        OP_S390_XMOV_DSTORECONST => {
            return rewrite_value_s390_x_op_s390_xmov_dstoreconst(v)
        }
        OP_S390_XMOV_DSTOREIDX => {
            return rewrite_value_s390_x_op_s390_xmov_dstoreidx(v)
        }
        OP_S390_XMOVH_ZLOAD => {
            return rewrite_value_s390_x_op_s390_xmovh_zload(v)
        }
        OP_S390_XMOVH_ZREG => {
            return rewrite_value_s390_x_op_s390_xmovh_zreg(v)
        }
        OP_S390_XMOV_HLOAD => {
            return rewrite_value_s390_x_op_s390_xmov_hload(v)
        }
        OP_S390_XMOV_HREG => {
            return rewrite_value_s390_x_op_s390_xmov_hreg(v)
        }
        OP_S390_XMOV_HSTORE => {
            return rewrite_value_s390_x_op_s390_xmov_hstore(v)
        }
        OP_S390_XMOV_HSTORECONST => {
            return rewrite_value_s390_x_op_s390_xmov_hstoreconst(v)
        }
        OP_S390_XMOV_HSTOREIDX => {
            return rewrite_value_s390_x_op_s390_xmov_hstoreidx(v)
        }
        OP_S390_XMOVWBR => {
            return rewrite_value_s390_x_op_s390_xmovwbr(v)
        }
        OP_S390_XMOVW_ZLOAD => {
            return rewrite_value_s390_x_op_s390_xmovw_zload(v)
        }
        OP_S390_XMOVW_ZREG => {
            return rewrite_value_s390_x_op_s390_xmovw_zreg(v)
        }
        OP_S390_XMOV_WLOAD => {
            return rewrite_value_s390_x_op_s390_xmov_wload(v)
        }
        OP_S390_XMOV_WREG => {
            return rewrite_value_s390_x_op_s390_xmov_wreg(v)
        }
        OP_S390_XMOV_WSTORE => {
            return rewrite_value_s390_x_op_s390_xmov_wstore(v)
        }
        OP_S390_XMOV_WSTORECONST => {
            return rewrite_value_s390_x_op_s390_xmov_wstoreconst(v)
        }
        OP_S390_XMOV_WSTOREIDX => {
            return rewrite_value_s390_x_op_s390_xmov_wstoreidx(v)
        }
        OP_S390_XMULLD => {
            return rewrite_value_s390_x_op_s390_xmulld(v)
        }
        OP_S390_XMULL_DCONST => {
            return rewrite_value_s390_x_op_s390_xmull_dconst(v)
        }
        OP_S390_XMULL_DLOAD => {
            return rewrite_value_s390_x_op_s390_xmull_dload(v)
        }
        OP_S390_XMULLW => {
            return rewrite_value_s390_x_op_s390_xmullw(v)
        }
        OP_S390_XMULL_WCONST => {
            return rewrite_value_s390_x_op_s390_xmull_wconst(v)
        }
        OP_S390_XMULL_WLOAD => {
            return rewrite_value_s390_x_op_s390_xmull_wload(v)
        }
        OP_S390_XNEG => {
            return rewrite_value_s390_x_op_s390_xneg(v)
        }
        OP_S390_XNEGW => {
            return rewrite_value_s390_x_op_s390_xnegw(v)
        }
        OP_S390_XNOT => {
            return rewrite_value_s390_x_op_s390_xnot(v)
        }
        OP_S390_XNOTW => {
            return rewrite_value_s390_x_op_s390_xnotw(v)
        }
        OP_S390_XOR => {
            return rewrite_value_s390_x_op_s390_xor(v)
        }
        OP_S390_XORW => {
            return rewrite_value_s390_x_op_s390_xorw(v)
        }
        OP_S390_XOR_WCONST => {
            return rewrite_value_s390_x_op_s390_xor_wconst(v)
        }
        OP_S390_XOR_WLOAD => {
            return rewrite_value_s390_x_op_s390_xor_wload(v)
        }
        OP_S390_XO_RCONST => {
            return rewrite_value_s390_x_op_s390_xo_rconst(v)
        }
        OP_S390_XO_RLOAD => {
            return rewrite_value_s390_x_op_s390_xo_rload(v)
        }
        OP_S390_XRISBGZ => {
            return rewrite_value_s390_x_op_s390_xrisbgz(v)
        }
        OP_S390_XRLL => {
            return rewrite_value_s390_x_op_s390_xrll(v)
        }
        OP_S390_XRLLG => {
            return rewrite_value_s390_x_op_s390_xrllg(v)
        }
        OP_S390_XSLD => {
            return rewrite_value_s390_x_op_s390_xsld(v)
        }
        OP_S390_XSL_DCONST => {
            return rewrite_value_s390_x_op_s390_xsl_dconst(v)
        }
        OP_S390_XSLW => {
            return rewrite_value_s390_x_op_s390_xslw(v)
        }
        OP_S390_XSL_WCONST => {
            return rewrite_value_s390_x_op_s390_xsl_wconst(v)
        }
        OP_S390_XSRAD => {
            return rewrite_value_s390_x_op_s390_xsrad(v)
        }
        OP_S390_XSRA_DCONST => {
            return rewrite_value_s390_x_op_s390_xsra_dconst(v)
        }
        OP_S390_XSRAW => {
            return rewrite_value_s390_x_op_s390_xsraw(v)
        }
        OP_S390_XSRA_WCONST => {
            return rewrite_value_s390_x_op_s390_xsra_wconst(v)
        }
        OP_S390_XSRD => {
            return rewrite_value_s390_x_op_s390_xsrd(v)
        }
        OP_S390_XSR_DCONST => {
            return rewrite_value_s390_x_op_s390_xsr_dconst(v)
        }
        OP_S390_XSRW => {
            return rewrite_value_s390_x_op_s390_xsrw(v)
        }
        OP_S390_XSR_WCONST => {
            return rewrite_value_s390_x_op_s390_xsr_wconst(v)
        }
        OP_S390_XSTM2 => {
            return rewrite_value_s390_x_op_s390_xstm2(v)
        }
        OP_S390_XSTMG2 => {
            return rewrite_value_s390_x_op_s390_xstmg2(v)
        }
        OP_S390_XSUB => {
            return rewrite_value_s390_x_op_s390_xsub(v)
        }
        OP_S390_XSUBE => {
            return rewrite_value_s390_x_op_s390_xsube(v)
        }
        OP_S390_XSUBW => {
            return rewrite_value_s390_x_op_s390_xsubw(v)
        }
        OP_S390_XSUB_WCONST => {
            return rewrite_value_s390_x_op_s390_xsub_wconst(v)
        }
        OP_S390_XSUB_WLOAD => {
            return rewrite_value_s390_x_op_s390_xsub_wload(v)
        }
        OP_S390_XSU_BCONST => {
            return rewrite_value_s390_x_op_s390_xsu_bconst(v)
        }
        OP_S390_XSU_BLOAD => {
            return rewrite_value_s390_x_op_s390_xsu_bload(v)
        }
        OP_S390_X_SUM_BYTES2 => {
            return rewrite_value_s390_x_op_s390_x_sum_bytes2(v)
        }
        OP_S390_X_SUM_BYTES4 => {
            return rewrite_value_s390_x_op_s390_x_sum_bytes4(v)
        }
        OP_S390_X_SUM_BYTES8 => {
            return rewrite_value_s390_x_op_s390_x_sum_bytes8(v)
        }
        OP_S390_XXOR => {
            return rewrite_value_s390_x_op_s390_xxor(v)
        }
        OP_S390_XXORW => {
            return rewrite_value_s390_x_op_s390_xxorw(v)
        }
        OP_S390_XXOR_WCONST => {
            return rewrite_value_s390_x_op_s390_xxor_wconst(v)
        }
        OP_S390_XXOR_WLOAD => {
            return rewrite_value_s390_x_op_s390_xxor_wload(v)
        }
        OP_S390_XXO_RCONST => {
            return rewrite_value_s390_x_op_s390_xxo_rconst(v)
        }
        OP_S390_XXO_RLOAD => {
            return rewrite_value_s390_x_op_s390_xxo_rload(v)
        }
        OP_SELECT0 => {
            return rewrite_value_s390_x_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_s390_x_op_select1(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_S390_XMOV_HREG
            return true
        }
        OP_SIGN_EXT16TO64 => {
            v.op = OP_S390_XMOV_HREG
            return true
        }
        OP_SIGN_EXT32TO64 => {
            v.op = OP_S390_XMOV_WREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_S390_XMOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_S390_XMOV_BREG
            return true
        }
        OP_SIGN_EXT8TO64 => {
            v.op = OP_S390_XMOV_BREG
            return true
        }
        OP_SLICEMASK => {
            return rewrite_value_s390_x_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_S390_XFSQRT
            return true
        }
        OP_SQRT32 => {
            v.op = OP_S390_XFSQRTS
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_S390_XCAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_s390_x_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_S390_XSUBW
            return true
        }
        OP_SUB32 => {
            v.op = OP_S390_XSUBW
            return true
        }
        OP_SUB32_F => {
            return rewrite_value_s390_x_op_sub32_f(v)
        }
        OP_SUB64 => {
            v.op = OP_S390_XSUB
            return true
        }
        OP_SUB64_F => {
            return rewrite_value_s390_x_op_sub64_f(v)
        }
        OP_SUB8 => {
            v.op = OP_S390_XSUBW
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_S390_XSUB
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_S390_XCAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_S390_XCAL_LTAILINTER
            return true
        }
        OP_TRUNC => {
            return rewrite_value_s390_x_op_trunc(v)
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
            v.op = OP_S390_X_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_S390_XXORW
            return true
        }
        OP_XOR32 => {
            v.op = OP_S390_XXORW
            return true
        }
        OP_XOR64 => {
            v.op = OP_S390_XXOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_S390_XXORW
            return true
        }
        OP_ZERO => {
            return rewrite_value_s390_x_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_S390_XMOVH_ZREG
            return true
        }
        OP_ZERO_EXT16TO64 => {
            v.op = OP_S390_XMOVH_ZREG
            return true
        }
        OP_ZERO_EXT32TO64 => {
            v.op = OP_S390_XMOVW_ZREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_S390_XMOVB_ZREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_S390_XMOVB_ZREG
            return true
        }
        OP_ZERO_EXT8TO64 => {
            v.op = OP_S390_XMOVB_ZREG
            return true
        }
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_add32_f cmd/compile/internal/ssa.rewriteValueS390X_OpAdd32F
function rewrite_value_s390_x_op_add32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XFADDS, types::new_tuple(typ.float32, types::type_flags))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_add64_f cmd/compile/internal/ssa.rewriteValueS390X_OpAdd64F
function rewrite_value_s390_x_op_add64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XFADD, types::new_tuple(typ.float64, types::type_flags))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_addr cmd/compile/internal/ssa.rewriteValueS390X_OpAddr
function rewrite_value_s390_x_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_S390_XMOV_DADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_add32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicAdd32
function rewrite_value_s390_x_op_atomic_add32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_X_ADD_TUPLE_FIRST32)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLAA, types::new_tuple(typ.u_int32, types::type_mem))
        v0.add_arg3(ptr, val, mem)
        v.add_arg2(val, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_add64 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicAdd64
function rewrite_value_s390_x_op_atomic_add64(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_X_ADD_TUPLE_FIRST64)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLAAG, types::new_tuple(typ.u_int64, types::type_mem))
        v0.add_arg3(ptr, val, mem)
        v.add_arg2(val, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_and8 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicAnd8
function rewrite_value_s390_x_op_atomic_and8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XLA_NFLOOR)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XRLL, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XOR_WCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(-1 << 8)
        v1.add_arg(val)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XRXSBG, typ.u_int32)
        v2.aux = s390x_rotate_params_to_aux(s390x::new_rotate_params(59, 60, 3))
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(3 << 3)
        v2.add_arg2(v3, ptr)
        v0.add_arg2(v1, v2)
        v.add_arg3(ptr, v0, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_compare_and_swap32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicCompareAndSwap32
function rewrite_value_s390_x_op_atomic_compare_and_swap32(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let old = v_1
        let new_ = v_2
        let mem = v_3
        v.reset(OP_S390_X_LOWERED_ATOMIC_CAS32)
        v.add_arg4(ptr, old, new_, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_compare_and_swap64 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicCompareAndSwap64
function rewrite_value_s390_x_op_atomic_compare_and_swap64(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let old = v_1
        let new_ = v_2
        let mem = v_3
        v.reset(OP_S390_X_LOWERED_ATOMIC_CAS64)
        v.add_arg4(ptr, old, new_, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_exchange32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicExchange32
function rewrite_value_s390_x_op_atomic_exchange32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_X_LOWERED_ATOMIC_EXCHANGE32)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_exchange64 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicExchange64
function rewrite_value_s390_x_op_atomic_exchange64(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_X_LOWERED_ATOMIC_EXCHANGE64)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_load32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicLoad32
function rewrite_value_s390_x_op_atomic_load32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOVW_ZATOMICLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_load64 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicLoad64
function rewrite_value_s390_x_op_atomic_load64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_DATOMICLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_load8 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicLoad8
function rewrite_value_s390_x_op_atomic_load8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOVB_ZATOMICLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_load_acq32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicLoadAcq32
function rewrite_value_s390_x_op_atomic_load_acq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOVW_ZATOMICLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_load_ptr cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicLoadPtr
function rewrite_value_s390_x_op_atomic_load_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_DATOMICLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_or8 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicOr8
function rewrite_value_s390_x_op_atomic_or8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XLA_OFLOOR)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int32)
        v1.add_arg(val)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XRXSBG, typ.u_int32)
        v2.aux = s390x_rotate_params_to_aux(s390x::new_rotate_params(59, 60, 3))
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(3 << 3)
        v2.add_arg2(v3, ptr)
        v0.add_arg2(v1, v2)
        v.add_arg3(ptr, v0, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_store32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicStore32
function rewrite_value_s390_x_op_atomic_store32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XSYNC)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_WATOMICSTORE, types::type_mem)
        v0.add_arg3(ptr, val, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_store64 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicStore64
function rewrite_value_s390_x_op_atomic_store64(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XSYNC)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DATOMICSTORE, types::type_mem)
        v0.add_arg3(ptr, val, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_store8 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicStore8
function rewrite_value_s390_x_op_atomic_store8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XSYNC)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BATOMICSTORE, types::type_mem)
        v0.add_arg3(ptr, val, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_store_ptr_no_wb cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicStorePtrNoWB
function rewrite_value_s390_x_op_atomic_store_ptr_no_wb(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XSYNC)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DATOMICSTORE, types::type_mem)
        v0.add_arg3(ptr, val, mem)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_atomic_store_rel32 cmd/compile/internal/ssa.rewriteValueS390X_OpAtomicStoreRel32
function rewrite_value_s390_x_op_atomic_store_rel32(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_S390_XMOV_WATOMICSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_avg64u cmd/compile/internal/ssa.rewriteValueS390X_OpAvg64u
function rewrite_value_s390_x_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XADD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSR_DCONST, t)
        v0.aux_int = uint8_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSUB, t)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_bit_len16 cmd/compile/internal/ssa.rewriteValueS390X_OpBitLen16
function rewrite_value_s390_x_op_bit_len16(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_s390_x_op_bit_len32 cmd/compile/internal/ssa.rewriteValueS390X_OpBitLen32
function rewrite_value_s390_x_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_BIT_LEN64)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_bit_len64 cmd/compile/internal/ssa.rewriteValueS390X_OpBitLen64
function rewrite_value_s390_x_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XSUB)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XFLOGR, typ.u_int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_bit_len8 cmd/compile/internal/ssa.rewriteValueS390X_OpBitLen8
function rewrite_value_s390_x_op_bit_len8(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_s390_x_op_bswap16 cmd/compile/internal/ssa.rewriteValueS390X_OpBswap16
function rewrite_value_s390_x_op_bswap16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_S390_XMOVH_ZLOAD {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[1]
        let ptr = x.args[0]
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_S390_XMOVHB_RLOAD, typ.u_int16)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg2(ptr, mem)
        v0.add_arg(v1)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_S390_XMOVH_ZLOADIDX {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVHB_RLOADIDX, typ.int16)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg3(ptr, idx, mem)
        v0.add_arg(v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_ceil cmd/compile/internal/ssa.rewriteValueS390X_OpCeil
function rewrite_value_s390_x_op_ceil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XFIDBR)
        v.aux_int = int8_to_aux_int(6)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_const16 cmd/compile/internal/ssa.rewriteValueS390X_OpConst16
function rewrite_value_s390_x_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_const32 cmd/compile/internal/ssa.rewriteValueS390X_OpConst32
function rewrite_value_s390_x_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_const64 cmd/compile/internal/ssa.rewriteValueS390X_OpConst64
function rewrite_value_s390_x_op_const64(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int64(v.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_const8 cmd/compile/internal/ssa.rewriteValueS390X_OpConst8
function rewrite_value_s390_x_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_const_bool cmd/compile/internal/ssa.rewriteValueS390X_OpConstBool
function rewrite_value_s390_x_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let t = aux_int_to_bool(v.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(b2i(t))
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_const_nil cmd/compile/internal/ssa.rewriteValueS390X_OpConstNil
function rewrite_value_s390_x_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_ctz16 cmd/compile/internal/ssa.rewriteValueS390X_OpCtz16
function rewrite_value_s390_x_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_CTZ64)
        let mutable v0 = b.new_value0(v.pos, OP_OR64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1 << 16)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_ctz32 cmd/compile/internal/ssa.rewriteValueS390X_OpCtz32
function rewrite_value_s390_x_op_ctz32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_S390_XSUB)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XFLOGR, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XANDW, t)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XSUB_WCONST, t)
        v4.aux_int = int32_to_aux_int(1)
        v4.add_arg(x)
        let mutable v5 = b.new_value0(v.pos, OP_S390_XNOTW, t)
        v5.add_arg(x)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_ctz64 cmd/compile/internal/ssa.rewriteValueS390X_OpCtz64
function rewrite_value_s390_x_op_ctz64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_S390_XSUB)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XFLOGR, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XAND, t)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XSU_BCONST, t)
        v3.aux_int = int32_to_aux_int(1)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XNOT, t)
        v4.add_arg(x)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_ctz8 cmd/compile/internal/ssa.rewriteValueS390X_OpCtz8
function rewrite_value_s390_x_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_CTZ64)
        let mutable v0 = b.new_value0(v.pos, OP_OR64, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1 << 8)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div16 cmd/compile/internal/ssa.rewriteValueS390X_OpDiv16
function rewrite_value_s390_x_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div16u cmd/compile/internal/ssa.rewriteValueS390X_OpDiv16u
function rewrite_value_s390_x_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVWU)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div32 cmd/compile/internal/ssa.rewriteValueS390X_OpDiv32
function rewrite_value_s390_x_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_WREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div32u cmd/compile/internal/ssa.rewriteValueS390X_OpDiv32u
function rewrite_value_s390_x_op_div32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVWU)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div64 cmd/compile/internal/ssa.rewriteValueS390X_OpDiv64
function rewrite_value_s390_x_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVD)
        v.add_arg2(x, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div8 cmd/compile/internal/ssa.rewriteValueS390X_OpDiv8
function rewrite_value_s390_x_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_div8u cmd/compile/internal/ssa.rewriteValueS390X_OpDiv8u
function rewrite_value_s390_x_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XDIVWU)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq16 cmd/compile/internal/ssa.rewriteValueS390X_OpEq16
function rewrite_value_s390_x_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq32 cmd/compile/internal/ssa.rewriteValueS390X_OpEq32
function rewrite_value_s390_x_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq32_f cmd/compile/internal/ssa.rewriteValueS390X_OpEq32F
function rewrite_value_s390_x_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMPS, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq64 cmd/compile/internal/ssa.rewriteValueS390X_OpEq64
function rewrite_value_s390_x_op_eq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq64_f cmd/compile/internal/ssa.rewriteValueS390X_OpEq64F
function rewrite_value_s390_x_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq8 cmd/compile/internal/ssa.rewriteValueS390X_OpEq8
function rewrite_value_s390_x_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq_b cmd/compile/internal/ssa.rewriteValueS390X_OpEqB
function rewrite_value_s390_x_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_eq_ptr cmd/compile/internal/ssa.rewriteValueS390X_OpEqPtr
function rewrite_value_s390_x_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_fma cmd/compile/internal/ssa.rewriteValueS390X_OpFMA
function rewrite_value_s390_x_op_fma(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        let z = v_2
        v.reset(OP_S390_XFMADD)
        v.add_arg3(z, x, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_floor cmd/compile/internal/ssa.rewriteValueS390X_OpFloor
function rewrite_value_s390_x_op_floor(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XFIDBR)
        v.aux_int = int8_to_aux_int(7)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_hmul32 cmd/compile/internal/ssa.rewriteValueS390X_OpHmul32
function rewrite_value_s390_x_op_hmul32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSR_DCONST)
        v.aux_int = uint8_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMULLD, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_WREG, typ.int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_WREG, typ.int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_hmul32u cmd/compile/internal/ssa.rewriteValueS390X_OpHmul32u
function rewrite_value_s390_x_op_hmul32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSR_DCONST)
        v.aux_int = uint8_to_aux_int(32)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMULLD, typ.int64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_i_tab cmd/compile/internal/ssa.rewriteValueS390X_OpITab
function rewrite_value_s390_x_op_i_tab(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOAD {
            break
        }
        let mem = v_0.args[1]
        let ptr = v_0.args[0]
        v.reset(OP_S390_XMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_is_in_bounds cmd/compile/internal/ssa.rewriteValueS390X_OpIsInBounds
function rewrite_value_s390_x_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPU, types::type_flags)
        v2.add_arg2(idx, len)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_is_non_nil cmd/compile/internal/ssa.rewriteValueS390X_OpIsNonNil
function rewrite_value_s390_x_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let p = v_0
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCM_PCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(0)
        v2.add_arg(p)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValueS390X_OpIsSliceInBounds
function rewrite_value_s390_x_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPU, types::type_flags)
        v2.add_arg2(idx, len)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq16 cmd/compile/internal/ssa.rewriteValueS390X_OpLeq16
function rewrite_value_s390_x_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq16_u cmd/compile/internal/ssa.rewriteValueS390X_OpLeq16U
function rewrite_value_s390_x_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq32 cmd/compile/internal/ssa.rewriteValueS390X_OpLeq32
function rewrite_value_s390_x_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq32_f cmd/compile/internal/ssa.rewriteValueS390X_OpLeq32F
function rewrite_value_s390_x_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMPS, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq32_u cmd/compile/internal/ssa.rewriteValueS390X_OpLeq32U
function rewrite_value_s390_x_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq64 cmd/compile/internal/ssa.rewriteValueS390X_OpLeq64
function rewrite_value_s390_x_op_leq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq64_f cmd/compile/internal/ssa.rewriteValueS390X_OpLeq64F
function rewrite_value_s390_x_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq64_u cmd/compile/internal/ssa.rewriteValueS390X_OpLeq64U
function rewrite_value_s390_x_op_leq64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPU, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq8 cmd/compile/internal/ssa.rewriteValueS390X_OpLeq8
function rewrite_value_s390_x_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_leq8_u cmd/compile/internal/ssa.rewriteValueS390X_OpLeq8U
function rewrite_value_s390_x_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less16 cmd/compile/internal/ssa.rewriteValueS390X_OpLess16
function rewrite_value_s390_x_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less16_u cmd/compile/internal/ssa.rewriteValueS390X_OpLess16U
function rewrite_value_s390_x_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less32 cmd/compile/internal/ssa.rewriteValueS390X_OpLess32
function rewrite_value_s390_x_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less32_f cmd/compile/internal/ssa.rewriteValueS390X_OpLess32F
function rewrite_value_s390_x_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMPS, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less32_u cmd/compile/internal/ssa.rewriteValueS390X_OpLess32U
function rewrite_value_s390_x_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less64 cmd/compile/internal/ssa.rewriteValueS390X_OpLess64
function rewrite_value_s390_x_op_less64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less64_f cmd/compile/internal/ssa.rewriteValueS390X_OpLess64F
function rewrite_value_s390_x_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less64_u cmd/compile/internal/ssa.rewriteValueS390X_OpLess64U
function rewrite_value_s390_x_op_less64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPU, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less8 cmd/compile/internal/ssa.rewriteValueS390X_OpLess8
function rewrite_value_s390_x_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_less8_u cmd/compile/internal/ssa.rewriteValueS390X_OpLess8U
function rewrite_value_s390_x_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::LESS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_load cmd/compile/internal/ssa.rewriteValueS390X_OpLoad
function rewrite_value_s390_x_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is64_bit_int(t) or is_ptr(t)) {
            break
        }
        v.reset(OP_S390_XMOV_DLOAD)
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
        v.reset(OP_S390_XMOV_WLOAD)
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
        v.reset(OP_S390_XMOVW_ZLOAD)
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
        v.reset(OP_S390_XMOV_HLOAD)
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
        v.reset(OP_S390_XMOVH_ZLOAD)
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
        v.reset(OP_S390_XMOV_BLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.is_boolean() or (is8_bit_int(t) and not t.is_signed())) {
            break
        }
        v.reset(OP_S390_XMOVB_ZLOAD)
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
        v.reset(OP_S390_XFMOV_SLOAD)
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
        v.reset(OP_S390_XFMOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_local_addr cmd/compile/internal/ssa.rewriteValueS390X_OpLocalAddr
function rewrite_value_s390_x_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XMOV_DADDR)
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
        v.reset(OP_S390_XMOV_DADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_lsh16x16 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh16x16
function rewrite_value_s390_x_op_lsh16x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh16x32 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh16x32
function rewrite_value_s390_x_op_lsh16x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh16x64 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh16x64
function rewrite_value_s390_x_op_lsh16x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh16x8 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh16x8
function rewrite_value_s390_x_op_lsh16x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh32x16 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh32x16
function rewrite_value_s390_x_op_lsh32x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh32x32 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh32x32
function rewrite_value_s390_x_op_lsh32x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh32x64 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh32x64
function rewrite_value_s390_x_op_lsh32x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh32x8 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh32x8
function rewrite_value_s390_x_op_lsh32x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh64x16 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh64x16
function rewrite_value_s390_x_op_lsh64x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh64x32 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh64x32
function rewrite_value_s390_x_op_lsh64x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh64x64 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh64x64
function rewrite_value_s390_x_op_lsh64x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh64x8 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh64x8
function rewrite_value_s390_x_op_lsh64x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh8x16 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh8x16
function rewrite_value_s390_x_op_lsh8x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh8x32 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh8x32
function rewrite_value_s390_x_op_lsh8x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh8x64 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh8x64
function rewrite_value_s390_x_op_lsh8x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_lsh8x8 cmd/compile/internal/ssa.rewriteValueS390X_OpLsh8x8
function rewrite_value_s390_x_op_lsh8x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSLW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod16 cmd/compile/internal/ssa.rewriteValueS390X_OpMod16
function rewrite_value_s390_x_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod16u cmd/compile/internal/ssa.rewriteValueS390X_OpMod16u
function rewrite_value_s390_x_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODWU)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod32 cmd/compile/internal/ssa.rewriteValueS390X_OpMod32
function rewrite_value_s390_x_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_WREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod32u cmd/compile/internal/ssa.rewriteValueS390X_OpMod32u
function rewrite_value_s390_x_op_mod32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODWU)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod64 cmd/compile/internal/ssa.rewriteValueS390X_OpMod64
function rewrite_value_s390_x_op_mod64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODD)
        v.add_arg2(x, y)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod8 cmd/compile/internal/ssa.rewriteValueS390X_OpMod8
function rewrite_value_s390_x_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_mod8u cmd/compile/internal/ssa.rewriteValueS390X_OpMod8u
function rewrite_value_s390_x_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XMODWU)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_move cmd/compile/internal/ssa.rewriteValueS390X_OpMove
function rewrite_value_s390_x_op_move(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XMOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZLOAD, typ.u_int8)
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
        v.reset(OP_S390_XMOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZLOAD, typ.u_int16)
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
        v.reset(OP_S390_XMOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVW_ZLOAD, typ.u_int32)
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
        v.reset(OP_S390_XMOV_DSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DLOAD, typ.u_int64)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_S390_XMOV_DSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 24 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_S390_XMOV_DSTORE)
        v.aux_int = int32_to_aux_int(16)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(16)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(8)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DLOAD, typ.u_int64)
        v2.aux_int = int32_to_aux_int(8)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_DSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_DLOAD, typ.u_int64)
        v4.add_arg2(src, mem)
        v3.add_arg3(dst, v4, mem)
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
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOVH_ZLOAD, typ.u_int16)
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
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOVW_ZLOAD, typ.u_int32)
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
        v.reset(OP_S390_XMOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZLOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOVW_ZLOAD, typ.u_int32)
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
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(6)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_HSTORE, types::type_mem)
        v1.aux_int = int32_to_aux_int(4)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOVH_ZLOAD, typ.u_int16)
        v2.aux_int = int32_to_aux_int(4)
        v2.add_arg2(src, mem)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_WSTORE, types::type_mem)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVW_ZLOAD, typ.u_int32)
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
        if not (s > 0 and s <= 256 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_S390_XMVC)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(s as int32, 0))
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 256 and s <= 512 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_S390_XMVC)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off((s as int32) - 256, 256))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMVC, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(256, 0))
        v0.add_arg3(dst, src, mem)
        v.add_arg3(dst, src, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 512 and s <= 768 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_S390_XMVC)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off((s as int32) - 512, 512))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMVC, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(256, 256))
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMVC, types::type_mem)
        v1.aux_int = val_and_off_to_aux_int(make_val_and_off(256, 0))
        v1.add_arg3(dst, src, mem)
        v0.add_arg3(dst, src, v1)
        v.add_arg3(dst, src, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 768 and s <= 1024 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_S390_XMVC)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off((s as int32) - 768, 768))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMVC, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(256, 512))
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMVC, types::type_mem)
        v1.aux_int = val_and_off_to_aux_int(make_val_and_off(256, 256))
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMVC, types::type_mem)
        v2.aux_int = val_and_off_to_aux_int(make_val_and_off(256, 0))
        v2.add_arg3(dst, src, mem)
        v1.add_arg3(dst, src, v2)
        v0.add_arg3(dst, src, v1)
        v.add_arg3(dst, src, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 1024 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_S390_X_LOWERED_MOVE)
        v.aux_int = int64_to_aux_int(s % 256)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XADD, src.type)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(s / 256 * 256)
        v0.add_arg2(src, v1)
        v.add_arg4(dst, src, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_neq16 cmd/compile/internal/ssa.rewriteValueS390X_OpNeq16
function rewrite_value_s390_x_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq32 cmd/compile/internal/ssa.rewriteValueS390X_OpNeq32
function rewrite_value_s390_x_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq32_f cmd/compile/internal/ssa.rewriteValueS390X_OpNeq32F
function rewrite_value_s390_x_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMPS, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq64 cmd/compile/internal/ssa.rewriteValueS390X_OpNeq64
function rewrite_value_s390_x_op_neq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq64_f cmd/compile/internal/ssa.rewriteValueS390X_OpNeq64F
function rewrite_value_s390_x_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XFCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq8 cmd/compile/internal/ssa.rewriteValueS390X_OpNeq8
function rewrite_value_s390_x_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq_b cmd/compile/internal/ssa.rewriteValueS390X_OpNeqB
function rewrite_value_s390_x_op_neq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v4.add_arg(y)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_neq_ptr cmd/compile/internal/ssa.rewriteValueS390X_OpNeqPtr
function rewrite_value_s390_x_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(s390x::NOT_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v2.add_arg2(x, y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_not cmd/compile/internal/ssa.rewriteValueS390X_OpNot
function rewrite_value_s390_x_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XXOR_WCONST)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_off_ptr cmd/compile/internal/ssa.rewriteValueS390X_OpOffPtr
function rewrite_value_s390_x_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if ptr.op != OP_SP {
            break
        }
        v.reset(OP_S390_XMOV_DADDR)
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
        v.reset(OP_S390_XAD_DCONST)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_S390_XADD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(off)
        v.add_arg2(v0, ptr)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_pop_count16 cmd/compile/internal/ssa.rewriteValueS390X_OpPopCount16
function rewrite_value_s390_x_op_pop_count16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XMOVB_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_X_SUM_BYTES2, typ.u_int8)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XPOPCNT, typ.u_int16)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_pop_count32 cmd/compile/internal/ssa.rewriteValueS390X_OpPopCount32
function rewrite_value_s390_x_op_pop_count32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XMOVB_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_X_SUM_BYTES4, typ.u_int8)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XPOPCNT, typ.u_int32)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_pop_count64 cmd/compile/internal/ssa.rewriteValueS390X_OpPopCount64
function rewrite_value_s390_x_op_pop_count64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XMOVB_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_X_SUM_BYTES8, typ.u_int8)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XPOPCNT, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_pop_count8 cmd/compile/internal/ssa.rewriteValueS390X_OpPopCount8
function rewrite_value_s390_x_op_pop_count8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XPOPCNT)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueS390X_OpRotateLeft16
function rewrite_value_s390_x_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueS390X_OpRotateLeft8
function rewrite_value_s390_x_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_round cmd/compile/internal/ssa.rewriteValueS390X_OpRound
function rewrite_value_s390_x_op_round(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XFIDBR)
        v.aux_int = int8_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_round_to_even cmd/compile/internal/ssa.rewriteValueS390X_OpRoundToEven
function rewrite_value_s390_x_op_round_to_even(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XFIDBR)
        v.aux_int = int8_to_aux_int(4)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16Ux16
function rewrite_value_s390_x_op_rsh16_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16Ux32
function rewrite_value_s390_x_op_rsh16_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16Ux64
function rewrite_value_s390_x_op_rsh16_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16Ux8
function rewrite_value_s390_x_op_rsh16_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16x16
function rewrite_value_s390_x_op_rsh16x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16x32
function rewrite_value_s390_x_op_rsh16x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16x64
function rewrite_value_s390_x_op_rsh16x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh16x8
function rewrite_value_s390_x_op_rsh16x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32Ux16
function rewrite_value_s390_x_op_rsh32_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32Ux32
function rewrite_value_s390_x_op_rsh32_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32Ux64
function rewrite_value_s390_x_op_rsh32_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32Ux8
function rewrite_value_s390_x_op_rsh32_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32x16
function rewrite_value_s390_x_op_rsh32x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32x32
function rewrite_value_s390_x_op_rsh32x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32x64
function rewrite_value_s390_x_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh32x8
function rewrite_value_s390_x_op_rsh32x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64Ux16
function rewrite_value_s390_x_op_rsh64_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64Ux32
function rewrite_value_s390_x_op_rsh64_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64Ux64
function rewrite_value_s390_x_op_rsh64_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64Ux8
function rewrite_value_s390_x_op_rsh64_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRD, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v.add_arg3(v0, v1, v2)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64x16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64x16
function rewrite_value_s390_x_op_rsh64x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64x32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64x32
function rewrite_value_s390_x_op_rsh64x32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64x64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64x64
function rewrite_value_s390_x_op_rsh64x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        v2.add_arg(y)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh64x8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh64x8
function rewrite_value_s390_x_op_rsh64x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v0.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v1.aux_int = int64_to_aux_int(63)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(64)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v3.add_arg(y)
        v2.add_arg(v3)
        v0.add_arg3(y, v1, v2)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8Ux16
function rewrite_value_s390_x_op_rsh8_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8Ux32
function rewrite_value_s390_x_op_rsh8_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8Ux64
function rewrite_value_s390_x_op_rsh8_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8Ux8
function rewrite_value_s390_x_op_rsh8_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XLOCGR)
        v.type = t
        v.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSRW, t)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v.add_arg3(v0, v2, v3)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8x16
function rewrite_value_s390_x_op_rsh8x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVH_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8x32
function rewrite_value_s390_x_op_rsh8x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8x64
function rewrite_value_s390_x_op_rsh8x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        v3.add_arg(y)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueS390X_OpRsh8x8
function rewrite_value_s390_x_op_rsh8x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_S390_XSRAW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_BREG, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XLOCGR, y.type)
        v1.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, y.type)
        v2.aux_int = int64_to_aux_int(63)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(64)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XMOVB_ZREG, typ.u_int64)
        v4.add_arg(y)
        v3.add_arg(v4)
        v1.add_arg3(y, v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_xadd cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADD
function rewrite_value_s390_x_op_s390_xadd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is32_bit(c) and not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XAD_DCONST)
                v.aux_int = int32_to_aux_int(c as int32)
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
                let idx = v_0
                if v_1.op != OP_S390_XMOV_DADDR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let s = aux_to_sym(v_1.aux)
                let ptr = v_1.args[0]
                if not (ptr.op != OP_SB) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XMOV_DADDRIDX)
                v.aux_int = int32_to_aux_int(c)
                v.aux = sym_to_aux(s)
                v.add_arg2(ptr, idx)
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
                if v_1.op != OP_S390_XNEG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_S390_XSUB)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XAD_DLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xaddc cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDC
function rewrite_value_s390_x_op_s390_xaddc(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is16_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XADD_CCONST)
                v.aux_int = int16_to_aux_int(c as int16)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xadde cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDE
function rewrite_value_s390_x_op_s390_xadde(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_S390_X_FLAG_EQ {
            break
        }
        v.reset(OP_S390_XADDC)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_S390_X_FLAG_LT {
            break
        }
        v.reset(OP_S390_XADDC)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_S390_XADD_CCONST or aux_int_to_int16(v_2_0.aux_int) != -1 {
            break
        }
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_SELECT0 {
            break
        }
        let v_2_0_0_0 = v_2_0_0.args[0]
        if v_2_0_0_0.op != OP_S390_XADDE {
            break
        }
        let c = v_2_0_0_0.args[2]
        let v_2_0_0_0_0 = v_2_0_0_0.args[0]
        if v_2_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_2_0_0_0_0.aux_int) != 0 {
            break
        }
        let v_2_0_0_0_1 = v_2_0_0_0.args[1]
        if v_2_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_2_0_0_0_1.aux_int) != 0 {
            break
        }
        v.reset(OP_S390_XADDE)
        v.add_arg3(x, y, c)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xaddw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDW
function rewrite_value_s390_x_op_s390_xaddw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XADD_WCONST)
                v.aux_int = int32_to_aux_int(c as int32)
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
                if v_1.op != OP_S390_XNEGW {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_S390_XSUBW)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_WLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XADD_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOVW_ZLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XADD_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xadd_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDWconst
function rewrite_value_s390_x_op_s390_xadd_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c as int32 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c as int64) + d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XADD_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XADD_WCONST)
        v.aux_int = int32_to_aux_int((c + d) as int32)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xadd_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDWload
function rewrite_value_s390_x_op_s390_xadd_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XADD_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XADD_WLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xad_dconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDconst
function rewrite_value_s390_x_op_s390_xad_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        if x.op != OP_SB or not ((c + d) & 1 == 0 and is32_bit((c as int64) + (d as int64))) {
            break
        }
        v.reset(OP_S390_XMOV_DADDR)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        if not (x.op != OP_SB and is20_bit((c as int64) + (d as int64))) {
            break
        }
        v.reset(OP_S390_XMOV_DADDR)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DADDRIDX {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not is20_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_DADDRIDX)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c as int64) + d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP_S390_XAD_DCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xad_dload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XADDload
function rewrite_value_s390_x_op_s390_xad_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        let ptr1 = v_1
        if v_2.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_2.aux_int) != off or aux_to_sym(v_2.aux) != sym {
            break
        }
        let y = v_2.args[1]
        let ptr2 = v_2.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XADD)
        let mutable v0 = b.new_value0(v_2.pos, OP_S390_XLGDR, t)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XAD_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XAD_DLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xand cmd/compile/internal/ssa.rewriteValueS390X_OpS390XAND
function rewrite_value_s390_x_op_s390_xand(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (s390x::new_rotate_params(0, 63, 0).out_merge(c as uint64) != nil) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XRISBGZ)
                v.aux = s390x_rotate_params_to_aux(*s390x::new_rotate_params(0, 63, 0).out_merge(c as uint64))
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
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is32_bit(c) and c < 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XAN_DCONST)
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
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is32_bit(c) and c >= 0) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XMOVW_ZREG)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int(c as int32)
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
                if v_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XMOV_DCONST)
                v.aux_int = int64_to_aux_int(c & d)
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
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XAN_DLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xandw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XANDW
function rewrite_value_s390_x_op_s390_xandw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XAND_WCONST)
                v.aux_int = int32_to_aux_int(c as int32)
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
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_WLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XAND_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOVW_ZLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XAND_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xand_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XANDWconst
function rewrite_value_s390_x_op_s390_xand_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XAND_WCONST)
        v.aux_int = int32_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0x00ff {
            break
        }
        let x = v_0
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0xffff {
            break
        }
        let x = v_0
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if not (c as int32 == 0) {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c as int32 == -1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c as int64) & d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xand_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XANDWload
function rewrite_value_s390_x_op_s390_xand_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XAND_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XAND_WLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xan_dconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XANDconst
function rewrite_value_s390_x_op_s390_xan_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_S390_XAN_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XAN_DCONST)
        v.aux_int = int64_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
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
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c & d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xan_dload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XANDload
function rewrite_value_s390_x_op_s390_xan_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        let ptr1 = v_1
        if v_2.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_2.aux_int) != off or aux_to_sym(v_2.aux) != sym {
            break
        }
        let y = v_2.args[1]
        let ptr2 = v_2.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XAND)
        let mutable v0 = b.new_value0(v_2.pos, OP_S390_XLGDR, t)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XAN_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XAN_DLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmp cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMP
function rewrite_value_s390_x_op_s390_xcmp(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is32_bit(c) {
            break
        }
        v.reset(OP_S390_XCM_PCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        if not is32_bit(c) {
            break
        }
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCM_PCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMP, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmpu cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPU
function rewrite_value_s390_x_op_s390_xcmpu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_u32_bit(c) {
            break
        }
        v.reset(OP_S390_XCMP_UCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        if not is_u32_bit(c) {
            break
        }
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMP_UCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMPU, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmp_uconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPUconst
function rewrite_value_s390_x_op_s390_xcmp_uconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint64 == y as uint64) {
            break
        }
        v.reset(OP_S390_X_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint64 < y as uint64) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint64 > y as uint64) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XSR_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        if not (c > 0 and c < 64 and 1 << ((64 - c) as uint) <= n as uint64) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        if not (r.out_mask() < c as uint32 as uint64) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOV_HREG {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOVH_ZREG {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOV_BREG {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOVB_ZREG {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(x.aux_int)
        if not (m as int32 >= 0) {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(x.aux_int)
        if not (m as int32 >= 0) {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmpw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPW
function rewrite_value_s390_x_op_s390_xcmpw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMP_WCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMPW, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XCMPW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XCMPW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        let y = v_1
        v.reset(OP_S390_XCMPW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        let y = v_1
        v.reset(OP_S390_XCMPW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmpwu cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPWU
function rewrite_value_s390_x_op_s390_xcmpwu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMPW_UCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if not canon_less_than(x, y) {
            break
        }
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XCMPWU, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XCMPWU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XCMPWU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        let y = v_1
        v.reset(OP_S390_XCMPWU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        let y = v_1
        v.reset(OP_S390_XCMPWU)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmpw_uconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPWUconst
function rewrite_value_s390_x_op_s390_xcmpw_uconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint32 == y as uint32) {
            break
        }
        v.reset(OP_S390_X_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint32 < y as uint32) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as uint32 > y as uint32) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVB_ZREG or not (0xff < c) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVH_ZREG or not (0xffff < c) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XSR_WCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        if not (c > 0 and c < 32 and 1 << ((32 - c) as uint) <= n as uint32) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (m as uint32 < n as uint32) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcmp_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPWconst
function rewrite_value_s390_x_op_s390_xcmp_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 == y as int32) {
            break
        }
        v.reset(OP_S390_X_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 < y as int32) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x as int32 > y as int32) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVB_ZREG or not (0xff < c) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVH_ZREG or not (0xffff < c) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XSR_WCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        if not (c > 0 and n < 0) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (m as int32 >= 0 and m as int32 < n as int32) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XSR_WCONST {
            break
        }
        let c = aux_int_to_uint8(x.aux_int)
        if not (c > 0 and n >= 0) {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcm_pconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCMPconst
function rewrite_value_s390_x_op_s390_xcm_pconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x == y as int64) {
            break
        }
        v.reset(OP_S390_X_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x < y as int64) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let x = aux_int_to_int64(v_0.aux_int)
        if not (x > y as int64) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XSR_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        if not (c > 0 and n < 0) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        if not (c > 0 and r.out_mask() < c as uint64) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOV_HREG {
            break
        }
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOVH_ZREG {
            break
        }
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOV_BREG {
            break
        }
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XMOVB_ZREG {
            break
        }
        v.reset(OP_S390_XCMP_WCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(x.aux_int)
        if not (m as int32 >= 0 and c >= 0) {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(x.aux_int)
        if not (m as int32 >= 0 and c >= 0) {
            break
        }
        v.reset(OP_S390_XCMPW_UCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_S390_XSR_DCONST {
            break
        }
        let c = aux_int_to_uint8(x.aux_int)
        if not (c > 0 and n >= 0) {
            break
        }
        v.reset(OP_S390_XCMP_UCONST)
        v.aux_int = int32_to_aux_int(n)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xcpsdr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XCPSDR
function rewrite_value_s390_x_op_s390_xcpsdr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let y = v_0
        if v_1.op != OP_S390_XFMOV_DCONST {
            break
        }
        let c = aux_int_to_float64(v_1.aux_int)
        if not (not math::signbit(c)) {
            break
        }
        v.reset(OP_S390_XLPDFR)
        v.add_arg(y)
        return true
    }
    loop {
        let y = v_0
        if v_1.op != OP_S390_XFMOV_DCONST {
            break
        }
        let c = aux_int_to_float64(v_1.aux_int)
        if not math::signbit(c) {
            break
        }
        v.reset(OP_S390_XLNDFR)
        v.add_arg(y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfcmp cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFCMP
function rewrite_value_s390_x_op_s390_xfcmp(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XFMOV_DCONST or aux_int_to_float64(v_1.aux_int) != 0.0 {
            break
        }
        v.reset(OP_S390_XLTDBR)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XFMOV_DCONST or aux_int_to_float64(v_0.aux_int) != 0.0 {
            break
        }
        let x = v_1
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLTDBR, v.type)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfcmps cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFCMPS
function rewrite_value_s390_x_op_s390_xfcmps(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XFMOV_SCONST or aux_int_to_float32(v_1.aux_int) != 0.0 {
            break
        }
        v.reset(OP_S390_XLTEBR)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XFMOV_SCONST or aux_int_to_float32(v_0.aux_int) != 0.0 {
            break
        }
        let x = v_1
        v.reset(OP_S390_X_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLTEBR, v.type)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfmov_dload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFMOVDload
function rewrite_value_s390_x_op_s390_xfmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XLDGR)
        v.add_arg(x)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XFMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XFMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfmov_dstore cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFMOVDstore
function rewrite_value_s390_x_op_s390_xfmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XFMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XFMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfmov_sload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFMOVSload
function rewrite_value_s390_x_op_s390_xfmov_sload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XFMOV_SSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XFMOV_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XFMOV_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfmov_sstore cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFMOVSstore
function rewrite_value_s390_x_op_s390_xfmov_sstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XFMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XFMOV_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfneg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFNEG
function rewrite_value_s390_x_op_s390_xfneg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_S390_XLPDFR {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XLNDFR)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XLNDFR {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XLPDFR)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xfnegs cmd/compile/internal/ssa.rewriteValueS390X_OpS390XFNEGS
function rewrite_value_s390_x_op_s390_xfnegs(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_S390_XLPDFR {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XLNDFR)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XLNDFR {
            break
        }
        let x = v_0.args[0]
        v.reset(OP_S390_XLPDFR)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xldgr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLDGR
function rewrite_value_s390_x_op_s390_xldgr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (r == s390x::new_rotate_params(1, 63, 0)) {
            break
        }
        v.reset(OP_S390_XLPDFR)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLDGR, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_S390_XOR {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0.aux_int) != -1 << 63 {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let x = v_0_1
                v.reset(OP_S390_XLNDFR)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XLDGR, t)
                v0.add_arg(x)
                v.add_arg(v0)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XO_RLOAD {
            break
        }
        let t1 = x.type
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[2]
        let x_0 = x.args[0]
        if x_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(x_0.aux_int) != -1 << 63 {
            break
        }
        let ptr = x.args[1]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XLNDFR, t)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_S390_XLDGR, t)
        let mutable v2 = b.new_value0(x.pos, OP_S390_XMOV_DLOAD, t1)
        v2.aux_int = int32_to_aux_int(off)
        v2.aux = sym_to_aux(sym)
        v2.add_arg2(ptr, mem)
        v1.add_arg(v2)
        v0.add_arg(v1)
        return true
    }
    loop {
        if v_0.op != OP_S390_XLGDR {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xledbr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLEDBR
function rewrite_value_s390_x_op_s390_xledbr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_S390_XLPDFR {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XLDEBR {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_S390_XLPDFR)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XLNDFR {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XLDEBR {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_S390_XLNDFR)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xlgdr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLGDR
function rewrite_value_s390_x_op_s390_xlgdr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_S390_XLDGR {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xlocgr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLOCGR
function rewrite_value_s390_x_op_s390_xlocgr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_0
        let y = v_1
        if v_2.op != OP_S390_X_INVERT_FLAGS {
            break
        }
        let cmp = v_2.args[0]
        v.reset(OP_S390_XLOCGR)
        v.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
        v.add_arg3(x, y, cmp)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_1
        if v_2.op != OP_S390_X_FLAG_EQ or not (c & s390x::EQUAL != 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_1
        if v_2.op != OP_S390_X_FLAG_LT or not (c & s390x::LESS != 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_1
        if v_2.op != OP_S390_X_FLAG_GT or not (c & s390x::GREATER != 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_1
        if v_2.op != OP_S390_X_FLAG_OV or not (c & s390x::UNORDERED != 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_0
        if v_2.op != OP_S390_X_FLAG_EQ or not (c & s390x::EQUAL == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_0
        if v_2.op != OP_S390_X_FLAG_LT or not (c & s390x::LESS == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_0
        if v_2.op != OP_S390_X_FLAG_GT or not (c & s390x::GREATER == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_to_s390x_cc_mask(v.aux)
        let x = v_0
        if v_2.op != OP_S390_X_FLAG_OV or not (c & s390x::UNORDERED == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xltdbr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLTDBR
function rewrite_value_s390_x_op_s390_xltdbr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let b = v.block
    loop {
        if v_0.op != OP_SELECT0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XFADD or not (b == x.block) {
            break
        }
        v.reset(OP_SELECT1)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_SELECT0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XFSUB or not (b == x.block) {
            break
        }
        v.reset(OP_SELECT1)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xltebr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLTEBR
function rewrite_value_s390_x_op_s390_xltebr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let b = v.block
    loop {
        if v_0.op != OP_SELECT0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XFADDS or not (b == x.block) {
            break
        }
        v.reset(OP_SELECT1)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_SELECT0 {
            break
        }
        let x = v_0.args[0]
        if x.op != OP_S390_XFSUBS or not (b == x.block) {
            break
        }
        v.reset(OP_SELECT1)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_cr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLoweredPanicBoundsCR
function rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_cr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_S390_X_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: p.c, cy: c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLoweredPanicBoundsRC
function rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_S390_X_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLoweredPanicBoundsRR
function rewrite_value_s390_x_op_s390_x_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        v.reset(OP_S390_X_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_S390_X_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_x_lowered_round32_f cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLoweredRound32F
function rewrite_value_s390_x_op_s390_x_lowered_round32_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_S390_XFMOV_SCONST {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_x_lowered_round64_f cmd/compile/internal/ssa.rewriteValueS390X_OpS390XLoweredRound64F
function rewrite_value_s390_x_op_s390_x_lowered_round64_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_S390_XFMOV_DCONST {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovb_zload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVBZload
function rewrite_value_s390_x_op_s390_xmovb_zload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_BSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOVB_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XMOVB_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovb_zreg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVBZreg
function rewrite_value_s390_x_op_s390_xmovb_zreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_BREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_HREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_WREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVB_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVB_ZLOAD or not (not x.type.is_signed() or x.type.size() > 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XMOV_BLOAD {
            break
        }
        let o = aux_int_to_int32(x.aux_int)
        let s = aux_to_sym(x.aux)
        let mem = x.args[1]
        let p = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOVB_ZLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(o)
        v0.aux = sym_to_aux(s)
        v0.add_arg2(p, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (not t.is_signed() and t.size() == 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint8 as int64)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XLOCGR {
            break
        }
        _ = x.args[1]
        let x_0 = x.args[0]
        if x_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(x_0.aux_int)
        let x_1 = x.args[1]
        if x_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(x_1.aux_int)
        if not (c as uint8 as int64 == c and d as uint8 as int64 == d and (not x.type.is_signed() or x.type.size() > 1)) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (r.out_merge(0x000000ff) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(*r.out_merge(0x000000ff))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XMOVW_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(m as uint8 as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_bload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVBload
function rewrite_value_s390_x_op_s390_xmov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_BSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XMOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_breg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVBreg
function rewrite_value_s390_x_op_s390_xmov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_BREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_HREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_WREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVB_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOV_BLOAD or not (x.type.is_signed() or x.type.size() == 8) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XMOVB_ZLOAD {
            break
        }
        let o = aux_int_to_int32(x.aux_int)
        let s = aux_to_sym(x.aux)
        let mem = x.args[1]
        let p = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOV_BLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(o)
        v0.aux = sym_to_aux(s)
        v0.add_arg2(p, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (t.is_signed() and t.size() == 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int8 as int64)
        return true
    }
    loop {
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (m as int8 >= 0) {
            break
        }
        v.reset(OP_S390_XMOVW_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(m as uint8 as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_bstore cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVBstore
function rewrite_value_s390_x_op_s390_xmov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is20_bit(off as int64) and ptr.op != OP_SB) {
            break
        }
        v.reset(OP_S390_XMOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int8 as int32, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP_S390_XMOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_bstoreconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVBstoreconst
function rewrite_value_s390_x_op_s390_xmov_bstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit(sc.off64() + (off as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (ptr.op != OP_SB and can_merge_sym(sym1, sym2) and sc.can_add32(off)) {
            break
        }
        v.reset(OP_S390_XMOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovdbr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVDBR
function rewrite_value_s390_x_op_s390_xmovdbr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_S390_XMOV_DLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOVDB_RLOAD, typ.u_int64)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_S390_XMOV_DLOADIDX {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVDB_RLOADIDX, typ.int64)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, idx, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_daddridx cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVDaddridx
function rewrite_value_s390_x_op_s390_xmov_daddridx(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let y = v_1
        if not is20_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_DADDRIDX)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let d = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not is20_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_DADDRIDX)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and x.op != OP_SB) {
            break
        }
        v.reset(OP_S390_XMOV_DADDRIDX)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let y = v_1.args[0]
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and y.op != OP_SB) {
            break
        }
        v.reset(OP_S390_XMOV_DADDRIDX)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_dload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVDload
function rewrite_value_s390_x_op_s390_xmov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XLGDR)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 8 == 0 and (off1 + off2) % 8 == 0))) {
            break
        }
        v.reset(OP_S390_XMOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_dstore cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVDstore
function rewrite_value_s390_x_op_s390_xmov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is16_bit(c) and is_u12_bit(off as int64) and ptr.op != OP_SB) {
            break
        }
        v.reset(OP_S390_XMOV_DSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int32, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 8 == 0 and (off1 + off2) % 8 == 0))) {
            break
        }
        v.reset(OP_S390_XMOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w1 = v_1
        let x = v_2
        if x.op != OP_S390_XMOV_DSTORE or aux_int_to_int32(x.aux_int) != i - 8 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[2]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        if not (p.op != OP_SB and x.uses == 1 and is20_bit((i as int64) - 8) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTMG2)
        v.aux_int = int32_to_aux_int(i - 8)
        v.aux = sym_to_aux(s)
        v.add_arg4(p, w0, w1, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w2 = v_1
        let x = v_2
        if x.op != OP_S390_XSTMG2 or aux_int_to_int32(x.aux_int) != i - 16 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[3]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        let w1 = x.args[2]
        if not (x.uses == 1 and is20_bit((i as int64) - 16) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTMG3)
        v.aux_int = int32_to_aux_int(i - 16)
        v.aux = sym_to_aux(s)
        v.add_arg5(p, w0, w1, w2, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w3 = v_1
        let x = v_2
        if x.op != OP_S390_XSTMG3 or aux_int_to_int32(x.aux_int) != i - 24 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[4]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        let w1 = x.args[2]
        let w2 = x.args[3]
        if not (x.uses == 1 and is20_bit((i as int64) - 24) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTMG4)
        v.aux_int = int32_to_aux_int(i - 24)
        v.aux = sym_to_aux(s)
        v.add_arg6(p, w0, w1, w2, w3, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let r = v_1
        if r.op != OP_S390_XMOVDBR {
            break
        }
        let x = r.args[0]
        let mem = v_2
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_S390_XMOVDB_RSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_dstoreconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVDstoreconst
function rewrite_value_s390_x_op_s390_xmov_dstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u12_bit(sc.off64() + (off as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_DSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (ptr.op != OP_SB and can_merge_sym(sym1, sym2) and sc.can_add32(off)) {
            break
        }
        v.reset(OP_S390_XMOV_DSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_dstoreidx cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVDstoreidx
function rewrite_value_s390_x_op_s390_xmov_dstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let r = v_2
        if r.op != OP_S390_XMOVDBR {
            break
        }
        let x = r.args[0]
        let mem = v_3
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_S390_XMOVDB_RSTOREIDX)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovh_zload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHZload
function rewrite_value_s390_x_op_s390_xmovh_zload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_HSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOVH_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 2 == 0 and (off1 + off2) % 2 == 0))) {
            break
        }
        v.reset(OP_S390_XMOVH_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovh_zreg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHZreg
function rewrite_value_s390_x_op_s390_xmovh_zreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVB_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_HREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_WREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVB_ZLOAD or not (not x.type.is_signed() or x.type.size() > 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVH_ZLOAD or not (not x.type.is_signed() or x.type.size() > 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XMOV_HLOAD {
            break
        }
        let o = aux_int_to_int32(x.aux_int)
        let s = aux_to_sym(x.aux)
        let mem = x.args[1]
        let p = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOVH_ZLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(o)
        v0.aux = sym_to_aux(s)
        v0.add_arg2(p, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (not t.is_signed() and t.size() <= 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint16 as int64)
        return true
    }
    loop {
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (r.out_merge(0x0000ffff) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(*r.out_merge(0x0000ffff))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XMOVW_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(m as uint16 as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_hload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHload
function rewrite_value_s390_x_op_s390_xmov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_HSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 2 == 0 and (off1 + off2) % 2 == 0))) {
            break
        }
        v.reset(OP_S390_XMOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_hreg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHreg
function rewrite_value_s390_x_op_s390_xmov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_BREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_HREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_WREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOV_BLOAD or not (x.type.is_signed() or x.type.size() == 8) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOV_HLOAD or not (x.type.is_signed() or x.type.size() == 8) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVB_ZLOAD or not (not x.type.is_signed() or x.type.size() > 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XMOVH_ZLOAD {
            break
        }
        let o = aux_int_to_int32(x.aux_int)
        let s = aux_to_sym(x.aux)
        let mem = x.args[1]
        let p = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOV_HLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(o)
        v0.aux = sym_to_aux(s)
        v0.add_arg2(p, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (t.is_signed() and t.size() <= 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int16 as int64)
        return true
    }
    loop {
        if v_0.op != OP_S390_XAND_WCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (m as int16 >= 0) {
            break
        }
        v.reset(OP_S390_XMOVW_ZREG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(m as uint16 as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_hstore cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHstore
function rewrite_value_s390_x_op_s390_xmov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_S390_XMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_S390_XMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is_u12_bit(off as int64) and ptr.op != OP_SB) {
            break
        }
        v.reset(OP_S390_XMOV_HSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int16 as int32, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 2 == 0 and (off1 + off2) % 2 == 0))) {
            break
        }
        v.reset(OP_S390_XMOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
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
        v.reset(OP_S390_XMOVHB_RSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_hstoreconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHstoreconst
function rewrite_value_s390_x_op_s390_xmov_hstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u12_bit(sc.off64() + (off as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_HSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (ptr.op != OP_SB and can_merge_sym(sym1, sym2) and sc.can_add32(off)) {
            break
        }
        v.reset(OP_S390_XMOV_HSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_hstoreidx cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVHstoreidx
function rewrite_value_s390_x_op_s390_xmov_hstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        if v_2.op != OP_BSWAP16 {
            break
        }
        let val = v_2.args[0]
        let mem = v_3
        v.reset(OP_S390_XMOVHB_RSTOREIDX)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovwbr cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWBR
function rewrite_value_s390_x_op_s390_xmovwbr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if x.op != OP_S390_XMOVW_ZLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(x.pos, OP_S390_XMOVWB_RLOAD, typ.u_int32)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg2(ptr, mem)
        v0.add_arg(v1)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_S390_XMOVW_ZLOADIDX {
            break
        }
        let off = aux_int_to_int32(x.aux_int)
        let sym = aux_to_sym(x.aux)
        let mem = x.args[2]
        let ptr = x.args[0]
        let idx = x.args[1]
        if not (x.uses == 1) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOVW_ZREG, typ.u_int64)
        v.copy_of(v0)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOVWB_RLOADIDX, typ.int32)
        v1.aux_int = int32_to_aux_int(off)
        v1.aux = sym_to_aux(sym)
        v1.add_arg3(ptr, idx, mem)
        v0.add_arg(v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovw_zload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWZload
function rewrite_value_s390_x_op_s390_xmovw_zload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMOVW_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOVW_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 4 == 0 and (off1 + off2) % 4 == 0))) {
            break
        }
        v.reset(OP_S390_XMOVW_ZLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmovw_zreg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWZreg
function rewrite_value_s390_x_op_s390_xmovw_zreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVB_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_WREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVW_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOVW_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVB_ZLOAD or not (not x.type.is_signed() or x.type.size() > 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVH_ZLOAD or not (not x.type.is_signed() or x.type.size() > 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVW_ZLOAD or not (not x.type.is_signed() or x.type.size() > 4) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XMOV_WLOAD {
            break
        }
        let o = aux_int_to_int32(x.aux_int)
        let s = aux_to_sym(x.aux)
        let mem = x.args[1]
        let p = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOVW_ZLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(o)
        v0.aux = sym_to_aux(s)
        v0.add_arg2(p, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (not t.is_signed() and t.size() <= 4) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c as uint32 as int64)
        return true
    }
    loop {
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (r.out_merge(0xffffffff) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(*r.out_merge(0xffffffff))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWload
function rewrite_value_s390_x_op_s390_xmov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr1 = v_0
        if v_1.op != OP_S390_XMOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 4 == 0 and (off1 + off2) % 4 == 0))) {
            break
        }
        v.reset(OP_S390_XMOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_wreg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWreg
function rewrite_value_s390_x_op_s390_xmov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_BREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_HREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOV_WREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let e = v_0
        if e.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = e.args[0]
        if not clobber_if_dead(e) {
            break
        }
        v.reset(OP_S390_XMOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOV_BLOAD or not (x.type.is_signed() or x.type.size() == 8) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOV_HLOAD or not (x.type.is_signed() or x.type.size() == 8) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOV_WLOAD or not (x.type.is_signed() or x.type.size() == 8) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVB_ZLOAD or not (not x.type.is_signed() or x.type.size() > 1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let mutable x = v_0
        if x.op != OP_S390_XMOVH_ZLOAD or not (not x.type.is_signed() or x.type.size() > 2) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        if x.op != OP_S390_XMOVW_ZLOAD {
            break
        }
        let o = aux_int_to_int32(x.aux_int)
        let s = aux_to_sym(x.aux)
        let mem = x.args[1]
        let p = x.args[0]
        if not (x.uses == 1 and clobber(x)) {
            break
        }
        b = x.block
        let mutable v0 = b.new_value0(x.pos, OP_S390_XMOV_WLOAD, t)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(o)
        v0.aux = sym_to_aux(s)
        v0.add_arg2(p, mem)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_ARG {
            break
        }
        let mutable t = x.type
        if not (t.is_signed() and t.size() <= 4) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_wstore cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWstore
function rewrite_value_s390_x_op_s390_xmov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_S390_XMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_S390_XMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is20_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not (is16_bit(c) and is_u12_bit(off as int64) and ptr.op != OP_SB) {
            break
        }
        v.reset(OP_S390_XMOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int32, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let mutable t = v_0.type
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or (t.is_ptr() and t.elem().alignment() % 4 == 0 and (off1 + off2) % 4 == 0))) {
            break
        }
        v.reset(OP_S390_XMOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w1 = v_1
        let x = v_2
        if x.op != OP_S390_XMOV_WSTORE or aux_int_to_int32(x.aux_int) != i - 4 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[2]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        if not (p.op != OP_SB and x.uses == 1 and is20_bit((i as int64) - 4) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTM2)
        v.aux_int = int32_to_aux_int(i - 4)
        v.aux = sym_to_aux(s)
        v.add_arg4(p, w0, w1, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w2 = v_1
        let x = v_2
        if x.op != OP_S390_XSTM2 or aux_int_to_int32(x.aux_int) != i - 8 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[3]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        let w1 = x.args[2]
        if not (x.uses == 1 and is20_bit((i as int64) - 8) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTM3)
        v.aux_int = int32_to_aux_int(i - 8)
        v.aux = sym_to_aux(s)
        v.add_arg5(p, w0, w1, w2, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w3 = v_1
        let x = v_2
        if x.op != OP_S390_XSTM3 or aux_int_to_int32(x.aux_int) != i - 12 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[4]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        let w1 = x.args[2]
        let w2 = x.args[3]
        if not (x.uses == 1 and is20_bit((i as int64) - 12) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTM4)
        v.aux_int = int32_to_aux_int(i - 12)
        v.aux = sym_to_aux(s)
        v.add_arg6(p, w0, w1, w2, w3, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let r = v_1
        if r.op != OP_S390_XMOVWBR {
            break
        }
        let x = r.args[0]
        let mem = v_2
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_S390_XMOVWB_RSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_wstoreconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWstoreconst
function rewrite_value_s390_x_op_s390_xmov_wstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is_u12_bit(sc.off64() + (off as int64)) {
            break
        }
        v.reset(OP_S390_XMOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_S390_XMOV_DADDR {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (ptr.op != OP_SB and can_merge_sym(sym1, sym2) and sc.can_add32(off)) {
            break
        }
        v.reset(OP_S390_XMOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmov_wstoreidx cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMOVWstoreidx
function rewrite_value_s390_x_op_s390_xmov_wstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let idx = v_1
        let r = v_2
        if r.op != OP_S390_XMOVWBR {
            break
        }
        let x = r.args[0]
        let mem = v_3
        if not (r.uses == 1) {
            break
        }
        v.reset(OP_S390_XMOVWB_RSTOREIDX)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg4(ptr, idx, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmulld cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMULLD
function rewrite_value_s390_x_op_s390_xmulld(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XMULL_DCONST)
                v.aux_int = int32_to_aux_int(c as int32)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XMULL_DLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmull_dconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMULLDconst
function rewrite_value_s390_x_op_s390_xmull_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not is_power_of_two(c & (c - 1)) {
            break
        }
        v.reset(OP_S390_XADD)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSL_DCONST, t)
        v0.aux_int = uint8_to_aux_int(log32(c & (c - 1)) as uint8)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSL_DCONST, t)
        v1.aux_int = uint8_to_aux_int(log32(c & ~(c - 1)) as uint8)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not is_power_of_two(c + (c & ~(c - 1))) {
            break
        }
        v.reset(OP_S390_XSUB)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSL_DCONST, t)
        v0.aux_int = uint8_to_aux_int(log32(c + (c & ~(c - 1))) as uint8)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSL_DCONST, t)
        v1.aux_int = uint8_to_aux_int(log32(c & ~(c - 1)) as uint8)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not is_power_of_two(-c + (-c & ~(-c - 1))) {
            break
        }
        v.reset(OP_S390_XSUB)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSL_DCONST, t)
        v0.aux_int = uint8_to_aux_int(log32(-c & ~(-c - 1)) as uint8)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSL_DCONST, t)
        v1.aux_int = uint8_to_aux_int(log32(-c + (-c & ~(-c - 1))) as uint8)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c as int64) * d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmull_dload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMULLDload
function rewrite_value_s390_x_op_s390_xmull_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        let ptr1 = v_1
        if v_2.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_2.aux_int) != off or aux_to_sym(v_2.aux) != sym {
            break
        }
        let y = v_2.args[1]
        let ptr2 = v_2.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XMULLD)
        let mutable v0 = b.new_value0(v_2.pos, OP_S390_XLGDR, t)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XMULL_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XMULL_DLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmullw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMULLW
function rewrite_value_s390_x_op_s390_xmullw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XMULL_WCONST)
                v.aux_int = int32_to_aux_int(c as int32)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_WLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XMULL_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOVW_ZLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XMULL_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmull_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMULLWconst
function rewrite_value_s390_x_op_s390_xmull_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not is_power_of_two(c & (c - 1)) {
            break
        }
        v.reset(OP_S390_XADDW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSL_WCONST, t)
        v0.aux_int = uint8_to_aux_int(log32(c & (c - 1)) as uint8)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSL_WCONST, t)
        v1.aux_int = uint8_to_aux_int(log32(c & ~(c - 1)) as uint8)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not is_power_of_two(c + (c & ~(c - 1))) {
            break
        }
        v.reset(OP_S390_XSUBW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSL_WCONST, t)
        v0.aux_int = uint8_to_aux_int(log32(c + (c & ~(c - 1))) as uint8)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSL_WCONST, t)
        v1.aux_int = uint8_to_aux_int(log32(c & ~(c - 1)) as uint8)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not is_power_of_two(-c + (-c & ~(-c - 1))) {
            break
        }
        v.reset(OP_S390_XSUBW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSL_WCONST, t)
        v0.aux_int = uint8_to_aux_int(log32(-c & ~(-c - 1)) as uint8)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSL_WCONST, t)
        v1.aux_int = uint8_to_aux_int(log32(-c + (-c & ~(-c - 1))) as uint8)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c * (d as int32)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xmull_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XMULLWload
function rewrite_value_s390_x_op_s390_xmull_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XMULL_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XMULL_WLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xneg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XNEG
function rewrite_value_s390_x_op_s390_xneg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(-c)
        return true
    }
    loop {
        if v_0.op != OP_S390_XNEG {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XAD_DCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XNEG {
            break
        }
        let x = v_0_0.args[0]
        if not (c != -(1 << 31)) {
            break
        }
        v.reset(OP_S390_XAD_DCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xnegw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XNEGW
function rewrite_value_s390_x_op_s390_xnegw(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((-c) as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xnot cmd/compile/internal/ssa.rewriteValueS390X_OpS390XNOT
function rewrite_value_s390_x_op_s390_xnot(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XXOR)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(-1)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_xnotw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XNOTW
function rewrite_value_s390_x_op_s390_xnotw(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XXOR_WCONST)
        v.aux_int = int32_to_aux_int(-1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_xor cmd/compile/internal/ssa.rewriteValueS390X_OpS390XOR
function rewrite_value_s390_x_op_s390_xor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_u32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XO_RCONST)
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
                if v_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0.aux_int) != -1 << 63 or v_1.op != OP_S390_XLGDR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1.type
                let x = v_1.args[0]
                v.reset(OP_S390_XLGDR)
                v.type = t
                let mutable v0 = b.new_value0(v.pos, OP_S390_XLNDFR, x.type)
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
                if v_0.op != OP_S390_XRISBGZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let r = aux_to_s390x_rotate_params(v_0.aux)
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XLGDR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0_0.args[0]
                if v_1.op != OP_S390_XLGDR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_S390_XLPDFR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let t = v_1_0.type
                let y = v_1_0.args[0]
                if not (r == s390x::new_rotate_params(0, 0, 0)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XLGDR)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XCPSDR, t)
                v0.add_arg2(y, x)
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
                if v_0.op != OP_S390_XRISBGZ {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let r = aux_to_s390x_rotate_params(v_0.aux)
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XLGDR {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0_0.args[0]
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not (c >= 0 and r == s390x::new_rotate_params(0, 0, 0)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XLGDR)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XCPSDR, x.type)
                let mutable v1 = b.new_value0(v.pos, OP_S390_XFMOV_DCONST, x.type)
                v1.aux_int = float64_to_aux_int(math::float64frombits(c as uint64))
                v0.add_arg2(v1, x)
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
                if v_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XMOV_DCONST)
                v.aux_int = int64_to_aux_int(c | d)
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
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XO_RLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xorw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XORW
function rewrite_value_s390_x_op_s390_xorw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XOR_WCONST)
                v.aux_int = int32_to_aux_int(c as int32)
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
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_WLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XOR_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOVW_ZLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XOR_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xor_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XORWconst
function rewrite_value_s390_x_op_s390_xor_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c as int32 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if not (c as int32 == -1) {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c as int64) | d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xor_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XORWload
function rewrite_value_s390_x_op_s390_xor_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XOR_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XOR_WLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xo_rconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XORconst
function rewrite_value_s390_x_op_s390_xo_rconst(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c | d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xo_rload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XORload
function rewrite_value_s390_x_op_s390_xo_rload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        let ptr1 = v_1
        if v_2.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_2.aux_int) != off or aux_to_sym(v_2.aux) != sym {
            break
        }
        let y = v_2.args[1]
        let ptr2 = v_2.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XOR)
        let mutable v0 = b.new_value0(v_2.pos, OP_S390_XLGDR, t)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XO_RLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XO_RLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xrisbgz cmd/compile/internal/ssa.rewriteValueS390X_OpS390XRISBGZ
function rewrite_value_s390_x_op_s390_xrisbgz(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XMOVW_ZREG {
            break
        }
        let x = v_0.args[0]
        if not (r.in_merge(0xffffffff) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(*r.in_merge(0xffffffff))
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XMOVH_ZREG {
            break
        }
        let x = v_0.args[0]
        if not (r.in_merge(0x0000ffff) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(*r.in_merge(0x0000ffff))
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XMOVB_ZREG {
            break
        }
        let x = v_0.args[0]
        if not (r.in_merge(0x000000ff) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(*r.in_merge(0x000000ff))
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XSL_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        let x = v_0.args[0]
        if not (r.in_merge(~(0 as uint64) << c) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux((*r.in_merge(~(0 as uint64) << c)).rotate_left(c))
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XSR_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        let x = v_0.args[0]
        if not (r.in_merge(~(0 as uint64) >> c) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux((*r.in_merge(~(0 as uint64) >> c)).rotate_left(-c))
        v.add_arg(x)
        return true
    }
    loop {
        let z = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let y = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (z.in_merge(y.out_mask()) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux((*z.in_merge(y.out_mask())).rotate_left(y.amount))
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        let x = v_0
        if not (r.end == 63 and r.start == -r.amount & 63) {
            break
        }
        v.reset(OP_S390_XSR_DCONST)
        v.aux_int = uint8_to_aux_int(-r.amount & 63)
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        let x = v_0
        if not (r.start == 0 and r.end == 63 - r.amount) {
            break
        }
        v.reset(OP_S390_XSL_DCONST)
        v.aux_int = uint8_to_aux_int(r.amount)
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XSRA_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        let x = v_0.args[0]
        if not (r.start == r.end and (r.start + r.amount) & 63 <= c) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(s390x::new_rotate_params(r.start, r.start, -r.start & 63))
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        let x = v_0
        if not (r == s390x::new_rotate_params(56, 63, 0)) {
            break
        }
        v.reset(OP_S390_XMOVB_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        let x = v_0
        if not (r == s390x::new_rotate_params(48, 63, 0)) {
            break
        }
        v.reset(OP_S390_XMOVH_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        let x = v_0
        if not (r == s390x::new_rotate_params(32, 63, 0)) {
            break
        }
        v.reset(OP_S390_XMOVW_ZREG)
        v.add_arg(x)
        return true
    }
    loop {
        let r = aux_to_s390x_rotate_params(v.aux)
        if v_0.op != OP_S390_XLGDR {
            break
        }
        let t = v_0.type
        let x = v_0.args[0]
        if not (r == s390x::new_rotate_params(1, 63, 0)) {
            break
        }
        v.reset(OP_S390_XLGDR)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_S390_XLPDFR, x.type)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xrll cmd/compile/internal/ssa.rewriteValueS390X_OpS390XRLL
function rewrite_value_s390_x_op_s390_xrll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XRL_LCONST)
        v.aux_int = uint8_to_aux_int((c & 31) as uint8)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xrllg cmd/compile/internal/ssa.rewriteValueS390X_OpS390XRLLG
function rewrite_value_s390_x_op_s390_xrllg(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(s390x::new_rotate_params(0, 63, (c & 63) as uint8))
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsld cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSLD
function rewrite_value_s390_x_op_s390_xsld(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XSL_DCONST)
        v.aux_int = uint8_to_aux_int((c & 63) as uint8)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_1.aux)
        let y = v_1.args[0]
        if not (r.amount == 0 and r.out_mask() & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND {
            break
        }
        _ = v_1.args[1]
        let mutable v_1_0 = v_1.args[0]
        let mutable v_1_1 = v_1.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_1_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                let y = v_1_1
                v.reset(OP_S390_XSLD)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int((c & 63) as int32)
                v0.add_arg(y)
                v.add_arg2(x, v0)
                return true
                (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (c & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLD)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsl_dconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSLDconst
function rewrite_value_s390_x_op_s390_xsl_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_S390_XSR_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(s390x::new_rotate_params(max(0, (c - d) as int8) as uint8, 63 - d, (((d - c) as int8) & 63) as uint8))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (s390x::new_rotate_params(0, 63 - c, c).in_merge(r.out_mask()) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux((*s390x::new_rotate_params(0, 63 - c, c).in_merge(r.out_mask())).rotate_left(r.amount))
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xslw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSLW
function rewrite_value_s390_x_op_s390_xslw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 32 == 0) {
            break
        }
        v.reset(OP_S390_XSL_WCONST)
        v.aux_int = uint8_to_aux_int((c & 31) as uint8)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 32 != 0) {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_1.aux)
        let y = v_1.args[0]
        if not (r.amount == 0 and r.out_mask() & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND {
            break
        }
        _ = v_1.args[1]
        let mutable v_1_0 = v_1.args[0]
        let mutable v_1_1 = v_1.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_1_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                let y = v_1_1
                v.reset(OP_S390_XSLW)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int((c & 63) as int32)
                v0.add_arg(y)
                v.add_arg2(x, v0)
                return true
                (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (c & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSLW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsl_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSLWconst
function rewrite_value_s390_x_op_s390_xsl_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsrad cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRAD
function rewrite_value_s390_x_op_s390_xsrad(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XSRA_DCONST)
        v.aux_int = uint8_to_aux_int((c & 63) as uint8)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_1.aux)
        let y = v_1.args[0]
        if not (r.amount == 0 and r.out_mask() & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND {
            break
        }
        _ = v_1.args[1]
        let mutable v_1_0 = v_1.args[0]
        let mutable v_1_1 = v_1.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_1_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                let y = v_1_1
                v.reset(OP_S390_XSRAD)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int((c & 63) as int32)
                v0.add_arg(y)
                v.add_arg2(x, v0)
                return true
                (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (c & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAD)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsra_dconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRADconst
function rewrite_value_s390_x_op_s390_xsra_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(d >> (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsraw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRAW
function rewrite_value_s390_x_op_s390_xsraw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 32 == 0) {
            break
        }
        v.reset(OP_S390_XSRA_WCONST)
        v.aux_int = uint8_to_aux_int((c & 31) as uint8)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 32 != 0) {
            break
        }
        v.reset(OP_S390_XSRA_WCONST)
        v.aux_int = uint8_to_aux_int(31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_1.aux)
        let y = v_1.args[0]
        if not (r.amount == 0 and r.out_mask() & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND {
            break
        }
        _ = v_1.args[1]
        let mutable v_1_0 = v_1.args[0]
        let mutable v_1_1 = v_1.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_1_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                let y = v_1_1
                v.reset(OP_S390_XSRAW)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int((c & 63) as int32)
                v0.add_arg(y)
                v.add_arg2(x, v0)
                return true
                (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (c & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRAW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsra_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRAWconst
function rewrite_value_s390_x_op_s390_xsra_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((d as int32 as int64) >> (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsrd cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRD
function rewrite_value_s390_x_op_s390_xsrd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XSR_DCONST)
        v.aux_int = uint8_to_aux_int((c & 63) as uint8)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_1.aux)
        let y = v_1.args[0]
        if not (r.amount == 0 and r.out_mask() & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND {
            break
        }
        _ = v_1.args[1]
        let mutable v_1_0 = v_1.args[0]
        let mutable v_1_1 = v_1.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_1_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                let y = v_1_1
                v.reset(OP_S390_XSRD)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int((c & 63) as int32)
                v0.add_arg(y)
                v.add_arg2(x, v0)
                return true
                (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (c & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRD)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsr_dconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRDconst
function rewrite_value_s390_x_op_s390_xsr_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_S390_XSL_DCONST {
            break
        }
        let c = aux_int_to_uint8(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux(s390x::new_rotate_params(d, min(63, (63 - c + d) as int8) as uint8, (((c - d) as int8) & 63) as uint8))
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_uint8(v.aux_int)
        if v_0.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_0.aux)
        let x = v_0.args[0]
        if not (s390x::new_rotate_params(c, 63, -c & 63).in_merge(r.out_mask()) != nil) {
            break
        }
        v.reset(OP_S390_XRISBGZ)
        v.aux = s390x_rotate_params_to_aux((*s390x::new_rotate_params(c, 63, -c & 63).in_merge(r.out_mask())).rotate_left(r.amount))
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsrw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRW
function rewrite_value_s390_x_op_s390_xsrw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 32 == 0) {
            break
        }
        v.reset(OP_S390_XSR_WCONST)
        v.aux_int = uint8_to_aux_int((c & 31) as uint8)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c & 32 != 0) {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XRISBGZ {
            break
        }
        let r = aux_to_s390x_rotate_params(v_1.aux)
        let y = v_1.args[0]
        if not (r.amount == 0 and r.out_mask() & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND {
            break
        }
        _ = v_1.args[1]
        let mutable v_1_0 = v_1.args[0]
        let mutable v_1_1 = v_1.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_1_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
                    continue
                }
                let c = aux_int_to_int64(v_1_0.aux_int)
                let y = v_1_1
                v.reset(OP_S390_XSRW)
                let mutable v0 = b.new_value0(v.pos, OP_S390_XAND_WCONST, typ.u_int32)
                v0.aux_int = int32_to_aux_int((c & 63) as int32)
                v0.add_arg(y)
                v.add_arg2(x, v0)
                return true
                (i0, v_1_0, v_1_1) = (i0 + 1, v_1_1, v_1_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XAND_WCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (c & 63 == 63) {
            break
        }
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_WREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_HREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_BREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVW_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVH_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOVB_ZREG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XSRW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsr_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSRWconst
function rewrite_value_s390_x_op_s390_xsr_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_uint8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xstm2 cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSTM2
function rewrite_value_s390_x_op_s390_xstm2(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w2 = v_1
        let w3 = v_2
        let x = v_3
        if x.op != OP_S390_XSTM2 or aux_int_to_int32(x.aux_int) != i - 8 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[3]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        let w1 = x.args[2]
        if not (x.uses == 1 and is20_bit((i as int64) - 8) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTM4)
        v.aux_int = int32_to_aux_int(i - 8)
        v.aux = sym_to_aux(s)
        v.add_arg6(p, w0, w1, w2, w3, mem)
        return true
    }
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        if v_1.op != OP_S390_XSR_DCONST or aux_int_to_uint8(v_1.aux_int) != 32 {
            break
        }
        let x = v_1.args[0]
        if x != v_2 {
            break
        }
        let mem = v_3
        v.reset(OP_S390_XMOV_DSTORE)
        v.aux_int = int32_to_aux_int(i)
        v.aux = sym_to_aux(s)
        v.add_arg3(p, x, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xstmg2 cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSTMG2
function rewrite_value_s390_x_op_s390_xstmg2(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let i = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let p = v_0
        let w2 = v_1
        let w3 = v_2
        let x = v_3
        if x.op != OP_S390_XSTMG2 or aux_int_to_int32(x.aux_int) != i - 16 or aux_to_sym(x.aux) != s {
            break
        }
        let mem = x.args[3]
        if p != x.args[0] {
            break
        }
        let w0 = x.args[1]
        let w1 = x.args[2]
        if not (x.uses == 1 and is20_bit((i as int64) - 16) and set_pos(v, x.pos) and clobber(x)) {
            break
        }
        v.reset(OP_S390_XSTMG4)
        v.aux_int = int32_to_aux_int(i - 16)
        v.aux = sym_to_aux(s)
        v.add_arg6(p, w0, w1, w2, w3, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsub cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUB
function rewrite_value_s390_x_op_s390_xsub(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is32_bit(c) {
            break
        }
        v.reset(OP_S390_XSU_BCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        if not is32_bit(c) {
            break
        }
        v.reset(OP_S390_XNEG)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSU_BCONST, v.type)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XNEG {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XADD)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let g = v_1
        if g.op != OP_S390_XMOV_DLOAD {
            break
        }
        let off = aux_int_to_int32(g.aux_int)
        let sym = aux_to_sym(g.aux)
        let mem = g.args[1]
        let ptr = g.args[0]
        if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
            break
        }
        v.reset(OP_S390_XSU_BLOAD)
        v.type = t
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsube cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUBE
function rewrite_value_s390_x_op_s390_xsube(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_S390_X_FLAG_GT {
            break
        }
        v.reset(OP_S390_XSUBC)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_S390_X_FLAG_OV {
            break
        }
        v.reset(OP_S390_XSUBC)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        let y = v_1
        if v_2.op != OP_SELECT1 {
            break
        }
        let v_2_0 = v_2.args[0]
        if v_2_0.op != OP_S390_XSUBC {
            break
        }
        _ = v_2_0.args[1]
        let v_2_0_0 = v_2_0.args[0]
        if v_2_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_2_0_0.aux_int) != 0 {
            break
        }
        let v_2_0_1 = v_2_0.args[1]
        if v_2_0_1.op != OP_S390_XNEG {
            break
        }
        let v_2_0_1_0 = v_2_0_1.args[0]
        if v_2_0_1_0.op != OP_SELECT0 {
            break
        }
        let v_2_0_1_0_0 = v_2_0_1_0.args[0]
        if v_2_0_1_0_0.op != OP_S390_XSUBE {
            break
        }
        let c = v_2_0_1_0_0.args[2]
        let v_2_0_1_0_0_0 = v_2_0_1_0_0.args[0]
        if v_2_0_1_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_2_0_1_0_0_0.aux_int) != 0 {
            break
        }
        let v_2_0_1_0_0_1 = v_2_0_1_0_0.args[1]
        if v_2_0_1_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_2_0_1_0_0_1.aux_int) != 0 {
            break
        }
        v.reset(OP_S390_XSUBE)
        v.add_arg3(x, y, c)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsubw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUBW
function rewrite_value_s390_x_op_s390_xsubw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_S390_XSUB_WCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        v.reset(OP_S390_XNEGW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSUB_WCONST, v.type)
        v0.aux_int = int32_to_aux_int(c as int32)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_S390_XNEGW {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_S390_XADDW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let g = v_1
        if g.op != OP_S390_XMOV_WLOAD {
            break
        }
        let off = aux_int_to_int32(g.aux_int)
        let sym = aux_to_sym(g.aux)
        let mem = g.args[1]
        let ptr = g.args[0]
        if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
            break
        }
        v.reset(OP_S390_XSUB_WLOAD)
        v.type = t
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let g = v_1
        if g.op != OP_S390_XMOVW_ZLOAD {
            break
        }
        let off = aux_int_to_int32(g.aux_int)
        let sym = aux_to_sym(g.aux)
        let mem = g.args[1]
        let ptr = g.args[0]
        if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
            break
        }
        v.reset(OP_S390_XSUB_WLOAD)
        v.type = t
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsub_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUBWconst
function rewrite_value_s390_x_op_s390_xsub_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c as int32 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        v.reset(OP_S390_XADD_WCONST)
        v.aux_int = int32_to_aux_int(-(c as int32))
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_xsub_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUBWload
function rewrite_value_s390_x_op_s390_xsub_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XSUB_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XSUB_WLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsu_bconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUBconst
function rewrite_value_s390_x_op_s390_xsu_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c != -(1 << 31)) {
            break
        }
        v.reset(OP_S390_XAD_DCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(d - (c as int64))
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XSU_BCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(-(c as int64) - (d as int64)) {
            break
        }
        v.reset(OP_S390_XAD_DCONST)
        v.aux_int = int32_to_aux_int(-c - d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xsu_bload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSUBload
function rewrite_value_s390_x_op_s390_xsu_bload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        let ptr1 = v_1
        if v_2.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_2.aux_int) != off or aux_to_sym(v_2.aux) != sym {
            break
        }
        let y = v_2.args[1]
        let ptr2 = v_2.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XSUB)
        let mutable v0 = b.new_value0(v_2.pos, OP_S390_XLGDR, t)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XSU_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XSU_BLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_x_sum_bytes2 cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSumBytes2
function rewrite_value_s390_x_op_s390_x_sum_bytes2(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_XADDW)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSR_WCONST, typ.u_int8)
        v0.aux_int = uint8_to_aux_int(8)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_x_sum_bytes4 cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSumBytes4
function rewrite_value_s390_x_op_s390_x_sum_bytes4(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_X_SUM_BYTES2)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XADDW, typ.u_int16)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSR_WCONST, typ.u_int16)
        v1.aux_int = uint8_to_aux_int(16)
        v1.add_arg(x)
        v0.add_arg2(v1, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_x_sum_bytes8 cmd/compile/internal/ssa.rewriteValueS390X_OpS390XSumBytes8
function rewrite_value_s390_x_op_s390_x_sum_bytes8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_S390_X_SUM_BYTES4)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XADDW, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSR_DCONST, typ.u_int32)
        v1.aux_int = uint8_to_aux_int(32)
        v1.add_arg(x)
        v0.add_arg2(v1, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_s390_xxor cmd/compile/internal/ssa.rewriteValueS390X_OpS390XXOR
function rewrite_value_s390_x_op_s390_xxor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is_u32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XXO_RCONST)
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
                if v_0.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XMOV_DCONST)
                v.aux_int = int64_to_aux_int(c ^ d)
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
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XXO_RLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xxorw cmd/compile/internal/ssa.rewriteValueS390X_OpS390XXORW
function rewrite_value_s390_x_op_s390_xxorw(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_S390_XMOV_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_S390_XXOR_WCONST)
                v.aux_int = int32_to_aux_int(c as int32)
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
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOV_WLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XXOR_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let t = v.type
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let g = v_1
                if g.op != OP_S390_XMOVW_ZLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(g.aux_int)
                let sym = aux_to_sym(g.aux)
                let mem = g.args[1]
                let ptr = g.args[0]
                if not (ptr.op != OP_SB and is20_bit(off as int64) and can_merge_load_clobber(v, g, x) and clobber(g)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_S390_XXOR_WLOAD)
                v.type = t
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(x, ptr, mem)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xxor_wconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XXORWconst
function rewrite_value_s390_x_op_s390_xxor_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c as int32 == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int((c as int64) ^ d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xxor_wload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XXORWload
function rewrite_value_s390_x_op_s390_xxor_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XXOR_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XXOR_WLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xxo_rconst cmd/compile/internal/ssa.rewriteValueS390X_OpS390XXORconst
function rewrite_value_s390_x_op_s390_xxo_rconst(mutable v: &Value) -> boolean {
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
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c ^ d)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_s390_xxo_rload cmd/compile/internal/ssa.rewriteValueS390X_OpS390XXORload
function rewrite_value_s390_x_op_s390_xxo_rload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        let ptr1 = v_1
        if v_2.op != OP_S390_XFMOV_DSTORE or aux_int_to_int32(v_2.aux_int) != off or aux_to_sym(v_2.aux) != sym {
            break
        }
        let y = v_2.args[1]
        let ptr2 = v_2.args[0]
        if not is_same_ptr(ptr1, ptr2) {
            break
        }
        v.reset(OP_S390_XXOR)
        let mutable v0 = b.new_value0(v_2.pos, OP_S390_XLGDR, t)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XAD_DCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((off1 as int64) + (off2 as int64))) {
            break
        }
        v.reset(OP_S390_XXO_RLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let o1 = aux_int_to_int32(v.aux_int)
        let s1 = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP_S390_XMOV_DADDR {
            break
        }
        let o2 = aux_int_to_int32(v_1.aux_int)
        let s2 = aux_to_sym(v_1.aux)
        let ptr = v_1.args[0]
        let mem = v_2
        if not (ptr.op != OP_SB and is20_bit((o1 as int64) + (o2 as int64)) and can_merge_sym(s1, s2)) {
            break
        }
        v.reset(OP_S390_XXO_RLOAD)
        v.aux_int = int32_to_aux_int(o1 + o2)
        v.aux = sym_to_aux(merge_sym(s1, s2))
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_select0 cmd/compile/internal/ssa.rewriteValueS390X_OpSelect0
function rewrite_value_s390_x_op_select0(mutable v: &Value) -> boolean {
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
        v.reset(OP_SELECT0)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_S390_XADDE, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XADD_CCONST, types::new_tuple(typ.u_int64, types::type_flags))
        v2.aux_int = int16_to_aux_int(-1)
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
        let mutable v0 = b.new_value0(v.pos, OP_S390_XSUBE, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v1 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v2 = b.new_value0(v.pos, OP_S390_XSUBC, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v3 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(0)
        v2.add_arg2(v3, c)
        v1.add_arg(v2)
        v0.add_arg3(x, y, v1)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_S390_X_ADD_TUPLE_FIRST32 {
            break
        }
        let tuple = v_0.args[1]
        let val = v_0.args[0]
        v.reset(OP_S390_XADDW)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT0, t)
        v0.add_arg(tuple)
        v.add_arg2(val, v0)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_S390_X_ADD_TUPLE_FIRST64 {
            break
        }
        let tuple = v_0.args[1]
        let val = v_0.args[0]
        v.reset(OP_S390_XADD)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT0, t)
        v0.add_arg(tuple)
        v.add_arg2(val, v0)
        return true
    }
    loop {
        if v_0.op != OP_S390_XADD_CCONST {
            break
        }
        let d = aux_int_to_int16(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_0.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c + (d as int64))
        return true
    }
    loop {
        if v_0.op != OP_S390_XSUBC {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0_1.aux_int)
        v.reset(OP_S390_XMOV_DCONST)
        v.aux_int = int64_to_aux_int(c - d)
        return true
    }
    loop {
        if v_0.op != OP_S390_XFADD {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_S390_XFMUL {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let z = v_0_0.args[1]
                let y = v_0_0.args[0]
                let mutable x = v_0_1
                if not x.block.func.use_fma(v) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_S390_XFMADD)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_S390_XFSUB {
            break
        }
        let mutable x = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XFMUL {
            break
        }
        let z = v_0_0.args[1]
        let y = v_0_0.args[0]
        if not x.block.func.use_fma(v) {
            break
        }
        v.reset(OP_S390_XFMSUB)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_S390_XFADDS {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0_0.op != OP_S390_XFMULS {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                let z = v_0_0.args[1]
                let y = v_0_0.args[0]
                let mutable x = v_0_1
                if not x.block.func.use_fma(v) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP_S390_XFMADDS)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        if v_0.op != OP_S390_XFSUBS {
            break
        }
        let mutable x = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XFMULS {
            break
        }
        let z = v_0_0.args[1]
        let y = v_0_0.args[0]
        if not x.block.func.use_fma(v) {
            break
        }
        v.reset(OP_S390_XFMSUBS)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_select1 cmd/compile/internal/ssa.rewriteValueS390X_OpSelect1
function rewrite_value_s390_x_op_select1(mutable v: &Value) -> boolean {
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
        v.reset(OP_SELECT0)
        v.type = typ.u_int64
        let mutable v0 = b.new_value0(v.pos, OP_S390_XADDE, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v1 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        let mutable v2 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v3 = b.new_value0(v.pos, OP_S390_XADDE, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v4 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v5 = b.new_value0(v.pos, OP_S390_XADD_CCONST, types::new_tuple(typ.u_int64, types::type_flags))
        v5.aux_int = int16_to_aux_int(-1)
        v5.add_arg(c)
        v4.add_arg(v5)
        v3.add_arg3(x, y, v4)
        v2.add_arg(v3)
        v0.add_arg3(v1, v1, v2)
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
        v.reset(OP_S390_XNEG)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT0, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_S390_XSUBE, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v2 = b.new_value0(v.pos, OP_S390_XMOV_DCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v4 = b.new_value0(v.pos, OP_S390_XSUBE, types::new_tuple(typ.u_int64, types::type_flags))
        let mutable v5 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v6 = b.new_value0(v.pos, OP_S390_XSUBC, types::new_tuple(typ.u_int64, types::type_flags))
        v6.add_arg2(v2, c)
        v5.add_arg(v6)
        v4.add_arg3(x, y, v5)
        v3.add_arg(v4)
        v1.add_arg3(v2, v2, v3)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_S390_X_ADD_TUPLE_FIRST32 {
            break
        }
        let tuple = v_0.args[1]
        v.reset(OP_SELECT1)
        v.add_arg(tuple)
        return true
    }
    loop {
        if v_0.op != OP_S390_X_ADD_TUPLE_FIRST64 {
            break
        }
        let tuple = v_0.args[1]
        v.reset(OP_SELECT1)
        v.add_arg(tuple)
        return true
    }
    loop {
        if v_0.op != OP_S390_XADD_CCONST {
            break
        }
        let d = aux_int_to_int16(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_0.aux_int)
        if not ((c + (d as int64)) as uint64 >= c as uint64 and c + (d as int64) == 0) {
            break
        }
        v.reset(OP_S390_X_FLAG_EQ)
        return true
    }
    loop {
        if v_0.op != OP_S390_XADD_CCONST {
            break
        }
        let d = aux_int_to_int16(v_0.aux_int)
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_0.aux_int)
        if not ((c + (d as int64)) as uint64 >= c as uint64 and c + (d as int64) != 0) {
            break
        }
        v.reset(OP_S390_X_FLAG_LT)
        return true
    }
    loop {
        if v_0.op != OP_S390_XSUBC {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0_1.aux_int)
        if not (d as uint64 <= c as uint64 and c - d == 0) {
            break
        }
        v.reset(OP_S390_X_FLAG_GT)
        return true
    }
    loop {
        if v_0.op != OP_S390_XSUBC {
            break
        }
        _ = v_0.args[1]
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_S390_XMOV_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0_0.aux_int)
        let v_0_1 = v_0.args[1]
        if v_0_1.op != OP_S390_XMOV_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0_1.aux_int)
        if not (d as uint64 <= c as uint64 and c - d != 0) {
            break
        }
        v.reset(OP_S390_X_FLAG_OV)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_slicemask cmd/compile/internal/ssa.rewriteValueS390X_OpSlicemask
function rewrite_value_s390_x_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_S390_XSRA_DCONST)
        v.aux_int = uint8_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XNEG, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_store cmd/compile/internal/ssa.rewriteValueS390X_OpStore
function rewrite_value_s390_x_op_store(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XFMOV_DSTORE)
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
        v.reset(OP_S390_XFMOV_SSTORE)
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
        v.reset(OP_S390_XMOV_DSTORE)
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
        v.reset(OP_S390_XMOV_WSTORE)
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
        v.reset(OP_S390_XMOV_HSTORE)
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
        v.reset(OP_S390_XMOV_BSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_s390_x_op_sub32_f cmd/compile/internal/ssa.rewriteValueS390X_OpSub32F
function rewrite_value_s390_x_op_sub32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XFSUBS, types::new_tuple(typ.float32, types::type_flags))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_sub64_f cmd/compile/internal/ssa.rewriteValueS390X_OpSub64F
function rewrite_value_s390_x_op_sub64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_SELECT0)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XFSUB, types::new_tuple(typ.float64, types::type_flags))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_trunc cmd/compile/internal/ssa.rewriteValueS390X_OpTrunc
function rewrite_value_s390_x_op_trunc(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_S390_XFIDBR)
        v.aux_int = int8_to_aux_int(5)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_s390_x_op_zero cmd/compile/internal/ssa.rewriteValueS390X_OpZero
function rewrite_value_s390_x_op_zero(mutable v: &Value) -> boolean {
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
        v.reset(OP_S390_XMOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(0)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 2 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_HSTORECONST)
        v.aux_int = val_and_off_to_aux_int(0)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 4 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(0)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_DSTORECONST)
        v.aux_int = val_and_off_to_aux_int(0)
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 2))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_HSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(0)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP_S390_XMOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_WSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(0)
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
        v.reset(OP_S390_XMOV_HSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_WSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(0)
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
        v.reset(OP_S390_XMOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 3))
        let mutable v0 = b.new_value0(v.pos, OP_S390_XMOV_WSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(0)
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        if not (s > 0 and s <= 1024) {
            break
        }
        v.reset(OP_S390_XCLEAR)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(s as int32, 0))
        v.add_arg2(destptr, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        if not (s > 1024) {
            break
        }
        v.reset(OP_S390_X_LOWERED_ZERO)
        v.aux_int = int64_to_aux_int(s % 256)
        let mutable v0 = b.new_value0(v.pos, OP_S390_XAD_DCONST, destptr.type)
        v0.aux_int = int32_to_aux_int((s as int32) / 256 * 256)
        v0.add_arg(destptr)
        v.add_arg3(destptr, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_block_s390_x cmd/compile/internal/ssa.rewriteBlockS390X
function rewrite_block_s390_x(mutable b: &Block) -> boolean {
    let typ = &b.func.config.types
    when b.kind is {
        BLOCK_S390_XBRC => {
            while b.controls[0].op == OP_S390_XCMP {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPU {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPWU {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_UCONST {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW_UCONST {
                let x = b.controls[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, x)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMP {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control2(BLOCK_S390_XCGRJ, x, y)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control2(BLOCK_S390_XCRJ, x, y)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control2(BLOCK_S390_XCLGRJ, x, y)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPWU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control2(BLOCK_S390_XCLRJ, x, y)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as int8 as int32) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(y as int8)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as int8 as int32) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(y as int8)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_UCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as uint8 as int32) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLGIJ, x)
                b.aux_int = uint8_to_aux_int(y as uint8)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW_UCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as uint8 as int32) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(y as uint8)
                b.aux = s390x_cc_mask_to_aux(c & ~(s390x::UNORDERED as s390x::CCMask))
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 128 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::LESS {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(127)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 128 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::LESS {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(127)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != -129 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(-128)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != -129 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(-128)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS)
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != -129 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(-128)
                b.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != -129 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(-128)
                b.aux = s390x_cc_mask_to_aux(s390x::GREATER_OR_EQUAL)
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 128 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::GREATER_OR_EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(127)
                b.aux = s390x_cc_mask_to_aux(s390x::GREATER)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 128 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::GREATER_OR_EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(127)
                b.aux = s390x_cc_mask_to_aux(s390x::GREATER)
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 256 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::LESS {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(255)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 256 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::LESS {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLGIJ, x)
                b.aux_int = uint8_to_aux_int(255)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_EQUAL)
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 256 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::GREATER_OR_EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(255)
                b.aux = s390x_cc_mask_to_aux(s390x::GREATER)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int32(v_0.aux_int) != 256 {
                    break
                }
                let x = v_0.args[0]
                if aux_to_s390x_cc_mask(b.aux) != s390x::GREATER_OR_EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLGIJ, x)
                b.aux_int = uint8_to_aux_int(255)
                b.aux = s390x_cc_mask_to_aux(s390x::GREATER)
                return true
            }
            while b.controls[0].op == OP_S390_XCM_PCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as uint8 as int32 and (c == s390x::EQUAL or c == s390x::LESS_OR_GREATER)) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLGIJ, x)
                b.aux_int = uint8_to_aux_int(y as uint8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_WCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as uint8 as int32 and (c == s390x::EQUAL or c == s390x::LESS_OR_GREATER)) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(y as uint8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XCMP_UCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as int8 as int32 and (c == s390x::EQUAL or c == s390x::LESS_OR_GREATER)) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(y as int8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XCMPW_UCONST {
                let v_0 = b.controls[0]
                let y = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (y == y as int8 as int32 and (c == s390x::EQUAL or c == s390x::LESS_OR_GREATER)) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(y as int8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_X_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control(BLOCK_S390_XBRC, cmp)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_EQ {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_LT {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_GT {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_OV {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_EQ {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_LT {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_GT {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_X_FLAG_OV {
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::UNORDERED == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_S390_XCGIJ => {
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL != 0 and x as int64 == y as int64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS != 0 and x as int64 < y as int64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER != 0 and x as int64 > y as int64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL == 0 and x as int64 == y as int64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS == 0 and x as int64 < y as int64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER == 0 and x as int64 > y as int64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::CARRY)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_int8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::BORROW)
                return true
            }
        }
        BLOCK_S390_XCGRJ => {
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is8_bit(y) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, x)
                b.aux_int = int8_to_aux_int(y as int8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is8_bit(x) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCGIJ, y)
                b.aux_int = int8_to_aux_int(x as int8)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is8_bit(y) and is32_bit(y)) {
                    break
                }
                let mutable v0 = b.new_value0(x.pos, OP_S390_XCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(y as int32)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is8_bit(x) and is32_bit(x)) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_S390_XCM_PCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(x as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_S390_XCIJ => {
            while b.controls[0].op == OP_S390_XMOV_WREG {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(y)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOVW_ZREG {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(y)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL != 0 and x as int32 == y as int32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS != 0 and x as int32 < y as int32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER != 0 and x as int32 > y as int32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL == 0 and x as int32 == y as int32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS == 0 and x as int32 < y as int32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_int8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER == 0 and x as int32 > y as int32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_S390_XCLGIJ => {
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL != 0 and x as uint64 == y as uint64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS != 0 and x as uint64 < y as uint64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER != 0 and x as uint64 > y as uint64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL == 0 and x as uint64 == y as uint64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS == 0 and x as uint64 < y as uint64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER == 0 and x as uint64 > y as uint64) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            loop {
                if aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::GREATER_OR_EQUAL {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            loop {
                if aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_CARRY)
                return true
            }
            while b.controls[0].op == OP_SELECT0 {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XADDE {
                    break
                }
                let carry = v_0_0.args[2]
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_1 = v_0_0.args[1]
                if v_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, carry)
                b.aux = s390x_cc_mask_to_aux(s390x::CARRY)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::EQUAL {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 1 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::NO_BORROW)
                return true
            }
            while b.controls[0].op == OP_S390_XNEG {
                let v_0 = b.controls[0]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_SELECT0 {
                    break
                }
                let v_0_0_0 = v_0_0.args[0]
                if v_0_0_0.op != OP_S390_XSUBE {
                    break
                }
                let borrow = v_0_0_0.args[2]
                let v_0_0_0_0 = v_0_0_0.args[0]
                if v_0_0_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_0.aux_int) != 0 {
                    break
                }
                let v_0_0_0_1 = v_0_0_0.args[1]
                if v_0_0_0_1.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0_0_1.aux_int) != 0 or aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::GREATER {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, borrow)
                b.aux = s390x_cc_mask_to_aux(s390x::BORROW)
                return true
            }
        }
        BLOCK_S390_XCLGRJ => {
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is_u8_bit(y) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLGIJ, x)
                b.aux_int = uint8_to_aux_int(y as uint8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is_u8_bit(x) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLGIJ, y)
                b.aux_int = uint8_to_aux_int(x as uint8)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is_u8_bit(y) and is_u32_bit(y)) {
                    break
                }
                let mutable v0 = b.new_value0(x.pos, OP_S390_XCMP_UCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(y as int32)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is_u8_bit(x) and is_u32_bit(x)) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_S390_XCMP_UCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(x as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_S390_XCLIJ => {
            while b.controls[0].op == OP_S390_XLOCGR {
                let v_0 = b.controls[0]
                let d = aux_to_s390x_cc_mask(v_0.aux)
                let cmp = v_0.args[2]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_S390_XMOV_DCONST or aux_int_to_int64(v_0_0.aux_int) != 0 {
                    break
                }
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_S390_XMOV_DCONST {
                    break
                }
                let x = aux_int_to_int64(v_0_1.aux_int)
                if aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS_OR_GREATER or not (x as int32 != 0) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XBRC, cmp)
                b.aux = s390x_cc_mask_to_aux(d)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_WREG {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(y)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOVW_ZREG {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(y)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL != 0 and x as uint32 == y as uint32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS != 0 and x as uint32 < y as uint32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER != 0 and x as uint32 > y as uint32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::EQUAL == 0 and x as uint32 == y as uint32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::LESS == 0 and x as uint32 < y as uint32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = aux_int_to_uint8(b.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (c & s390x::GREATER == 0 and x as uint32 > y as uint32) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            loop {
                if aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::GREATER_OR_EQUAL {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            loop {
                if aux_int_to_uint8(b.aux_int) != 0 or aux_to_s390x_cc_mask(b.aux) != s390x::LESS {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_S390_XCLRJ => {
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is_u8_bit(y) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLIJ, x)
                b.aux_int = uint8_to_aux_int(y as uint8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is_u8_bit(x) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCLIJ, y)
                b.aux_int = uint8_to_aux_int(x as uint8)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is_u8_bit(y) and is_u32_bit(y)) {
                    break
                }
                let mutable v0 = b.new_value0(x.pos, OP_S390_XCMPW_UCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(y as int32)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is_u8_bit(x) and is_u32_bit(x)) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_S390_XCMPW_UCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(x as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_S390_XCRJ => {
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is8_bit(y) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, x)
                b.aux_int = int8_to_aux_int(y as int8)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not is8_bit(x) {
                    break
                }
                b.reset_with_control(BLOCK_S390_XCIJ, y)
                b.aux_int = int8_to_aux_int(x as int8)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            while b.controls[1].op == OP_S390_XMOV_DCONST {
                let x = b.controls[0]
                let v_1 = b.controls[1]
                let y = aux_int_to_int64(v_1.aux_int)
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is8_bit(y) and is32_bit(y)) {
                    break
                }
                let mutable v0 = b.new_value0(x.pos, OP_S390_XCMP_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(y as int32)
                v0.add_arg(x)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c)
                return true
            }
            while b.controls[0].op == OP_S390_XMOV_DCONST {
                let v_0 = b.controls[0]
                let x = aux_int_to_int64(v_0.aux_int)
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (not is8_bit(x) and is32_bit(x)) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_S390_XCMP_WCONST, types::type_flags)
                v0.aux_int = int32_to_aux_int(x as int32)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_S390_XBRC, v0)
                b.aux = s390x_cc_mask_to_aux(c.reverse_comparison())
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            loop {
                let x = b.controls[0]
                let y = b.controls[1]
                let c = aux_to_s390x_cc_mask(b.aux)
                if not (x == y and c & s390x::EQUAL == 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_IF => {
            loop {
                let cond = b.controls[0]
                let mutable v0 = b.new_value0(cond.pos, OP_S390_XMOVB_ZREG, typ.bool)
                v0.add_arg(cond)
                b.reset_with_control(BLOCK_S390_XCLIJ, v0)
                b.aux_int = uint8_to_aux_int(0)
                b.aux = s390x_cc_mask_to_aux(s390x::LESS_OR_GREATER)
                return true
            }
        }
    }
    return false
}
