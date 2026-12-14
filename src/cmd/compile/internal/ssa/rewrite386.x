// Code generated from _gen/386.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewrite386.go
module ssa

import math
import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value386 cmd/compile/internal/ssa.rewriteValue386
function rewrite_value386(mutable v: &Value) -> boolean {
    when v.op is {
        OP386_ADCL => {
            return rewrite_value386_op386_adcl(v)
        }
        OP386_ADDL => {
            return rewrite_value386_op386_addl(v)
        }
        OP386_ADD_LCARRY => {
            return rewrite_value386_op386_add_lcarry(v)
        }
        OP386_ADD_LCONST => {
            return rewrite_value386_op386_add_lconst(v)
        }
        OP386_ADD_LCONSTMODIFY => {
            return rewrite_value386_op386_add_lconstmodify(v)
        }
        OP386_ADD_LLOAD => {
            return rewrite_value386_op386_add_lload(v)
        }
        OP386_ADD_LMODIFY => {
            return rewrite_value386_op386_add_lmodify(v)
        }
        OP386_ADDSD => {
            return rewrite_value386_op386_addsd(v)
        }
        OP386_ADDS_DLOAD => {
            return rewrite_value386_op386_adds_dload(v)
        }
        OP386_ADDSS => {
            return rewrite_value386_op386_addss(v)
        }
        OP386_ADDS_SLOAD => {
            return rewrite_value386_op386_adds_sload(v)
        }
        OP386_ANDL => {
            return rewrite_value386_op386_andl(v)
        }
        OP386_AND_LCONST => {
            return rewrite_value386_op386_and_lconst(v)
        }
        OP386_AND_LCONSTMODIFY => {
            return rewrite_value386_op386_and_lconstmodify(v)
        }
        OP386_AND_LLOAD => {
            return rewrite_value386_op386_and_lload(v)
        }
        OP386_AND_LMODIFY => {
            return rewrite_value386_op386_and_lmodify(v)
        }
        OP386_CMPB => {
            return rewrite_value386_op386_cmpb(v)
        }
        OP386_CMP_BCONST => {
            return rewrite_value386_op386_cmp_bconst(v)
        }
        OP386_CMP_BLOAD => {
            return rewrite_value386_op386_cmp_bload(v)
        }
        OP386_CMPL => {
            return rewrite_value386_op386_cmpl(v)
        }
        OP386_CMP_LCONST => {
            return rewrite_value386_op386_cmp_lconst(v)
        }
        OP386_CMP_LLOAD => {
            return rewrite_value386_op386_cmp_lload(v)
        }
        OP386_CMPW => {
            return rewrite_value386_op386_cmpw(v)
        }
        OP386_CMP_WCONST => {
            return rewrite_value386_op386_cmp_wconst(v)
        }
        OP386_CMP_WLOAD => {
            return rewrite_value386_op386_cmp_wload(v)
        }
        OP386_DIVSD => {
            return rewrite_value386_op386_divsd(v)
        }
        OP386_DIVS_DLOAD => {
            return rewrite_value386_op386_divs_dload(v)
        }
        OP386_DIVSS => {
            return rewrite_value386_op386_divss(v)
        }
        OP386_DIVS_SLOAD => {
            return rewrite_value386_op386_divs_sload(v)
        }
        OP386_LEAL => {
            return rewrite_value386_op386_leal(v)
        }
        OP386_LEAL1 => {
            return rewrite_value386_op386_leal1(v)
        }
        OP386_LEAL2 => {
            return rewrite_value386_op386_leal2(v)
        }
        OP386_LEAL4 => {
            return rewrite_value386_op386_leal4(v)
        }
        OP386_LEAL8 => {
            return rewrite_value386_op386_leal8(v)
        }
        OP386_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value386_op386_lowered_panic_bounds_rc(v)
        }
        OP386_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value386_op386_lowered_panic_bounds_rr(v)
        }
        OP386_LOWERED_PANIC_EXTEND_RC => {
            return rewrite_value386_op386_lowered_panic_extend_rc(v)
        }
        OP386_LOWERED_PANIC_EXTEND_RR => {
            return rewrite_value386_op386_lowered_panic_extend_rr(v)
        }
        OP386_MOVBLSX => {
            return rewrite_value386_op386_movblsx(v)
        }
        OP386_MOVBLS_XLOAD => {
            return rewrite_value386_op386_movbls_xload(v)
        }
        OP386_MOVBLZX => {
            return rewrite_value386_op386_movblzx(v)
        }
        OP386_MOV_BLOAD => {
            return rewrite_value386_op386_mov_bload(v)
        }
        OP386_MOV_BSTORE => {
            return rewrite_value386_op386_mov_bstore(v)
        }
        OP386_MOV_BSTORECONST => {
            return rewrite_value386_op386_mov_bstoreconst(v)
        }
        OP386_MOV_LLOAD => {
            return rewrite_value386_op386_mov_lload(v)
        }
        OP386_MOV_LSTORE => {
            return rewrite_value386_op386_mov_lstore(v)
        }
        OP386_MOV_LSTORECONST => {
            return rewrite_value386_op386_mov_lstoreconst(v)
        }
        OP386_MOVS_DCONST => {
            return rewrite_value386_op386_movs_dconst(v)
        }
        OP386_MOVS_DLOAD => {
            return rewrite_value386_op386_movs_dload(v)
        }
        OP386_MOVS_DSTORE => {
            return rewrite_value386_op386_movs_dstore(v)
        }
        OP386_MOVS_SCONST => {
            return rewrite_value386_op386_movs_sconst(v)
        }
        OP386_MOVS_SLOAD => {
            return rewrite_value386_op386_movs_sload(v)
        }
        OP386_MOVS_SSTORE => {
            return rewrite_value386_op386_movs_sstore(v)
        }
        OP386_MOVWLSX => {
            return rewrite_value386_op386_movwlsx(v)
        }
        OP386_MOVWLS_XLOAD => {
            return rewrite_value386_op386_movwls_xload(v)
        }
        OP386_MOVWLZX => {
            return rewrite_value386_op386_movwlzx(v)
        }
        OP386_MOV_WLOAD => {
            return rewrite_value386_op386_mov_wload(v)
        }
        OP386_MOV_WSTORE => {
            return rewrite_value386_op386_mov_wstore(v)
        }
        OP386_MOV_WSTORECONST => {
            return rewrite_value386_op386_mov_wstoreconst(v)
        }
        OP386_MULL => {
            return rewrite_value386_op386_mull(v)
        }
        OP386_MUL_LCONST => {
            return rewrite_value386_op386_mul_lconst(v)
        }
        OP386_MUL_LLOAD => {
            return rewrite_value386_op386_mul_lload(v)
        }
        OP386_MULSD => {
            return rewrite_value386_op386_mulsd(v)
        }
        OP386_MULS_DLOAD => {
            return rewrite_value386_op386_muls_dload(v)
        }
        OP386_MULSS => {
            return rewrite_value386_op386_mulss(v)
        }
        OP386_MULS_SLOAD => {
            return rewrite_value386_op386_muls_sload(v)
        }
        OP386_NEGL => {
            return rewrite_value386_op386_negl(v)
        }
        OP386_NOTL => {
            return rewrite_value386_op386_notl(v)
        }
        OP386_ORL => {
            return rewrite_value386_op386_orl(v)
        }
        OP386_OR_LCONST => {
            return rewrite_value386_op386_or_lconst(v)
        }
        OP386_OR_LCONSTMODIFY => {
            return rewrite_value386_op386_or_lconstmodify(v)
        }
        OP386_OR_LLOAD => {
            return rewrite_value386_op386_or_lload(v)
        }
        OP386_OR_LMODIFY => {
            return rewrite_value386_op386_or_lmodify(v)
        }
        OP386_ROLB => {
            return rewrite_value386_op386_rolb(v)
        }
        OP386_ROL_BCONST => {
            return rewrite_value386_op386_rol_bconst(v)
        }
        OP386_ROLL => {
            return rewrite_value386_op386_roll(v)
        }
        OP386_ROL_LCONST => {
            return rewrite_value386_op386_rol_lconst(v)
        }
        OP386_ROLW => {
            return rewrite_value386_op386_rolw(v)
        }
        OP386_ROL_WCONST => {
            return rewrite_value386_op386_rol_wconst(v)
        }
        OP386_SARB => {
            return rewrite_value386_op386_sarb(v)
        }
        OP386_SAR_BCONST => {
            return rewrite_value386_op386_sar_bconst(v)
        }
        OP386_SARL => {
            return rewrite_value386_op386_sarl(v)
        }
        OP386_SAR_LCONST => {
            return rewrite_value386_op386_sar_lconst(v)
        }
        OP386_SARW => {
            return rewrite_value386_op386_sarw(v)
        }
        OP386_SAR_WCONST => {
            return rewrite_value386_op386_sar_wconst(v)
        }
        OP386_SBBL => {
            return rewrite_value386_op386_sbbl(v)
        }
        OP386_SBB_LCARRYMASK => {
            return rewrite_value386_op386_sbb_lcarrymask(v)
        }
        OP386_SETA => {
            return rewrite_value386_op386_seta(v)
        }
        OP386_SETAE => {
            return rewrite_value386_op386_setae(v)
        }
        OP386_SETB => {
            return rewrite_value386_op386_setb(v)
        }
        OP386_SETBE => {
            return rewrite_value386_op386_setbe(v)
        }
        OP386_SETEQ => {
            return rewrite_value386_op386_seteq(v)
        }
        OP386_SETG => {
            return rewrite_value386_op386_setg(v)
        }
        OP386_SETGE => {
            return rewrite_value386_op386_setge(v)
        }
        OP386_SETL => {
            return rewrite_value386_op386_setl(v)
        }
        OP386_SETLE => {
            return rewrite_value386_op386_setle(v)
        }
        OP386_SETNE => {
            return rewrite_value386_op386_setne(v)
        }
        OP386_SHLL => {
            return rewrite_value386_op386_shll(v)
        }
        OP386_SHL_LCONST => {
            return rewrite_value386_op386_shl_lconst(v)
        }
        OP386_SHRB => {
            return rewrite_value386_op386_shrb(v)
        }
        OP386_SHR_BCONST => {
            return rewrite_value386_op386_shr_bconst(v)
        }
        OP386_SHRL => {
            return rewrite_value386_op386_shrl(v)
        }
        OP386_SHR_LCONST => {
            return rewrite_value386_op386_shr_lconst(v)
        }
        OP386_SHRW => {
            return rewrite_value386_op386_shrw(v)
        }
        OP386_SHR_WCONST => {
            return rewrite_value386_op386_shr_wconst(v)
        }
        OP386_SUBL => {
            return rewrite_value386_op386_subl(v)
        }
        OP386_SUB_LCARRY => {
            return rewrite_value386_op386_sub_lcarry(v)
        }
        OP386_SUB_LCONST => {
            return rewrite_value386_op386_sub_lconst(v)
        }
        OP386_SUB_LLOAD => {
            return rewrite_value386_op386_sub_lload(v)
        }
        OP386_SUB_LMODIFY => {
            return rewrite_value386_op386_sub_lmodify(v)
        }
        OP386_SUBSD => {
            return rewrite_value386_op386_subsd(v)
        }
        OP386_SUBS_DLOAD => {
            return rewrite_value386_op386_subs_dload(v)
        }
        OP386_SUBSS => {
            return rewrite_value386_op386_subss(v)
        }
        OP386_SUBS_SLOAD => {
            return rewrite_value386_op386_subs_sload(v)
        }
        OP386_XORL => {
            return rewrite_value386_op386_xorl(v)
        }
        OP386_XOR_LCONST => {
            return rewrite_value386_op386_xor_lconst(v)
        }
        OP386_XOR_LCONSTMODIFY => {
            return rewrite_value386_op386_xor_lconstmodify(v)
        }
        OP386_XOR_LLOAD => {
            return rewrite_value386_op386_xor_lload(v)
        }
        OP386_XOR_LMODIFY => {
            return rewrite_value386_op386_xor_lmodify(v)
        }
        OP_ADD16 => {
            v.op = OP386_ADDL
            return true
        }
        OP_ADD32 => {
            v.op = OP386_ADDL
            return true
        }
        OP_ADD32_F => {
            v.op = OP386_ADDSS
            return true
        }
        OP_ADD32CARRY => {
            v.op = OP386_ADD_LCARRY
            return true
        }
        OP_ADD32CARRYWITHCARRY => {
            v.op = OP386_ADC_LCARRY
            return true
        }
        OP_ADD32WITHCARRY => {
            v.op = OP386_ADCL
            return true
        }
        OP_ADD64_F => {
            v.op = OP386_ADDSD
            return true
        }
        OP_ADD8 => {
            v.op = OP386_ADDL
            return true
        }
        OP_ADD_PTR => {
            v.op = OP386_ADDL
            return true
        }
        OP_ADDR => {
            return rewrite_value386_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP386_ANDL
            return true
        }
        OP_AND32 => {
            v.op = OP386_ANDL
            return true
        }
        OP_AND8 => {
            v.op = OP386_ANDL
            return true
        }
        OP_AND_B => {
            v.op = OP386_ANDL
            return true
        }
        OP_AVG32U => {
            v.op = OP386_AVGLU
            return true
        }
        OP_BSWAP16 => {
            return rewrite_value386_op_bswap16(v)
        }
        OP_BSWAP32 => {
            v.op = OP386_BSWAPL
            return true
        }
        OP_CLOSURE_CALL => {
            v.op = OP386_CAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            v.op = OP386_NOTL
            return true
        }
        OP_COM32 => {
            v.op = OP386_NOTL
            return true
        }
        OP_COM8 => {
            v.op = OP386_NOTL
            return true
        }
        OP_CONST16 => {
            return rewrite_value386_op_const16(v)
        }
        OP_CONST32 => {
            v.op = OP386_MOV_LCONST
            return true
        }
        OP_CONST32_F => {
            v.op = OP386_MOVS_SCONST
            return true
        }
        OP_CONST64_F => {
            v.op = OP386_MOVS_DCONST
            return true
        }
        OP_CONST8 => {
            return rewrite_value386_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value386_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value386_op_const_nil(v)
        }
        OP_CTZ16 => {
            return rewrite_value386_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP386_BSFL
            return true
        }
        OP_CTZ32 => {
            v.op = OP386_LOWERED_CTZ32
            return true
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP386_BSFL
            return true
        }
        OP_CTZ64_ON32 => {
            v.op = OP386_LOWERED_CTZ64
            return true
        }
        OP_CTZ8 => {
            return rewrite_value386_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP386_BSFL
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP386_CVTTSS2_SL
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP386_CVTSS2_SD
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP386_CVTSL2_SS
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP386_CVTSL2_SD
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP386_CVTTSD2_SL
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP386_CVTSD2_SS
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            v.op = OP386_DIVW
            return true
        }
        OP_DIV16U => {
            v.op = OP386_DIVWU
            return true
        }
        OP_DIV32 => {
            v.op = OP386_DIVL
            return true
        }
        OP_DIV32_F => {
            v.op = OP386_DIVSS
            return true
        }
        OP_DIV32U => {
            v.op = OP386_DIVLU
            return true
        }
        OP_DIV64_F => {
            v.op = OP386_DIVSD
            return true
        }
        OP_DIV8 => {
            return rewrite_value386_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value386_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value386_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value386_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value386_op_eq32_f(v)
        }
        OP_EQ64_F => {
            return rewrite_value386_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value386_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value386_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value386_op_eq_ptr(v)
        }
        OP_GET_CALLER_PC => {
            v.op = OP386_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP386_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP386_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_GET_G => {
            v.op = OP386_LOWERED_GET_G
            return true
        }
        OP_HMUL32 => {
            v.op = OP386_HMULL
            return true
        }
        OP_HMUL32U => {
            v.op = OP386_HMULLU
            return true
        }
        OP_INTER_CALL => {
            v.op = OP386_CAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value386_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value386_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value386_op_is_slice_in_bounds(v)
        }
        OP_LEQ16 => {
            return rewrite_value386_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value386_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value386_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value386_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value386_op_leq32_u(v)
        }
        OP_LEQ64_F => {
            return rewrite_value386_op_leq64_f(v)
        }
        OP_LEQ8 => {
            return rewrite_value386_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value386_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value386_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value386_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value386_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value386_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value386_op_less32_u(v)
        }
        OP_LESS64_F => {
            return rewrite_value386_op_less64_f(v)
        }
        OP_LESS8 => {
            return rewrite_value386_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value386_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value386_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value386_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value386_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value386_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value386_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value386_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value386_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value386_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value386_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value386_op_lsh32x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value386_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value386_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value386_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value386_op_lsh8x8(v)
        }
        OP_MOD16 => {
            v.op = OP386_MODW
            return true
        }
        OP_MOD16U => {
            v.op = OP386_MODWU
            return true
        }
        OP_MOD32 => {
            v.op = OP386_MODL
            return true
        }
        OP_MOD32U => {
            v.op = OP386_MODLU
            return true
        }
        OP_MOD8 => {
            return rewrite_value386_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value386_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value386_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP386_MULL
            return true
        }
        OP_MUL32 => {
            v.op = OP386_MULL
            return true
        }
        OP_MUL32_F => {
            v.op = OP386_MULSS
            return true
        }
        OP_MUL32UHILO => {
            v.op = OP386_MULLQU
            return true
        }
        OP_MUL64_F => {
            v.op = OP386_MULSD
            return true
        }
        OP_MUL8 => {
            v.op = OP386_MULL
            return true
        }
        OP_NEG16 => {
            v.op = OP386_NEGL
            return true
        }
        OP_NEG32 => {
            v.op = OP386_NEGL
            return true
        }
        OP_NEG32_F => {
            return rewrite_value386_op_neg32_f(v)
        }
        OP_NEG64_F => {
            return rewrite_value386_op_neg64_f(v)
        }
        OP_NEG8 => {
            v.op = OP386_NEGL
            return true
        }
        OP_NEQ16 => {
            return rewrite_value386_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value386_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value386_op_neq32_f(v)
        }
        OP_NEQ64_F => {
            return rewrite_value386_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value386_op_neq8(v)
        }
        OP_NEQ_B => {
            return rewrite_value386_op_neq_b(v)
        }
        OP_NEQ_PTR => {
            return rewrite_value386_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP386_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value386_op_not(v)
        }
        OP_OFF_PTR => {
            return rewrite_value386_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP386_ORL
            return true
        }
        OP_OR32 => {
            v.op = OP386_ORL
            return true
        }
        OP_OR8 => {
            v.op = OP386_ORL
            return true
        }
        OP_OR_B => {
            v.op = OP386_ORL
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP386_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_PANIC_EXTEND => {
            v.op = OP386_LOWERED_PANIC_EXTEND_RR
            return true
        }
        OP_ROTATE_LEFT16 => {
            v.op = OP386_ROLW
            return true
        }
        OP_ROTATE_LEFT32 => {
            v.op = OP386_ROLL
            return true
        }
        OP_ROTATE_LEFT8 => {
            v.op = OP386_ROLB
            return true
        }
        OP_ROUND32_F => {
            v.op = OP_COPY
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_COPY
            return true
        }
        OP_RSH16_UX16 => {
            return rewrite_value386_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value386_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value386_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value386_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value386_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value386_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value386_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value386_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value386_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value386_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value386_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value386_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value386_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value386_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value386_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value386_op_rsh32x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value386_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value386_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value386_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value386_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value386_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value386_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value386_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value386_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value386_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value386_op_select1(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP386_MOVWLSX
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP386_MOVBLSX
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP386_MOVBLSX
            return true
        }
        OP_SIGNMASK => {
            return rewrite_value386_op_signmask(v)
        }
        OP_SLICEMASK => {
            return rewrite_value386_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP386_SQRTSD
            return true
        }
        OP_SQRT32 => {
            v.op = OP386_SQRTSS
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP386_CAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value386_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP386_SUBL
            return true
        }
        OP_SUB32 => {
            v.op = OP386_SUBL
            return true
        }
        OP_SUB32_F => {
            v.op = OP386_SUBSS
            return true
        }
        OP_SUB32CARRY => {
            v.op = OP386_SUB_LCARRY
            return true
        }
        OP_SUB32WITHCARRY => {
            v.op = OP386_SBBL
            return true
        }
        OP_SUB64_F => {
            v.op = OP386_SUBSD
            return true
        }
        OP_SUB8 => {
            v.op = OP386_SUBL
            return true
        }
        OP_SUB_PTR => {
            v.op = OP386_SUBL
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP386_CAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP386_CAL_LTAILINTER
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
        OP_WB => {
            v.op = OP386_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP386_XORL
            return true
        }
        OP_XOR32 => {
            v.op = OP386_XORL
            return true
        }
        OP_XOR8 => {
            v.op = OP386_XORL
            return true
        }
        OP_ZERO => {
            return rewrite_value386_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP386_MOVWLZX
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP386_MOVBLZX
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP386_MOVBLZX
            return true
        }
        OP_ZEROMASK => {
            return rewrite_value386_op_zeromask(v)
        }
    }
    return false
}

//go:linkname rewrite_value386_op386_adcl cmd/compile/internal/ssa.rewriteValue386_Op386ADCL
function rewrite_value386_op386_adcl(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let f = v_2
                v.reset(OP386_ADC_LCONST)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg2(x, f)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value386_op386_addl cmd/compile/internal/ssa.rewriteValue386_Op386ADDL
function rewrite_value386_op386_addl(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int32(v_1.aux_int)
                if not (not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_ADD_LCONST)
                v.aux_int = int32_to_aux_int(c)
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
                if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 3 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_LEAL8)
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
                let x = v_0
                if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 2 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_LEAL4)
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
                let x = v_0
                if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_LEAL2)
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
                let x = v_0
                if v_1.op != OP386_ADDL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[1]
                if y != v_1.args[0] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_LEAL2)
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
                let x = v_0
                if v_1.op != OP386_ADDL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if x != v_1_0 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let y = v_1_1
                        v.reset(OP386_LEAL2)
                        v.add_arg2(y, x)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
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
                if v_0.op != OP386_ADD_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let y = v_1
                v.reset(OP386_LEAL1)
                v.aux_int = int32_to_aux_int(c)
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
                let x = v_0
                if v_1.op != OP386_LEAL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                let s = aux_to_sym(v_1.aux)
                let y = v_1.args[0]
                if not (x.op != OP_SB and y.op != OP_SB) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_LEAL1)
                v.aux_int = int32_to_aux_int(c)
                v.aux = sym_to_aux(s)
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
                let x = v_0
                let l = v_1
                if l.op != OP386_MOV_LLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_ADD_LLOAD)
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
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_NEGL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_SUBL)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value386_op386_add_lcarry cmd/compile/internal/ssa.rewriteValue386_Op386ADDLcarry
function rewrite_value386_op386_add_lcarry(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP386_ADD_LCONSTCARRY)
                v.aux_int = int32_to_aux_int(c)
                v.add_arg(x)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value386_op386_add_lconst cmd/compile/internal/ssa.rewriteValue386_Op386ADDLconst
function rewrite_value386_op386_add_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_ADDL {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP386_LEAL1)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_LEAL {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP386_LEAL)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if x.op != OP_SP {
            break
        }
        v.reset(OP386_LEAL)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_LEAL1 {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP386_LEAL1)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_LEAL2 {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP386_LEAL2)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_LEAL4 {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_LEAL8 {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let s = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c + d)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP386_ADD_LCONST)
        v.aux_int = int32_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_add_lconstmodify cmd/compile/internal/ssa.rewriteValue386_Op386ADDLconstmodify
function rewrite_value386_op386_add_lconstmodify(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not valoff1.can_add32(off2) {
            break
        }
        v.reset(OP386_ADD_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (valoff1.can_add32(off2) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_ADD_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_add_lload cmd/compile/internal/ssa.rewriteValue386_Op386ADDLload
function rewrite_value386_op386_add_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_ADD_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_ADD_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_add_lmodify cmd/compile/internal/ssa.rewriteValue386_Op386ADDLmodify
function rewrite_value386_op386_add_lmodify(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_ADD_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_ADD_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_addsd cmd/compile/internal/ssa.rewriteValue386_Op386ADDSD
function rewrite_value386_op386_addsd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let l = v_1
                if l.op != OP386_MOVS_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_ADDS_DLOAD)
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

//go:linkname rewrite_value386_op386_adds_dload cmd/compile/internal/ssa.rewriteValue386_Op386ADDSDload
function rewrite_value386_op386_adds_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_ADDS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_ADDS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_addss cmd/compile/internal/ssa.rewriteValue386_Op386ADDSS
function rewrite_value386_op386_addss(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let l = v_1
                if l.op != OP386_MOVS_SLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_ADDS_SLOAD)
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

//go:linkname rewrite_value386_op386_adds_sload cmd/compile/internal/ssa.rewriteValue386_Op386ADDSSload
function rewrite_value386_op386_adds_sload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_ADDS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_ADDS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_andl cmd/compile/internal/ssa.rewriteValue386_Op386ANDL
function rewrite_value386_op386_andl(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP386_AND_LCONST)
                v.aux_int = int32_to_aux_int(c)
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
                let l = v_1
                if l.op != OP386_MOV_LLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_AND_LLOAD)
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
        let x = v_0
        if x != v_1 {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_and_lconst cmd/compile/internal/ssa.rewriteValue386_Op386ANDLconst
function rewrite_value386_op386_and_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP386_AND_LCONST)
        v.aux_int = int32_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if not (c == 0) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c == -1) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c & d)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_and_lconstmodify cmd/compile/internal/ssa.rewriteValue386_Op386ANDLconstmodify
function rewrite_value386_op386_and_lconstmodify(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not valoff1.can_add32(off2) {
            break
        }
        v.reset(OP386_AND_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (valoff1.can_add32(off2) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_AND_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_and_lload cmd/compile/internal/ssa.rewriteValue386_Op386ANDLload
function rewrite_value386_op386_and_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_AND_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_AND_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_and_lmodify cmd/compile/internal/ssa.rewriteValue386_Op386ANDLmodify
function rewrite_value386_op386_and_lmodify(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_AND_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_AND_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmpb cmd/compile/internal/ssa.rewriteValue386_Op386CMPB
function rewrite_value386_op386_cmpb(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_CMP_BCONST)
        v.aux_int = int8_to_aux_int(c as int8)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v0.aux_int = int8_to_aux_int(c as int8)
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
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let l = v_0
        if l.op != OP386_MOV_BLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        let x = v_1
        if not (can_merge_load(v, l) and clobber(l)) {
            break
        }
        v.reset(OP386_CMP_BLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOV_BLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load(v, l) and clobber(l)) {
            break
        }
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(l.pos, OP386_CMP_BLOAD, types::type_flags)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, x, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmp_bconst cmd/compile/internal/ssa.rewriteValue386_Op386CMPBconst
function rewrite_value386_op386_cmp_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let y = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int8 == y) {
            break
        }
        v.reset(OP386_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int8 < y and x as uint8 < y as uint8) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        let y = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int8 < y and x as uint8 > y as uint8) {
            break
        }
        v.reset(OP386_FLAG_LT_UGT)
        return true
    }
    loop {
        let y = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int8 > y and x as uint8 < y as uint8) {
            break
        }
        v.reset(OP386_FLAG_GT_ULT)
        return true
    }
    loop {
        let y = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int8 > y and x as uint8 > y as uint8) {
            break
        }
        v.reset(OP386_FLAG_GT_UGT)
        return true
    }
    loop {
        let n = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (0 <= m as int8 and m as int8 < n) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        if aux_int_to_int8(v.aux_int) != 0 {
            break
        }
        let l = v_0
        if l.op != OP386_ANDL {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (l.uses == 1) {
            break
        }
        v.reset(OP386_TESTB)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if aux_int_to_int8(v.aux_int) != 0 {
            break
        }
        let l = v_0
        if l.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(l.aux_int)
        let x = l.args[0]
        if not (l.uses == 1) {
            break
        }
        v.reset(OP386_TEST_BCONST)
        v.aux_int = int8_to_aux_int(c as int8)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP386_TESTB)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let c = aux_int_to_int8(v.aux_int)
        let l = v_0
        if l.op != OP386_MOV_BLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (l.uses == 1 and clobber(l)) {
            break
        }
        b = l.block
        let mutable v0 = b.new_value0(l.pos, OP386_CMP_BCONSTLOAD, types::type_flags)
        v.copy_of(v0)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int32, off))
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmp_bload cmd/compile/internal/ssa.rewriteValue386_Op386CMPBload
function rewrite_value386_op386_cmp_bload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_CMP_BCONSTLOAD)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int8 as int32, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmpl cmd/compile/internal/ssa.rewriteValue386_Op386CMPL
function rewrite_value386_op386_cmpl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_CMP_LCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v0.aux_int = int32_to_aux_int(c)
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
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let l = v_0
        if l.op != OP386_MOV_LLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        let x = v_1
        if not (can_merge_load(v, l) and clobber(l)) {
            break
        }
        v.reset(OP386_CMP_LLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOV_LLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load(v, l) and clobber(l)) {
            break
        }
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(l.pos, OP386_CMP_LLOAD, types::type_flags)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, x, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmp_lconst cmd/compile/internal/ssa.rewriteValue386_Op386CMPLconst
function rewrite_value386_op386_cmp_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x == y) {
            break
        }
        v.reset(OP386_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x < y and x as uint32 < y as uint32) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x < y and x as uint32 > y as uint32) {
            break
        }
        v.reset(OP386_FLAG_LT_UGT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x > y and x as uint32 < y as uint32) {
            break
        }
        v.reset(OP386_FLAG_GT_ULT)
        return true
    }
    loop {
        let y = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x > y and x as uint32 > y as uint32) {
            break
        }
        v.reset(OP386_FLAG_GT_UGT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_SHR_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        if not (0 <= n and 0 < c and c <= 32 and 1 << ((32 - c) as uint64) <= n as uint64) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        let n = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (0 <= m and m < n) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let l = v_0
        if l.op != OP386_ANDL {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (l.uses == 1) {
            break
        }
        v.reset(OP386_TESTL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let l = v_0
        if l.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(l.aux_int)
        let x = l.args[0]
        if not (l.uses == 1) {
            break
        }
        v.reset(OP386_TEST_LCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP386_TESTL)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let l = v_0
        if l.op != OP386_MOV_LLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (l.uses == 1 and clobber(l)) {
            break
        }
        b = l.block
        let mutable v0 = b.new_value0(l.pos, OP386_CMP_LCONSTLOAD, types::type_flags)
        v.copy_of(v0)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int32, off))
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmp_lload cmd/compile/internal/ssa.rewriteValue386_Op386CMPLload
function rewrite_value386_op386_cmp_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_CMP_LCONSTLOAD)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmpw cmd/compile/internal/ssa.rewriteValue386_Op386CMPW
function rewrite_value386_op386_cmpw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_CMP_WCONST)
        v.aux_int = int16_to_aux_int(c as int16)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v0.aux_int = int16_to_aux_int(c as int16)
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
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let l = v_0
        if l.op != OP386_MOV_WLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        let x = v_1
        if not (can_merge_load(v, l) and clobber(l)) {
            break
        }
        v.reset(OP386_CMP_WLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOV_WLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load(v, l) and clobber(l)) {
            break
        }
        v.reset(OP386_INVERT_FLAGS)
        let mutable v0 = b.new_value0(l.pos, OP386_CMP_WLOAD, types::type_flags)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg3(ptr, x, mem)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmp_wconst cmd/compile/internal/ssa.rewriteValue386_Op386CMPWconst
function rewrite_value386_op386_cmp_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let y = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int16 == y) {
            break
        }
        v.reset(OP386_FLAG_EQ)
        return true
    }
    loop {
        let y = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int16 < y and x as uint16 < y as uint16) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        let y = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int16 < y and x as uint16 > y as uint16) {
            break
        }
        v.reset(OP386_FLAG_LT_UGT)
        return true
    }
    loop {
        let y = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int16 > y and x as uint16 < y as uint16) {
            break
        }
        v.reset(OP386_FLAG_GT_ULT)
        return true
    }
    loop {
        let y = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let x = aux_int_to_int32(v_0.aux_int)
        if not (x as int16 > y and x as uint16 > y as uint16) {
            break
        }
        v.reset(OP386_FLAG_GT_UGT)
        return true
    }
    loop {
        let n = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let m = aux_int_to_int32(v_0.aux_int)
        if not (0 <= m as int16 and m as int16 < n) {
            break
        }
        v.reset(OP386_FLAG_LT_ULT)
        return true
    }
    loop {
        if aux_int_to_int16(v.aux_int) != 0 {
            break
        }
        let l = v_0
        if l.op != OP386_ANDL {
            break
        }
        let y = l.args[1]
        let x = l.args[0]
        if not (l.uses == 1) {
            break
        }
        v.reset(OP386_TESTW)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if aux_int_to_int16(v.aux_int) != 0 {
            break
        }
        let l = v_0
        if l.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(l.aux_int)
        let x = l.args[0]
        if not (l.uses == 1) {
            break
        }
        v.reset(OP386_TEST_WCONST)
        v.aux_int = int16_to_aux_int(c as int16)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int16(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.reset(OP386_TESTW)
        v.add_arg2(x, x)
        return true
    }
    loop {
        let c = aux_int_to_int16(v.aux_int)
        let l = v_0
        if l.op != OP386_MOV_WLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (l.uses == 1 and clobber(l)) {
            break
        }
        b = l.block
        let mutable v0 = b.new_value0(l.pos, OP386_CMP_WCONSTLOAD, types::type_flags)
        v.copy_of(v0)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int32, off))
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_cmp_wload cmd/compile/internal/ssa.rewriteValue386_Op386CMPWload
function rewrite_value386_op386_cmp_wload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_CMP_WCONSTLOAD)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c as int16 as int32, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_divsd cmd/compile/internal/ssa.rewriteValue386_Op386DIVSD
function rewrite_value386_op386_divsd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOVS_DLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
            break
        }
        v.reset(OP386_DIVS_DLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_divs_dload cmd/compile/internal/ssa.rewriteValue386_Op386DIVSDload
function rewrite_value386_op386_divs_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_DIVS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_DIVS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_divss cmd/compile/internal/ssa.rewriteValue386_Op386DIVSS
function rewrite_value386_op386_divss(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOVS_SLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
            break
        }
        v.reset(OP386_DIVS_SLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_divs_sload cmd/compile/internal/ssa.rewriteValue386_Op386DIVSSload
function rewrite_value386_op386_divs_sload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_DIVS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_DIVS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_leal cmd/compile/internal/ssa.rewriteValue386_Op386LEAL
function rewrite_value386_op386_leal(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit((c as int64) + (d as int64)) {
            break
        }
        v.reset(OP386_LEAL)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADDL {
            break
        }
        _ = v_0.args[1]
        let mutable v_0_0 = v_0.args[0]
        let mutable v_0_1 = v_0.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0_0
                let y = v_0_1
                if not (x.op != OP_SB and y.op != OP_SB) {
                    (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
                    continue
                }
                v.reset(OP386_LEAL1)
                v.aux_int = int32_to_aux_int(c)
                v.aux = sym_to_aux(s)
                v.add_arg2(x, y)
                return true
                (i0, v_0_0, v_0_1) = (i0 + 1, v_0_1, v_0_0)
            }
        }
        break
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP386_LEAL)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL1 {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP386_LEAL1)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL2 {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP386_LEAL2)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL4 {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL8 {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let y = v_0.args[1]
        let x = v_0.args[0]
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
            break
        }
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_leal1 cmd/compile/internal/ssa.rewriteValue386_Op386LEAL1
function rewrite_value386_op386_leal1(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP386_ADD_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int32(v_0.aux_int)
                let x = v_0.args[0]
                let y = v_1
                if not (is32_bit((c as int64) + (d as int64)) and x.op != OP_SB) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_LEAL1)
                v.aux_int = int32_to_aux_int(c + d)
                v.aux = sym_to_aux(s)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_LEAL2)
                v.aux_int = int32_to_aux_int(c)
                v.aux = sym_to_aux(s)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 2 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_LEAL4)
                v.aux_int = int32_to_aux_int(c)
                v.aux = sym_to_aux(s)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 3 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP386_LEAL8)
                v.aux_int = int32_to_aux_int(c)
                v.aux = sym_to_aux(s)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP386_LEAL {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off2 = aux_int_to_int32(v_0.aux_int)
                let sym2 = aux_to_sym(v_0.aux)
                let x = v_0.args[0]
                let y = v_1
                if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and x.op != OP_SB) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_LEAL1)
                v.aux_int = int32_to_aux_int(off1 + off2)
                v.aux = sym_to_aux(merge_sym(sym1, sym2))
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_LEAL1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off2 = aux_int_to_int32(v_1.aux_int)
                let sym2 = aux_to_sym(v_1.aux)
                let y = v_1.args[1]
                if y != v_1.args[0] or not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_LEAL2)
                v.aux_int = int32_to_aux_int(off1 + off2)
                v.aux = sym_to_aux(merge_sym(sym1, sym2))
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_LEAL1 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off2 = aux_int_to_int32(v_1.aux_int)
                let sym2 = aux_to_sym(v_1.aux)
                _ = v_1.args[1]
                let mutable v_1_0 = v_1.args[0]
                let mutable v_1_1 = v_1.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if x != v_1_0 {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        let y = v_1_1
                        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2)) {
                            (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                            continue
                        }
                        v.reset(OP386_LEAL2)
                        v.aux_int = int32_to_aux_int(off1 + off2)
                        v.aux = sym_to_aux(merge_sym(sym1, sym2))
                        v.add_arg2(y, x)
                        return true
                        (i1, v_1_0, v_1_1) = (i1 + 1, v_1_1, v_1_0)
                    }
                }
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 or aux_to_sym(v.aux) != nil {
            break
        }
        let x = v_0
        let y = v_1
        v.reset(OP386_ADDL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_leal2 cmd/compile/internal/ssa.rewriteValue386_Op386LEAL2
function rewrite_value386_op386_leal2(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((c as int64) + (d as int64)) and x.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL2)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (is32_bit((c as int64) + 2 * (d as int64)) and y.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL2)
        v.aux_int = int32_to_aux_int(c + 2 * d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 1 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(c)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 2 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(c)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and x.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL2)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_LEAL1 {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        if aux_to_sym(v_1.aux) != nil {
            break
        }
        let y = v_1.args[1]
        if y != v_1.args[0] or not is32_bit((off1 as int64) + 2 * (off2 as int64)) {
            break
        }
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(off1 + 2 * off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_leal4 cmd/compile/internal/ssa.rewriteValue386_Op386LEAL4
function rewrite_value386_op386_leal4(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((c as int64) + (d as int64)) and x.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (is32_bit((c as int64) + 4 * (d as int64)) and y.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(c + 4 * d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_SHL_LCONST or aux_int_to_int32(v_1.aux_int) != 1 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(c)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and x.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL4)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_LEAL1 {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        if aux_to_sym(v_1.aux) != nil {
            break
        }
        let y = v_1.args[1]
        if y != v_1.args[0] or not is32_bit((off1 as int64) + 4 * (off2 as int64)) {
            break
        }
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(off1 + 4 * off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_leal8 cmd/compile/internal/ssa.rewriteValue386_Op386LEAL8
function rewrite_value386_op386_leal8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((c as int64) + (d as int64)) and x.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(c + d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let s = aux_to_sym(v.aux)
        let x = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let d = aux_int_to_int32(v_1.aux_int)
        let y = v_1.args[0]
        if not (is32_bit((c as int64) + 8 * (d as int64)) and y.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(c + 8 * d)
        v.aux = sym_to_aux(s)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let x = v_0.args[0]
        let y = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and x.op != OP_SB) {
            break
        }
        v.reset(OP386_LEAL8)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValue386_Op386LoweredPanicBoundsRC
function rewrite_value386_op386_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let mem = v_1
        v.reset(OP386_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c as int64, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValue386_Op386LoweredPanicBoundsRR
function rewrite_value386_op386_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP386_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_lowered_panic_extend_rc cmd/compile/internal/ssa.rewriteValue386_Op386LoweredPanicExtendRC
function rewrite_value386_op386_lowered_panic_extend_rc(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let hi = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let lo = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: ((hi as int64) << 32) + (lo as uint32 as int64), cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_lowered_panic_extend_rr cmd/compile/internal/ssa.rewriteValue386_Op386LoweredPanicExtendRR
function rewrite_value386_op386_lowered_panic_extend_rr(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let hi = v_0
        let lo = v_1
        if v_2.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_2.aux_int)
        let mem = v_3
        v.reset(OP386_LOWERED_PANIC_EXTEND_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c as int64 })
        v.add_arg3(hi, lo, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let hi = aux_int_to_int32(v_0.aux_int)
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let lo = aux_int_to_int32(v_1.aux_int)
        let y = v_2
        let mem = v_3
        v.reset(OP386_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: ((hi as int64) << 32) + (lo as uint32 as int64) })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movblsx cmd/compile/internal/ssa.rewriteValue386_Op386MOVBLSX
function rewrite_value386_op386_movblsx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP386_MOV_BLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP386_MOVBLS_XLOAD, v.type)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (c & 0x80 == 0) {
            break
        }
        v.reset(OP386_AND_LCONST)
        v.aux_int = int32_to_aux_int(c & 0x7f)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movbls_xload cmd/compile/internal/ssa.rewriteValue386_Op386MOVBLSXload
function rewrite_value386_op386_movbls_xload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_BSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP386_MOVBLSX)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOVBLS_XLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(read8(sym, off as int64) as int8 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movblzx cmd/compile/internal/ssa.rewriteValue386_Op386MOVBLZX
function rewrite_value386_op386_movblzx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP386_MOV_BLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP386_MOV_BLOAD, v.type)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP386_AND_LCONST)
        v.aux_int = int32_to_aux_int(c & 0xff)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_bload cmd/compile/internal/ssa.rewriteValue386_Op386MOVBload
function rewrite_value386_op386_mov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_BSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP386_MOVBLZX)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(read8(sym, off as int64) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_bstore cmd/compile/internal/ssa.rewriteValue386_Op386MOVBstore
function rewrite_value386_op386_mov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOVBLSX {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP386_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOVBLZX {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP386_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_MOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_bstoreconst cmd/compile/internal/ssa.rewriteValue386_Op386MOVBstoreconst
function rewrite_value386_op386_mov_bstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not sc.can_add32(off) {
            break
        }
        v.reset(OP386_MOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and sc.can_add32(off) and (ptr.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_lload cmd/compile/internal/ssa.rewriteValue386_Op386MOVLload
function rewrite_value386_op386_mov_lload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOV_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(read32(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_lstore cmd/compile/internal/ssa.rewriteValue386_Op386MOVLstore
function rewrite_value386_op386_mov_lstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOV_LSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_LSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_ADD_LLOAD or aux_int_to_int32(y.aux_int) != off or aux_to_sym(y.aux) != sym {
            break
        }
        let mem = y.args[2]
        let x = y.args[0]
        if ptr != y.args[1] or mem != v_2 or not (y.uses == 1 and clobber(y)) {
            break
        }
        v.reset(OP386_ADD_LMODIFY)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_AND_LLOAD or aux_int_to_int32(y.aux_int) != off or aux_to_sym(y.aux) != sym {
            break
        }
        let mem = y.args[2]
        let x = y.args[0]
        if ptr != y.args[1] or mem != v_2 or not (y.uses == 1 and clobber(y)) {
            break
        }
        v.reset(OP386_AND_LMODIFY)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_OR_LLOAD or aux_int_to_int32(y.aux_int) != off or aux_to_sym(y.aux) != sym {
            break
        }
        let mem = y.args[2]
        let x = y.args[0]
        if ptr != y.args[1] or mem != v_2 or not (y.uses == 1 and clobber(y)) {
            break
        }
        v.reset(OP386_OR_LMODIFY)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_XOR_LLOAD or aux_int_to_int32(y.aux_int) != off or aux_to_sym(y.aux) != sym {
            break
        }
        let mem = y.args[2]
        let x = y.args[0]
        if ptr != y.args[1] or mem != v_2 or not (y.uses == 1 and clobber(y)) {
            break
        }
        v.reset(OP386_XOR_LMODIFY)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_ADDL {
            break
        }
        _ = y.args[1]
        let mutable y_0 = y.args[0]
        let mutable y_1 = y.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let l = y_0
                if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let mem = l.args[1]
                if ptr != l.args[0] {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let x = y_1
                if mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                v.reset(OP386_ADD_LMODIFY)
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(ptr, x, mem)
                return true
                (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
            }
        }
        break
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_SUBL {
            break
        }
        let x = y.args[1]
        let l = y.args[0]
        if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
            break
        }
        let mem = l.args[1]
        if ptr != l.args[0] or mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
            break
        }
        v.reset(OP386_SUB_LMODIFY)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_ANDL {
            break
        }
        _ = y.args[1]
        let mutable y_0 = y.args[0]
        let mutable y_1 = y.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let l = y_0
                if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let mem = l.args[1]
                if ptr != l.args[0] {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let x = y_1
                if mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                v.reset(OP386_AND_LMODIFY)
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(ptr, x, mem)
                return true
                (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
            }
        }
        break
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_ORL {
            break
        }
        _ = y.args[1]
        let mutable y_0 = y.args[0]
        let mutable y_1 = y.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let l = y_0
                if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let mem = l.args[1]
                if ptr != l.args[0] {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let x = y_1
                if mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                v.reset(OP386_OR_LMODIFY)
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(ptr, x, mem)
                return true
                (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
            }
        }
        break
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_XORL {
            break
        }
        _ = y.args[1]
        let mutable y_0 = y.args[0]
        let mutable y_1 = y.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let l = y_0
                if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let mem = l.args[1]
                if ptr != l.args[0] {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                let x = y_1
                if mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
                    (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
                    continue
                }
                v.reset(OP386_XOR_LMODIFY)
                v.aux_int = int32_to_aux_int(off)
                v.aux = sym_to_aux(sym)
                v.add_arg3(ptr, x, mem)
                return true
                (i0, y_0, y_1) = (i0 + 1, y_1, y_0)
            }
        }
        break
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_ADD_LCONST {
            break
        }
        let c = aux_int_to_int32(y.aux_int)
        let l = y.args[0]
        if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
            break
        }
        let mem = l.args[1]
        if ptr != l.args[0] or mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
            break
        }
        v.reset(OP386_ADD_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(y.aux_int)
        let l = y.args[0]
        if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
            break
        }
        let mem = l.args[1]
        if ptr != l.args[0] or mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
            break
        }
        v.reset(OP386_AND_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_OR_LCONST {
            break
        }
        let c = aux_int_to_int32(y.aux_int)
        let l = y.args[0]
        if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
            break
        }
        let mem = l.args[1]
        if ptr != l.args[0] or mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
            break
        }
        v.reset(OP386_OR_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        let y = v_1
        if y.op != OP386_XOR_LCONST {
            break
        }
        let c = aux_int_to_int32(y.aux_int)
        let l = y.args[0]
        if l.op != OP386_MOV_LLOAD or aux_int_to_int32(l.aux_int) != off or aux_to_sym(l.aux) != sym {
            break
        }
        let mem = l.args[1]
        if ptr != l.args[0] or mem != v_2 or not (y.uses == 1 and l.uses == 1 and clobber(y, l)) {
            break
        }
        v.reset(OP386_XOR_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_lstoreconst cmd/compile/internal/ssa.rewriteValue386_Op386MOVLstoreconst
function rewrite_value386_op386_mov_lstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not sc.can_add32(off) {
            break
        }
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and sc.can_add32(off) and (ptr.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movs_dconst cmd/compile/internal/ssa.rewriteValue386_Op386MOVSDconst
function rewrite_value386_op386_movs_dconst(mutable v: &Value) -> boolean {
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_float64(v.aux_int)
        if not config.ctxt_field.flag_shared {
            break
        }
        v.reset(OP386_MOVS_DCONST2)
        let mutable v0 = b.new_value0(v.pos, OP386_MOVS_DCONST1, typ.u_int32)
        v0.aux_int = float64_to_aux_int(c)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movs_dload cmd/compile/internal/ssa.rewriteValue386_Op386MOVSDload
function rewrite_value386_op386_movs_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOVS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOVS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movs_dstore cmd/compile/internal/ssa.rewriteValue386_Op386MOVSDstore
function rewrite_value386_op386_movs_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOVS_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOVS_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movs_sconst cmd/compile/internal/ssa.rewriteValue386_Op386MOVSSconst
function rewrite_value386_op386_movs_sconst(mutable v: &Value) -> boolean {
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let c = aux_int_to_float32(v.aux_int)
        if not config.ctxt_field.flag_shared {
            break
        }
        v.reset(OP386_MOVS_SCONST2)
        let mutable v0 = b.new_value0(v.pos, OP386_MOVS_SCONST1, typ.u_int32)
        v0.aux_int = float32_to_aux_int(c)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movs_sload cmd/compile/internal/ssa.rewriteValue386_Op386MOVSSload
function rewrite_value386_op386_movs_sload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOVS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOVS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movs_sstore cmd/compile/internal/ssa.rewriteValue386_Op386MOVSSstore
function rewrite_value386_op386_movs_sstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOVS_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOVS_SSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movwlsx cmd/compile/internal/ssa.rewriteValue386_Op386MOVWLSX
function rewrite_value386_op386_movwlsx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP386_MOV_WLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP386_MOVWLS_XLOAD, v.type)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        if not (c & 0x8000 == 0) {
            break
        }
        v.reset(OP386_AND_LCONST)
        v.aux_int = int32_to_aux_int(c & 0x7fff)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movwls_xload cmd/compile/internal/ssa.rewriteValue386_Op386MOVWLSXload
function rewrite_value386_op386_movwls_xload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_WSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP386_MOVWLSX)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOVWLS_XLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int16 as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_movwlzx cmd/compile/internal/ssa.rewriteValue386_Op386MOVWLZX
function rewrite_value386_op386_movwlzx(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if x.op != OP386_MOV_WLOAD {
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
        let mutable v0 = b.new_value0(x.pos, OP386_MOV_WLOAD, v.type)
        v.copy_of(v0)
        v0.aux_int = int32_to_aux_int(off)
        v0.aux = sym_to_aux(sym)
        v0.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP386_AND_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP386_AND_LCONST)
        v.aux_int = int32_to_aux_int(c & 0xffff)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_wload cmd/compile/internal/ssa.rewriteValue386_Op386MOVWload
function rewrite_value386_op386_mov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_WSTORE {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let x = v_1.args[1]
        let ptr2 = v_1.args[0]
        if not (sym == sym2 and off == off2 and is_same_ptr(ptr, ptr2)) {
            break
        }
        v.reset(OP386_MOVWLZX)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int32)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_wstore cmd/compile/internal/ssa.rewriteValue386_Op386MOVWstore
function rewrite_value386_op386_mov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOVWLSX {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP386_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOVWLZX {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP386_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let mem = v_2
        v.reset(OP386_MOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(c, off))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mov_wstoreconst cmd/compile/internal/ssa.rewriteValue386_Op386MOVWstoreconst
function rewrite_value386_op386_mov_wstoreconst(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let s = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not sc.can_add32(off) {
            break
        }
        v.reset(OP386_MOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let sc = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and sc.can_add32(off) and (ptr.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(sc.add_offset32(off))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mull cmd/compile/internal/ssa.rewriteValue386_Op386MULL
function rewrite_value386_op386_mull(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP386_MUL_LCONST)
                v.aux_int = int32_to_aux_int(c)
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
                let l = v_1
                if l.op != OP386_MOV_LLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_MUL_LLOAD)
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

//go:linkname rewrite_value386_op386_mul_lconst cmd/compile/internal/ssa.rewriteValue386_Op386MULLconst
function rewrite_value386_op386_mul_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MUL_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP386_MUL_LCONST)
        v.aux_int = int32_to_aux_int(c * d)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != -9 {
            break
        }
        let x = v_0
        v.reset(OP386_NEGL)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL8, v.type)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != -5 {
            break
        }
        let x = v_0
        v.reset(OP386_NEGL)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL4, v.type)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != -3 {
            break
        }
        let x = v_0
        v.reset(OP386_NEGL)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL2, v.type)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != -1 {
            break
        }
        let x = v_0
        v.reset(OP386_NEGL)
        v.add_arg(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 1 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 3 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL2)
        v.add_arg2(x, x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 5 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL4)
        v.add_arg2(x, x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 7 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL2)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL2, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 9 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        v.add_arg2(x, x)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 11 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL2)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL4, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 13 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL4)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL2, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 19 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL2)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL8, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 21 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL4)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL4, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 25 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL2, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 27 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL2, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(v0, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 37 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL4)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL8, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 41 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL4, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 45 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL4, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(v0, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 73 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL8, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if aux_int_to_int32(v.aux_int) != 81 {
            break
        }
        let x = v_0
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL8, v.type)
        v0.add_arg2(x, x)
        v.add_arg2(v0, v0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (is_power_of_two(c + 1) and c >= 15) {
            break
        }
        v.reset(OP386_SUBL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHL_LCONST, v.type)
        v0.aux_int = int32_to_aux_int(log32(c + 1) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (is_power_of_two(c - 1) and c >= 17) {
            break
        }
        v.reset(OP386_LEAL1)
        let mutable v0 = b.new_value0(v.pos, OP386_SHL_LCONST, v.type)
        v0.aux_int = int32_to_aux_int(log32(c - 1) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (is_power_of_two(c - 2) and c >= 34) {
            break
        }
        v.reset(OP386_LEAL2)
        let mutable v0 = b.new_value0(v.pos, OP386_SHL_LCONST, v.type)
        v0.aux_int = int32_to_aux_int(log32(c - 2) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (is_power_of_two(c - 4) and c >= 68) {
            break
        }
        v.reset(OP386_LEAL4)
        let mutable v0 = b.new_value0(v.pos, OP386_SHL_LCONST, v.type)
        v0.aux_int = int32_to_aux_int(log32(c - 4) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (is_power_of_two(c - 8) and c >= 136) {
            break
        }
        v.reset(OP386_LEAL8)
        let mutable v0 = b.new_value0(v.pos, OP386_SHL_LCONST, v.type)
        v0.aux_int = int32_to_aux_int(log32(c - 8) as int32)
        v0.add_arg(x)
        v.add_arg2(v0, x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c % 3 == 0 and is_power_of_two(c / 3)) {
            break
        }
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(log32(c / 3) as int32)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL2, v.type)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c % 5 == 0 and is_power_of_two(c / 5)) {
            break
        }
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(log32(c / 5) as int32)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL4, v.type)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c % 9 == 0 and is_power_of_two(c / 9)) {
            break
        }
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(log32(c / 9) as int32)
        let mutable v0 = b.new_value0(v.pos, OP386_LEAL8, v.type)
        v0.add_arg2(x, x)
        v.add_arg(v0)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c * d)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mul_lload cmd/compile/internal/ssa.rewriteValue386_Op386MULLload
function rewrite_value386_op386_mul_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MUL_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MUL_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mulsd cmd/compile/internal/ssa.rewriteValue386_Op386MULSD
function rewrite_value386_op386_mulsd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let l = v_1
                if l.op != OP386_MOVS_DLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_MULS_DLOAD)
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

//go:linkname rewrite_value386_op386_muls_dload cmd/compile/internal/ssa.rewriteValue386_Op386MULSDload
function rewrite_value386_op386_muls_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MULS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MULS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_mulss cmd/compile/internal/ssa.rewriteValue386_Op386MULSS
function rewrite_value386_op386_mulss(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                let l = v_1
                if l.op != OP386_MOVS_SLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_MULS_SLOAD)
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

//go:linkname rewrite_value386_op386_muls_sload cmd/compile/internal/ssa.rewriteValue386_Op386MULSSload
function rewrite_value386_op386_muls_sload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_MULS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_MULS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_negl cmd/compile/internal/ssa.rewriteValue386_Op386NEGL
function rewrite_value386_op386_negl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(-c)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_notl cmd/compile/internal/ssa.rewriteValue386_Op386NOTL
function rewrite_value386_op386_notl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(~c)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_orl cmd/compile/internal/ssa.rewriteValue386_Op386ORL
function rewrite_value386_op386_orl(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP386_OR_LCONST)
                v.aux_int = int32_to_aux_int(c)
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
                let l = v_1
                if l.op != OP386_MOV_LLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_OR_LLOAD)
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
        let x = v_0
        if x != v_1 {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_or_lconst cmd/compile/internal/ssa.rewriteValue386_Op386ORLconst
function rewrite_value386_op386_or_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if not (c == -1) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c | d)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_or_lconstmodify cmd/compile/internal/ssa.rewriteValue386_Op386ORLconstmodify
function rewrite_value386_op386_or_lconstmodify(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not valoff1.can_add32(off2) {
            break
        }
        v.reset(OP386_OR_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (valoff1.can_add32(off2) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_OR_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_or_lload cmd/compile/internal/ssa.rewriteValue386_Op386ORLload
function rewrite_value386_op386_or_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_OR_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_OR_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_or_lmodify cmd/compile/internal/ssa.rewriteValue386_Op386ORLmodify
function rewrite_value386_op386_or_lmodify(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_OR_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_OR_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_rolb cmd/compile/internal/ssa.rewriteValue386_Op386ROLB
function rewrite_value386_op386_rolb(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_ROL_BCONST)
        v.aux_int = int8_to_aux_int((c & 7) as int8)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_rol_bconst cmd/compile/internal/ssa.rewriteValue386_Op386ROLBconst
function rewrite_value386_op386_rol_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_roll cmd/compile/internal/ssa.rewriteValue386_Op386ROLL
function rewrite_value386_op386_roll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_ROL_LCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_rol_lconst cmd/compile/internal/ssa.rewriteValue386_Op386ROLLconst
function rewrite_value386_op386_rol_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_rolw cmd/compile/internal/ssa.rewriteValue386_Op386ROLW
function rewrite_value386_op386_rolw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_ROL_WCONST)
        v.aux_int = int16_to_aux_int((c & 15) as int16)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_rol_wconst cmd/compile/internal/ssa.rewriteValue386_Op386ROLWconst
function rewrite_value386_op386_rol_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int16(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sarb cmd/compile/internal/ssa.rewriteValue386_Op386SARB
function rewrite_value386_op386_sarb(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SAR_BCONST)
        v.aux_int = int8_to_aux_int(min((c & 31) as int64, 7) as int8)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sar_bconst cmd/compile/internal/ssa.rewriteValue386_Op386SARBconst
function rewrite_value386_op386_sar_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int8(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(d >> (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sarl cmd/compile/internal/ssa.rewriteValue386_Op386SARL
function rewrite_value386_op386_sarl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SAR_LCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP386_AND_LCONST or aux_int_to_int32(v_1.aux_int) != 31 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP386_SARL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sar_lconst cmd/compile/internal/ssa.rewriteValue386_Op386SARLconst
function rewrite_value386_op386_sar_lconst(mutable v: &Value) -> boolean {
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
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(d >> (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sarw cmd/compile/internal/ssa.rewriteValue386_Op386SARW
function rewrite_value386_op386_sarw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SAR_WCONST)
        v.aux_int = int16_to_aux_int(min((c & 31) as int64, 15) as int16)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sar_wconst cmd/compile/internal/ssa.rewriteValue386_Op386SARWconst
function rewrite_value386_op386_sar_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int16(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int16(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(d >> (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sbbl cmd/compile/internal/ssa.rewriteValue386_Op386SBBL
function rewrite_value386_op386_sbbl(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        let f = v_2
        v.reset(OP386_SBB_LCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg2(x, f)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sbb_lcarrymask cmd/compile/internal/ssa.rewriteValue386_Op386SBBLcarrymask
function rewrite_value386_op386_sbb_lcarrymask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(-1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(-1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_seta cmd/compile/internal/ssa.rewriteValue386_Op386SETA
function rewrite_value386_op386_seta(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETB)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setae cmd/compile/internal/ssa.rewriteValue386_Op386SETAE
function rewrite_value386_op386_setae(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETBE)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setb cmd/compile/internal/ssa.rewriteValue386_Op386SETB
function rewrite_value386_op386_setb(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETA)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setbe cmd/compile/internal/ssa.rewriteValue386_Op386SETBE
function rewrite_value386_op386_setbe(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETAE)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_seteq cmd/compile/internal/ssa.rewriteValue386_Op386SETEQ
function rewrite_value386_op386_seteq(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETEQ)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setg cmd/compile/internal/ssa.rewriteValue386_Op386SETG
function rewrite_value386_op386_setg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETL)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setge cmd/compile/internal/ssa.rewriteValue386_Op386SETGE
function rewrite_value386_op386_setge(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETLE)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setl cmd/compile/internal/ssa.rewriteValue386_Op386SETL
function rewrite_value386_op386_setl(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setle cmd/compile/internal/ssa.rewriteValue386_Op386SETLE
function rewrite_value386_op386_setle(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETGE)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_setne cmd/compile/internal/ssa.rewriteValue386_Op386SETNE
function rewrite_value386_op386_setne(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP386_INVERT_FLAGS {
            break
        }
        let x = v_0.args[0]
        v.reset(OP386_SETNE)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_EQ {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_LT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_ULT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    loop {
        if v_0.op != OP386_FLAG_GT_UGT {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shll cmd/compile/internal/ssa.rewriteValue386_Op386SHLL
function rewrite_value386_op386_shll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP386_AND_LCONST or aux_int_to_int32(v_1.aux_int) != 31 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP386_SHLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shl_lconst cmd/compile/internal/ssa.rewriteValue386_Op386SHLLconst
function rewrite_value386_op386_shl_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shrb cmd/compile/internal/ssa.rewriteValue386_Op386SHRB
function rewrite_value386_op386_shrb(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c & 31 < 8) {
            break
        }
        v.reset(OP386_SHR_BCONST)
        v.aux_int = int8_to_aux_int((c & 31) as int8)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c & 31 >= 8) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shr_bconst cmd/compile/internal/ssa.rewriteValue386_Op386SHRBconst
function rewrite_value386_op386_shr_bconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int8(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shrl cmd/compile/internal/ssa.rewriteValue386_Op386SHRL
function rewrite_value386_op386_shrl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SHR_LCONST)
        v.aux_int = int32_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP386_AND_LCONST or aux_int_to_int32(v_1.aux_int) != 31 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP386_SHRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shr_lconst cmd/compile/internal/ssa.rewriteValue386_Op386SHRLconst
function rewrite_value386_op386_shr_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int32(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shrw cmd/compile/internal/ssa.rewriteValue386_Op386SHRW
function rewrite_value386_op386_shrw(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c & 31 < 16) {
            break
        }
        v.reset(OP386_SHR_WCONST)
        v.aux_int = int16_to_aux_int((c & 31) as int16)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        if not (c & 31 >= 16) {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_shr_wconst cmd/compile/internal/ssa.rewriteValue386_Op386SHRWconst
function rewrite_value386_op386_shr_wconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int16(v.aux_int) != 0 {
            break
        }
        let x = v_0
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_subl cmd/compile/internal/ssa.rewriteValue386_Op386SUBL
function rewrite_value386_op386_subl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SUB_LCONST)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_0.aux_int)
        let x = v_1
        v.reset(OP386_NEGL)
        let mutable v0 = b.new_value0(v.pos, OP386_SUB_LCONST, v.type)
        v0.aux_int = int32_to_aux_int(c)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOV_LLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
            break
        }
        v.reset(OP386_SUB_LLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sub_lcarry cmd/compile/internal/ssa.rewriteValue386_Op386SUBLcarry
function rewrite_value386_op386_sub_lcarry(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP386_MOV_LCONST {
            break
        }
        let c = aux_int_to_int32(v_1.aux_int)
        v.reset(OP386_SUB_LCONSTCARRY)
        v.aux_int = int32_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sub_lconst cmd/compile/internal/ssa.rewriteValue386_Op386SUBLconst
function rewrite_value386_op386_sub_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        v.reset(OP386_ADD_LCONST)
        v.aux_int = int32_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value386_op386_sub_lload cmd/compile/internal/ssa.rewriteValue386_Op386SUBLload
function rewrite_value386_op386_sub_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_SUB_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_SUB_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_sub_lmodify cmd/compile/internal/ssa.rewriteValue386_Op386SUBLmodify
function rewrite_value386_op386_sub_lmodify(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_SUB_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_SUB_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_subsd cmd/compile/internal/ssa.rewriteValue386_Op386SUBSD
function rewrite_value386_op386_subsd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOVS_DLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
            break
        }
        v.reset(OP386_SUBS_DLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_subs_dload cmd/compile/internal/ssa.rewriteValue386_Op386SUBSDload
function rewrite_value386_op386_subs_dload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_SUBS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_SUBS_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_subss cmd/compile/internal/ssa.rewriteValue386_Op386SUBSS
function rewrite_value386_op386_subss(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let l = v_1
        if l.op != OP386_MOVS_SLOAD {
            break
        }
        let off = aux_int_to_int32(l.aux_int)
        let sym = aux_to_sym(l.aux)
        let mem = l.args[1]
        let ptr = l.args[0]
        if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
            break
        }
        v.reset(OP386_SUBS_SLOAD)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(x, ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_subs_sload cmd/compile/internal/ssa.rewriteValue386_Op386SUBSSload
function rewrite_value386_op386_subs_sload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_SUBS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_SUBS_SLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_xorl cmd/compile/internal/ssa.rewriteValue386_Op386XORL
function rewrite_value386_op386_xorl(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP386_MOV_LCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int32(v_1.aux_int)
                v.reset(OP386_XOR_LCONST)
                v.aux_int = int32_to_aux_int(c)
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
                let l = v_1
                if l.op != OP386_MOV_LLOAD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let off = aux_int_to_int32(l.aux_int)
                let sym = aux_to_sym(l.aux)
                let mem = l.args[1]
                let ptr = l.args[0]
                if not (can_merge_load_clobber(v, l, x) and clobber(l)) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP386_XOR_LLOAD)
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
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_xor_lconst cmd/compile/internal/ssa.rewriteValue386_Op386XORLconst
function rewrite_value386_op386_xor_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_XOR_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP386_XOR_LCONST)
        v.aux_int = int32_to_aux_int(c ^ d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        let x = v_0
        if not (c == 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let c = aux_int_to_int32(v.aux_int)
        if v_0.op != OP386_MOV_LCONST {
            break
        }
        let d = aux_int_to_int32(v_0.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c ^ d)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_xor_lconstmodify cmd/compile/internal/ssa.rewriteValue386_Op386XORLconstmodify
function rewrite_value386_op386_xor_lconstmodify(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let mem = v_1
        if not valoff1.can_add32(off2) {
            break
        }
        v.reset(OP386_XOR_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(sym)
        v.add_arg2(base, mem)
        return true
    }
    loop {
        let valoff1 = aux_int_to_val_and_off(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let mem = v_1
        if not (valoff1.can_add32(off2) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_XOR_LCONSTMODIFY)
        v.aux_int = val_and_off_to_aux_int(valoff1.add_offset32(off2))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_xor_lload cmd/compile/internal/ssa.rewriteValue386_Op386XORLload
function rewrite_value386_op386_xor_lload(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let base = v_1.args[0]
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_XOR_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(val, base, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        let val = v_0
        if v_1.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_1.aux_int)
        let sym2 = aux_to_sym(v_1.aux)
        let base = v_1.args[0]
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_XOR_LLOAD)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(val, base, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op386_xor_lmodify cmd/compile/internal/ssa.rewriteValue386_Op386XORLmodify
function rewrite_value386_op386_xor_lmodify(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP386_ADD_LCONST {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not is32_bit((off1 as int64) + (off2 as int64)) {
            break
        }
        v.reset(OP386_XOR_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(sym)
        v.add_arg3(base, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP386_LEAL {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let base = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + (off2 as int64)) and can_merge_sym(sym1, sym2) and (base.op != OP_SB or not config.ctxt_field.flag_shared)) {
            break
        }
        v.reset(OP386_XOR_LMODIFY)
        v.aux_int = int32_to_aux_int(off1 + off2)
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(base, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_addr cmd/compile/internal/ssa.rewriteValue386_OpAddr
function rewrite_value386_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP386_LEAL)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value386_op_bswap16 cmd/compile/internal/ssa.rewriteValue386_OpBswap16
function rewrite_value386_op_bswap16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP386_ROL_WCONST)
        v.aux_int = int16_to_aux_int(8)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value386_op_const16 cmd/compile/internal/ssa.rewriteValue386_OpConst16
function rewrite_value386_op_const16(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_int16(v.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        return true
    }
}

//go:linkname rewrite_value386_op_const8 cmd/compile/internal/ssa.rewriteValue386_OpConst8
function rewrite_value386_op_const8(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_int8(v.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        return true
    }
}

//go:linkname rewrite_value386_op_const_bool cmd/compile/internal/ssa.rewriteValue386_OpConstBool
function rewrite_value386_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let c = aux_int_to_bool(v.aux_int)
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(b2i32(c))
        return true
    }
}

//go:linkname rewrite_value386_op_const_nil cmd/compile/internal/ssa.rewriteValue386_OpConstNil
function rewrite_value386_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP386_MOV_LCONST)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value386_op_ctz16 cmd/compile/internal/ssa.rewriteValue386_OpCtz16
function rewrite_value386_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP386_BSFL)
        let mutable v0 = b.new_value0(v.pos, OP386_OR_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0x10000)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_ctz8 cmd/compile/internal/ssa.rewriteValue386_OpCtz8
function rewrite_value386_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP386_BSFL)
        let mutable v0 = b.new_value0(v.pos, OP386_OR_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0x100)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_div8 cmd/compile/internal/ssa.rewriteValue386_OpDiv8
function rewrite_value386_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_DIVW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO16, typ.int16)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO16, typ.int16)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value386_op_div8u cmd/compile/internal/ssa.rewriteValue386_OpDiv8u
function rewrite_value386_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_DIVWU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO16, typ.u_int16)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO16, typ.u_int16)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value386_op_eq16 cmd/compile/internal/ssa.rewriteValue386_OpEq16
function rewrite_value386_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQ)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_eq32 cmd/compile/internal/ssa.rewriteValue386_OpEq32
function rewrite_value386_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQ)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_eq32_f cmd/compile/internal/ssa.rewriteValue386_OpEq32F
function rewrite_value386_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISS, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_eq64_f cmd/compile/internal/ssa.rewriteValue386_OpEq64F
function rewrite_value386_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_eq8 cmd/compile/internal/ssa.rewriteValue386_OpEq8
function rewrite_value386_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQ)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_eq_b cmd/compile/internal/ssa.rewriteValue386_OpEqB
function rewrite_value386_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQ)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_eq_ptr cmd/compile/internal/ssa.rewriteValue386_OpEqPtr
function rewrite_value386_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETEQ)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_is_in_bounds cmd/compile/internal/ssa.rewriteValue386_OpIsInBounds
function rewrite_value386_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP386_SETB)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_is_non_nil cmd/compile/internal/ssa.rewriteValue386_OpIsNonNil
function rewrite_value386_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let p = v_0
        v.reset(OP386_SETNE)
        let mutable v0 = b.new_value0(v.pos, OP386_TESTL, types::type_flags)
        v0.add_arg2(p, p)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValue386_OpIsSliceInBounds
function rewrite_value386_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP386_SETBE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(idx, len)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq16 cmd/compile/internal/ssa.rewriteValue386_OpLeq16
function rewrite_value386_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETLE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq16_u cmd/compile/internal/ssa.rewriteValue386_OpLeq16U
function rewrite_value386_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETBE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq32 cmd/compile/internal/ssa.rewriteValue386_OpLeq32
function rewrite_value386_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETLE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq32_f cmd/compile/internal/ssa.rewriteValue386_OpLeq32F
function rewrite_value386_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETGEF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISS, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq32_u cmd/compile/internal/ssa.rewriteValue386_OpLeq32U
function rewrite_value386_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETBE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq64_f cmd/compile/internal/ssa.rewriteValue386_OpLeq64F
function rewrite_value386_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETGEF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISD, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq8 cmd/compile/internal/ssa.rewriteValue386_OpLeq8
function rewrite_value386_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETLE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_leq8_u cmd/compile/internal/ssa.rewriteValue386_OpLeq8U
function rewrite_value386_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETBE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less16 cmd/compile/internal/ssa.rewriteValue386_OpLess16
function rewrite_value386_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETL)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less16_u cmd/compile/internal/ssa.rewriteValue386_OpLess16U
function rewrite_value386_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETB)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less32 cmd/compile/internal/ssa.rewriteValue386_OpLess32
function rewrite_value386_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETL)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less32_f cmd/compile/internal/ssa.rewriteValue386_OpLess32F
function rewrite_value386_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETGF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISS, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less32_u cmd/compile/internal/ssa.rewriteValue386_OpLess32U
function rewrite_value386_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETB)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less64_f cmd/compile/internal/ssa.rewriteValue386_OpLess64F
function rewrite_value386_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETGF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISD, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less8 cmd/compile/internal/ssa.rewriteValue386_OpLess8
function rewrite_value386_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETL)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_less8_u cmd/compile/internal/ssa.rewriteValue386_OpLess8U
function rewrite_value386_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETB)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_load cmd/compile/internal/ssa.rewriteValue386_OpLoad
function rewrite_value386_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not (is32_bit_int(t) or is_ptr(t)) {
            break
        }
        v.reset(OP386_MOV_LLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let t = v.type
        let ptr = v_0
        let mem = v_1
        if not is16_bit_int(t) {
            break
        }
        v.reset(OP386_MOV_WLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not (t.is_boolean() or is8_bit_int(t)) {
            break
        }
        v.reset(OP386_MOV_BLOAD)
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
        v.reset(OP386_MOVS_SLOAD)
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
        v.reset(OP386_MOVS_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_local_addr cmd/compile/internal/ssa.rewriteValue386_OpLocalAddr
function rewrite_value386_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP386_LEAL)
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
        v.reset(OP386_LEAL)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh16x16 cmd/compile/internal/ssa.rewriteValue386_OpLsh16x16
function rewrite_value386_op_lsh16x16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v2.aux_int = int16_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh16x32 cmd/compile/internal/ssa.rewriteValue386_OpLsh16x32
function rewrite_value386_op_lsh16x32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh16x64 cmd/compile/internal/ssa.rewriteValue386_OpLsh16x64
function rewrite_value386_op_lsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 16) {
            break
        }
        v.reset(OP_CONST16)
        v.aux_int = int16_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh16x8 cmd/compile/internal/ssa.rewriteValue386_OpLsh16x8
function rewrite_value386_op_lsh16x8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v2.aux_int = int8_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh32x16 cmd/compile/internal/ssa.rewriteValue386_OpLsh32x16
function rewrite_value386_op_lsh32x16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v2.aux_int = int16_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh32x32 cmd/compile/internal/ssa.rewriteValue386_OpLsh32x32
function rewrite_value386_op_lsh32x32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh32x64 cmd/compile/internal/ssa.rewriteValue386_OpLsh32x64
function rewrite_value386_op_lsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh32x8 cmd/compile/internal/ssa.rewriteValue386_OpLsh32x8
function rewrite_value386_op_lsh32x8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v2.aux_int = int8_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh8x16 cmd/compile/internal/ssa.rewriteValue386_OpLsh8x16
function rewrite_value386_op_lsh8x16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v2.aux_int = int16_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh8x32 cmd/compile/internal/ssa.rewriteValue386_OpLsh8x32
function rewrite_value386_op_lsh8x32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh8x64 cmd/compile/internal/ssa.rewriteValue386_OpLsh8x64
function rewrite_value386_op_lsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP386_SHL_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 8) {
            break
        }
        v.reset(OP_CONST8)
        v.aux_int = int8_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_lsh8x8 cmd/compile/internal/ssa.rewriteValue386_OpLsh8x8
function rewrite_value386_op_lsh8x8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v2.aux_int = int8_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHLL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_mod8 cmd/compile/internal/ssa.rewriteValue386_OpMod8
function rewrite_value386_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_MODW)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO16, typ.int16)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO16, typ.int16)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value386_op_mod8u cmd/compile/internal/ssa.rewriteValue386_OpMod8u
function rewrite_value386_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_MODWU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO16, typ.u_int16)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO16, typ.u_int16)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value386_op_move cmd/compile/internal/ssa.rewriteValue386_OpMove
function rewrite_value386_op_move(mutable v: &Value) -> boolean {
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
        v.reset(OP386_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_BLOAD, typ.u_int8)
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
        v.reset(OP386_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_WLOAD, typ.u_int16)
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
        v.reset(OP386_MOV_LSTORE)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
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
        v.reset(OP386_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_BLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_WLOAD, typ.u_int16)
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
        v.reset(OP386_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_BLOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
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
        v.reset(OP386_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_WLOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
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
        v.reset(OP386_MOV_LSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP386_MOV_LSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 8 and s % 4 != 0) {
            break
        }
        v.reset(OP_MOVE)
        v.aux_int = int64_to_aux_int(s - s % 4)
        let mutable v0 = b.new_value0(v.pos, OP386_ADD_LCONST, dst.type)
        v0.aux_int = int32_to_aux_int((s % 4) as int32)
        v0.add_arg(dst)
        let mutable v1 = b.new_value0(v.pos, OP386_ADD_LCONST, src.type)
        v1.aux_int = int32_to_aux_int((s % 4) as int32)
        v1.add_arg(src)
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_LSTORE, types::type_mem)
        let mutable v3 = b.new_value0(v.pos, OP386_MOV_LLOAD, typ.u_int32)
        v3.add_arg2(src, mem)
        v2.add_arg3(dst, v3, mem)
        v.add_arg3(v0, v1, v2)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 8 and s <= 4 * 128 and s % 4 == 0 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP386_DUFFCOPY)
        v.aux_int = int64_to_aux_int(10 * (128 - s / 4))
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s > 4 * 128 and s % 4 == 0 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP386_REPMOVSL)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int((s / 4) as int32)
        v.add_arg4(dst, src, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_neg32_f cmd/compile/internal/ssa.rewriteValue386_OpNeg32F
function rewrite_value386_op_neg32_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP386_PXOR)
        let mutable v0 = b.new_value0(v.pos, OP386_MOVS_SCONST, typ.float32)
        v0.aux_int = float32_to_aux_int(math::copysign(0, -1) as float32)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neg64_f cmd/compile/internal/ssa.rewriteValue386_OpNeg64F
function rewrite_value386_op_neg64_f(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP386_PXOR)
        let mutable v0 = b.new_value0(v.pos, OP386_MOVS_DCONST, typ.float64)
        v0.aux_int = float64_to_aux_int(math::copysign(0, -1))
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq16 cmd/compile/internal/ssa.rewriteValue386_OpNeq16
function rewrite_value386_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPW, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq32 cmd/compile/internal/ssa.rewriteValue386_OpNeq32
function rewrite_value386_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq32_f cmd/compile/internal/ssa.rewriteValue386_OpNeq32F
function rewrite_value386_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNEF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISS, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq64_f cmd/compile/internal/ssa.rewriteValue386_OpNeq64F
function rewrite_value386_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNEF)
        let mutable v0 = b.new_value0(v.pos, OP386_UCOMISD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq8 cmd/compile/internal/ssa.rewriteValue386_OpNeq8
function rewrite_value386_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq_b cmd/compile/internal/ssa.rewriteValue386_OpNeqB
function rewrite_value386_op_neq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPB, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_neq_ptr cmd/compile/internal/ssa.rewriteValue386_OpNeqPtr
function rewrite_value386_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP386_SETNE)
        let mutable v0 = b.new_value0(v.pos, OP386_CMPL, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_not cmd/compile/internal/ssa.rewriteValue386_OpNot
function rewrite_value386_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP386_XOR_LCONST)
        v.aux_int = int32_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value386_op_off_ptr cmd/compile/internal/ssa.rewriteValue386_OpOffPtr
function rewrite_value386_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP386_ADD_LCONST)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
}

//go:linkname rewrite_value386_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValue386_OpRsh16Ux16
function rewrite_value386_op_rsh16_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v2.aux_int = int16_to_aux_int(16)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRW)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValue386_OpRsh16Ux32
function rewrite_value386_op_rsh16_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(16)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRW)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValue386_OpRsh16Ux64
function rewrite_value386_op_rsh16_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP386_SHR_WCONST)
        v.aux_int = int16_to_aux_int(c as int16)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 16) {
            break
        }
        v.reset(OP_CONST16)
        v.aux_int = int16_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValue386_OpRsh16Ux8
function rewrite_value386_op_rsh16_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRW, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v2.aux_int = int8_to_aux_int(16)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRW)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16x16 cmd/compile/internal/ssa.rewriteValue386_OpRsh16x16
function rewrite_value386_op_rsh16x16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v3.aux_int = int16_to_aux_int(16)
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
        v.reset(OP386_SARW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16x32 cmd/compile/internal/ssa.rewriteValue386_OpRsh16x32
function rewrite_value386_op_rsh16x32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(16)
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
        v.reset(OP386_SARW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16x64 cmd/compile/internal/ssa.rewriteValue386_OpRsh16x64
function rewrite_value386_op_rsh16x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 16) {
            break
        }
        v.reset(OP386_SAR_WCONST)
        v.aux_int = int16_to_aux_int(c as int16)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 16) {
            break
        }
        v.reset(OP386_SAR_WCONST)
        v.aux_int = int16_to_aux_int(15)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh16x8 cmd/compile/internal/ssa.rewriteValue386_OpRsh16x8
function rewrite_value386_op_rsh16x8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARW)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v3.aux_int = int8_to_aux_int(16)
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
        v.reset(OP386_SARW)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValue386_OpRsh32Ux16
function rewrite_value386_op_rsh32_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v2.aux_int = int16_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValue386_OpRsh32Ux32
function rewrite_value386_op_rsh32_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValue386_OpRsh32Ux64
function rewrite_value386_op_rsh32_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP386_SHR_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP_CONST32)
        v.aux_int = int32_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValue386_OpRsh32Ux8
function rewrite_value386_op_rsh32_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v2.aux_int = int8_to_aux_int(32)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRL)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32x16 cmd/compile/internal/ssa.rewriteValue386_OpRsh32x16
function rewrite_value386_op_rsh32x16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARL)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v3.aux_int = int16_to_aux_int(32)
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
        v.reset(OP386_SARL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32x32 cmd/compile/internal/ssa.rewriteValue386_OpRsh32x32
function rewrite_value386_op_rsh32x32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARL)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(32)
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
        v.reset(OP386_SARL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32x64 cmd/compile/internal/ssa.rewriteValue386_OpRsh32x64
function rewrite_value386_op_rsh32x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 32) {
            break
        }
        v.reset(OP386_SAR_LCONST)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP386_SAR_LCONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh32x8 cmd/compile/internal/ssa.rewriteValue386_OpRsh32x8
function rewrite_value386_op_rsh32x8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARL)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v3.aux_int = int8_to_aux_int(32)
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
        v.reset(OP386_SARL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValue386_OpRsh8Ux16
function rewrite_value386_op_rsh8_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRB, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v2.aux_int = int16_to_aux_int(8)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRB)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValue386_OpRsh8Ux32
function rewrite_value386_op_rsh8_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRB, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v2.aux_int = int32_to_aux_int(8)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRB)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValue386_OpRsh8Ux64
function rewrite_value386_op_rsh8_ux64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP386_SHR_BCONST)
        v.aux_int = int8_to_aux_int(c as int8)
        v.add_arg(x)
        return true
    }
    loop {
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 8) {
            break
        }
        v.reset(OP_CONST8)
        v.aux_int = int8_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValue386_OpRsh8Ux8
function rewrite_value386_op_rsh8_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_ANDL)
        let mutable v0 = b.new_value0(v.pos, OP386_SHRB, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v2 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v2.aux_int = int8_to_aux_int(8)
        v2.add_arg(y)
        v1.add_arg(v2)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not shift_is_bounded(v) {
            break
        }
        v.reset(OP386_SHRB)
        v.type = t
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8x16 cmd/compile/internal/ssa.rewriteValue386_OpRsh8x16
function rewrite_value386_op_rsh8x16(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARB)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_WCONST, types::type_flags)
        v3.aux_int = int16_to_aux_int(8)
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
        v.reset(OP386_SARB)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8x32 cmd/compile/internal/ssa.rewriteValue386_OpRsh8x32
function rewrite_value386_op_rsh8x32(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARB)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v3.aux_int = int32_to_aux_int(8)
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
        v.reset(OP386_SARB)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8x64 cmd/compile/internal/ssa.rewriteValue386_OpRsh8x64
function rewrite_value386_op_rsh8x64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 < 8) {
            break
        }
        v.reset(OP386_SAR_BCONST)
        v.aux_int = int8_to_aux_int(c as int8)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_CONST64 {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 8) {
            break
        }
        v.reset(OP386_SAR_BCONST)
        v.aux_int = int8_to_aux_int(7)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_rsh8x8 cmd/compile/internal/ssa.rewriteValue386_OpRsh8x8
function rewrite_value386_op_rsh8x8(mutable v: &Value) -> boolean {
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
        v.reset(OP386_SARB)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP386_ORL, y.type)
        let mutable v1 = b.new_value0(v.pos, OP386_NOTL, y.type)
        let mutable v2 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, y.type)
        let mutable v3 = b.new_value0(v.pos, OP386_CMP_BCONST, types::type_flags)
        v3.aux_int = int8_to_aux_int(8)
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
        v.reset(OP386_SARB)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_select0 cmd/compile/internal/ssa.rewriteValue386_OpSelect0
function rewrite_value386_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL32UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_SELECT0)
        v.type = typ.u_int32
        let mutable v0 = b.new_value0(v.pos, OP386_MULLU, types::new_tuple(typ.u_int32, types::type_flags))
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_select1 cmd/compile/internal/ssa.rewriteValue386_OpSelect1
function rewrite_value386_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL32UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP386_SETO)
        let mutable v0 = b.new_value0(v.pos, OP_SELECT1, types::type_flags)
        let mutable v1 = b.new_value0(v.pos, OP386_MULLU, types::new_tuple(typ.u_int32, types::type_flags))
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_signmask cmd/compile/internal/ssa.rewriteValue386_OpSignmask
function rewrite_value386_op_signmask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP386_SAR_LCONST)
        v.aux_int = int32_to_aux_int(31)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value386_op_slicemask cmd/compile/internal/ssa.rewriteValue386_OpSlicemask
function rewrite_value386_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP386_SAR_LCONST)
        v.aux_int = int32_to_aux_int(31)
        let mutable v0 = b.new_value0(v.pos, OP386_NEGL, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value386_op_store cmd/compile/internal/ssa.rewriteValue386_OpStore
function rewrite_value386_op_store(mutable v: &Value) -> boolean {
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
        v.reset(OP386_MOVS_DSTORE)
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
        v.reset(OP386_MOVS_SSTORE)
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
        v.reset(OP386_MOV_LSTORE)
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
        v.reset(OP386_MOV_WSTORE)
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
        v.reset(OP386_MOV_BSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_zero cmd/compile/internal/ssa.rewriteValue386_OpZero
function rewrite_value386_op_zero(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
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
        let destptr = v_0
        let mem = v_1
        v.reset(OP386_MOV_BSTORECONST)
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
        v.reset(OP386_MOV_WSTORECONST)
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
        v.reset(OP386_MOV_LSTORECONST)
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
        v.reset(OP386_MOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 2))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_WSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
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
        v.reset(OP386_MOV_BSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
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
        v.reset(OP386_MOV_WSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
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
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 3))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        if not (s % 4 != 0 and s > 4) {
            break
        }
        v.reset(OP_ZERO)
        v.aux_int = int64_to_aux_int(s - s % 4)
        let mutable v0 = b.new_value0(v.pos, OP386_ADD_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int((s % 4) as int32)
        v0.add_arg(destptr)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v1.aux_int = val_and_off_to_aux_int(0)
        v1.add_arg2(destptr, mem)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
        v0.add_arg2(destptr, mem)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 12 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 8))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v1.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
        v1.add_arg2(destptr, mem)
        v0.add_arg2(destptr, v1)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let destptr = v_0
        let mem = v_1
        v.reset(OP386_MOV_LSTORECONST)
        v.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 12))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v0.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 8))
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v1.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 4))
        let mutable v2 = b.new_value0(v.pos, OP386_MOV_LSTORECONST, types::type_mem)
        v2.aux_int = val_and_off_to_aux_int(make_val_and_off(0, 0))
        v2.add_arg2(destptr, mem)
        v1.add_arg2(destptr, v2)
        v0.add_arg2(destptr, v1)
        v.add_arg2(destptr, v0)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        if not (s > 16 and s <= 4 * 128 and s % 4 == 0) {
            break
        }
        v.reset(OP386_DUFFZERO)
        v.aux_int = int64_to_aux_int(1 * (128 - s / 4))
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int(0)
        v.add_arg3(destptr, v0, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let destptr = v_0
        let mem = v_1
        if not (s > 4 * 128 and s % 4 == 0) {
            break
        }
        v.reset(OP386_REPSTOSL)
        let mutable v0 = b.new_value0(v.pos, OP386_MOV_LCONST, typ.u_int32)
        v0.aux_int = int32_to_aux_int((s / 4) as int32)
        let mutable v1 = b.new_value0(v.pos, OP386_MOV_LCONST, typ.u_int32)
        v1.aux_int = int32_to_aux_int(0)
        v.add_arg4(destptr, v0, v1, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value386_op_zeromask cmd/compile/internal/ssa.rewriteValue386_OpZeromask
function rewrite_value386_op_zeromask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP386_XOR_LCONST)
        v.aux_int = int32_to_aux_int(-1)
        let mutable v0 = b.new_value0(v.pos, OP386_SBB_LCARRYMASK, t)
        let mutable v1 = b.new_value0(v.pos, OP386_CMP_LCONST, types::type_flags)
        v1.aux_int = int32_to_aux_int(1)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_block386 cmd/compile/internal/ssa.rewriteBlock386
function rewrite_block386(mutable b: &Block) -> boolean {
    when b.kind is {
        BLOCK386_EQ => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_EQ, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK386_GE => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_LE, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK386_GT => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_LT, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK_IF => {
            while b.controls[0].op == OP386_SETL {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_LT, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETLE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_LE, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETG {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_GT, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETGE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_GE, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETEQ {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_EQ, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETNE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_NE, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETB {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_ULT, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETBE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_ULE, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETA {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_UGT, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETAE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_UGE, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETO {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_OS, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETGF {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_UGT, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETGEF {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_UGE, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETEQF {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_EQF, cmp)
                return true
            }
            while b.controls[0].op == OP386_SETNEF {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_NEF, cmp)
                return true
            }
            loop {
                let cond = b.controls[0]
                let mutable v0 = b.new_value0(cond.pos, OP386_TESTB, types::type_flags)
                v0.add_arg2(cond, cond)
                b.reset_with_control(BLOCK386_NE, v0)
                return true
            }
        }
        BLOCK386_LE => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_GE, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK386_LT => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_GT, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK386_NE => {
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETL {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETL or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_LT, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETLE {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETLE or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_LE, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETG {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETG or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_GT, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETGE {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETGE or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_GE, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETEQ {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETEQ or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_EQ, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETNE {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETNE or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_NE, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETB {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETB or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_ULT, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETBE {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETBE or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_ULE, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETA {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETA or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_UGT, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETAE {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETAE or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_UGE, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETO {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETO or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_OS, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETGF {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETGF or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_UGT, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETGEF {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETGEF or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_UGE, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETEQF {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETEQF or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_EQF, cmp)
                return true
            }
            while b.controls[0].op == OP386_TESTB {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP386_SETNEF {
                    break
                }
                let cmp = v_0_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP386_SETNEF or cmp != v_0_1.args[0] {
                    break
                }
                b.reset_with_control(BLOCK386_NEF, cmp)
                return true
            }
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_NE, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK386_UGE => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_ULE, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK386_UGT => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_ULT, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                return true
            }
        }
        BLOCK386_ULE => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_UGE, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK386_ULT => {
            while b.controls[0].op == OP386_INVERT_FLAGS {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK386_UGT, cmp)
                return true
            }
            while b.controls[0].op == OP386_FLAG_EQ {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_LT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_ULT {
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP386_FLAG_GT_UGT {
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
    }
    return false
}
