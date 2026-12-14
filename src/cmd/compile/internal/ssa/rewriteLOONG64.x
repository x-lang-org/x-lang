// Code generated from _gen/LOONG64.rules using 'go generate'; DO NOT EDIT.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/rewriteLOONG64.go
module ssa

import cmd.compile.internal.types
import unsafe as _

//go:linkname rewrite_value_loong64 cmd/compile/internal/ssa.rewriteValueLOONG64
function rewrite_value_loong64(mutable v: &Value) -> boolean {
    when v.op is {
        OP_ABS => {
            v.op = OP_LOONG64_ABSD
            return true
        }
        OP_ADD16 => {
            v.op = OP_LOONG64_ADDV
            return true
        }
        OP_ADD32 => {
            v.op = OP_LOONG64_ADDV
            return true
        }
        OP_ADD32_F => {
            v.op = OP_LOONG64_ADDF
            return true
        }
        OP_ADD64 => {
            v.op = OP_LOONG64_ADDV
            return true
        }
        OP_ADD64_F => {
            v.op = OP_LOONG64_ADDD
            return true
        }
        OP_ADD8 => {
            v.op = OP_LOONG64_ADDV
            return true
        }
        OP_ADD_PTR => {
            v.op = OP_LOONG64_ADDV
            return true
        }
        OP_ADDR => {
            return rewrite_value_loong64_op_addr(v)
        }
        OP_AND16 => {
            v.op = OP_LOONG64_AND
            return true
        }
        OP_AND32 => {
            v.op = OP_LOONG64_AND
            return true
        }
        OP_AND64 => {
            v.op = OP_LOONG64_AND
            return true
        }
        OP_AND8 => {
            v.op = OP_LOONG64_AND
            return true
        }
        OP_AND_B => {
            v.op = OP_LOONG64_AND
            return true
        }
        OP_ATOMIC_ADD32 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_ADD32
            return true
        }
        OP_ATOMIC_ADD64 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_ADD64
            return true
        }
        OP_ATOMIC_AND32 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_AND32
            return true
        }
        OP_ATOMIC_AND32VALUE => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_AND32VALUE
            return true
        }
        OP_ATOMIC_AND64VALUE => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_AND64VALUE
            return true
        }
        OP_ATOMIC_AND8 => {
            return rewrite_value_loong64_op_atomic_and8(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP32 => {
            return rewrite_value_loong64_op_atomic_compare_and_swap32(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP32_VARIANT => {
            return rewrite_value_loong64_op_atomic_compare_and_swap32_variant(v)
        }
        OP_ATOMIC_COMPARE_AND_SWAP64 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_CAS64
            return true
        }
        OP_ATOMIC_COMPARE_AND_SWAP64_VARIANT => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_CAS64_VARIANT
            return true
        }
        OP_ATOMIC_EXCHANGE32 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_EXCHANGE32
            return true
        }
        OP_ATOMIC_EXCHANGE64 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_EXCHANGE64
            return true
        }
        OP_ATOMIC_EXCHANGE8_VARIANT => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_EXCHANGE8_VARIANT
            return true
        }
        OP_ATOMIC_LOAD32 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_LOAD32
            return true
        }
        OP_ATOMIC_LOAD64 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_LOAD64
            return true
        }
        OP_ATOMIC_LOAD8 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_LOAD8
            return true
        }
        OP_ATOMIC_LOAD_PTR => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_LOAD64
            return true
        }
        OP_ATOMIC_OR32 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_OR32
            return true
        }
        OP_ATOMIC_OR32VALUE => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_OR32VALUE
            return true
        }
        OP_ATOMIC_OR64VALUE => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_OR64VALUE
            return true
        }
        OP_ATOMIC_OR8 => {
            return rewrite_value_loong64_op_atomic_or8(v)
        }
        OP_ATOMIC_STORE32 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE32
            return true
        }
        OP_ATOMIC_STORE32_VARIANT => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE32_VARIANT
            return true
        }
        OP_ATOMIC_STORE64 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE64
            return true
        }
        OP_ATOMIC_STORE64_VARIANT => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE64_VARIANT
            return true
        }
        OP_ATOMIC_STORE8 => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE8
            return true
        }
        OP_ATOMIC_STORE8_VARIANT => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE8_VARIANT
            return true
        }
        OP_ATOMIC_STORE_PTR_NO_WB => {
            v.op = OP_LOONG64_LOWERED_ATOMIC_STORE64
            return true
        }
        OP_AVG64U => {
            return rewrite_value_loong64_op_avg64u(v)
        }
        OP_BIT_LEN16 => {
            return rewrite_value_loong64_op_bit_len16(v)
        }
        OP_BIT_LEN32 => {
            return rewrite_value_loong64_op_bit_len32(v)
        }
        OP_BIT_LEN64 => {
            return rewrite_value_loong64_op_bit_len64(v)
        }
        OP_BIT_LEN8 => {
            return rewrite_value_loong64_op_bit_len8(v)
        }
        OP_BIT_REV16 => {
            return rewrite_value_loong64_op_bit_rev16(v)
        }
        OP_BIT_REV32 => {
            v.op = OP_LOONG64_BITREVW
            return true
        }
        OP_BIT_REV64 => {
            v.op = OP_LOONG64_BITREVV
            return true
        }
        OP_BIT_REV8 => {
            v.op = OP_LOONG64_BITREV4_B
            return true
        }
        OP_BSWAP16 => {
            v.op = OP_LOONG64_REVB2_H
            return true
        }
        OP_BSWAP32 => {
            v.op = OP_LOONG64_REVB2_W
            return true
        }
        OP_BSWAP64 => {
            v.op = OP_LOONG64_REVBV
            return true
        }
        OP_CEIL => {
            v.op = OP_LOONG64_FRINTPD
            return true
        }
        OP_CLOSURE_CALL => {
            v.op = OP_LOONG64_CAL_LCLOSURE
            return true
        }
        OP_COM16 => {
            return rewrite_value_loong64_op_com16(v)
        }
        OP_COM32 => {
            return rewrite_value_loong64_op_com32(v)
        }
        OP_COM64 => {
            return rewrite_value_loong64_op_com64(v)
        }
        OP_COM8 => {
            return rewrite_value_loong64_op_com8(v)
        }
        OP_COND_SELECT => {
            return rewrite_value_loong64_op_cond_select(v)
        }
        OP_CONST16 => {
            return rewrite_value_loong64_op_const16(v)
        }
        OP_CONST32 => {
            return rewrite_value_loong64_op_const32(v)
        }
        OP_CONST32_F => {
            return rewrite_value_loong64_op_const32_f(v)
        }
        OP_CONST64 => {
            return rewrite_value_loong64_op_const64(v)
        }
        OP_CONST64_F => {
            return rewrite_value_loong64_op_const64_f(v)
        }
        OP_CONST8 => {
            return rewrite_value_loong64_op_const8(v)
        }
        OP_CONST_BOOL => {
            return rewrite_value_loong64_op_const_bool(v)
        }
        OP_CONST_NIL => {
            return rewrite_value_loong64_op_const_nil(v)
        }
        OP_COPYSIGN => {
            v.op = OP_LOONG64_FCOPYSGD
            return true
        }
        OP_CTZ16 => {
            return rewrite_value_loong64_op_ctz16(v)
        }
        OP_CTZ16_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ32 => {
            v.op = OP_LOONG64_CTZW
            return true
        }
        OP_CTZ32_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ64 => {
            v.op = OP_LOONG64_CTZV
            return true
        }
        OP_CTZ64_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CTZ8 => {
            return rewrite_value_loong64_op_ctz8(v)
        }
        OP_CTZ8_NON_ZERO => {
            v.op = OP_CTZ64
            return true
        }
        OP_CVT32_FTO32 => {
            v.op = OP_LOONG64_TRUNCFW
            return true
        }
        OP_CVT32_FTO64 => {
            v.op = OP_LOONG64_TRUNCFV
            return true
        }
        OP_CVT32_FTO64_F => {
            v.op = OP_LOONG64_MOVFD
            return true
        }
        OP_CVT32TO32_F => {
            v.op = OP_LOONG64_MOVWF
            return true
        }
        OP_CVT32TO64_F => {
            v.op = OP_LOONG64_MOVWD
            return true
        }
        OP_CVT64_FTO32 => {
            v.op = OP_LOONG64_TRUNCDW
            return true
        }
        OP_CVT64_FTO32_F => {
            v.op = OP_LOONG64_MOVDF
            return true
        }
        OP_CVT64_FTO64 => {
            v.op = OP_LOONG64_TRUNCDV
            return true
        }
        OP_CVT64TO32_F => {
            v.op = OP_LOONG64_MOVVF
            return true
        }
        OP_CVT64TO64_F => {
            v.op = OP_LOONG64_MOVVD
            return true
        }
        OP_CVT_BOOL_TO_UINT8 => {
            v.op = OP_COPY
            return true
        }
        OP_DIV16 => {
            return rewrite_value_loong64_op_div16(v)
        }
        OP_DIV16U => {
            return rewrite_value_loong64_op_div16u(v)
        }
        OP_DIV32 => {
            return rewrite_value_loong64_op_div32(v)
        }
        OP_DIV32_F => {
            v.op = OP_LOONG64_DIVF
            return true
        }
        OP_DIV32U => {
            return rewrite_value_loong64_op_div32u(v)
        }
        OP_DIV64 => {
            return rewrite_value_loong64_op_div64(v)
        }
        OP_DIV64_F => {
            v.op = OP_LOONG64_DIVD
            return true
        }
        OP_DIV64U => {
            v.op = OP_LOONG64_DIVVU
            return true
        }
        OP_DIV8 => {
            return rewrite_value_loong64_op_div8(v)
        }
        OP_DIV8U => {
            return rewrite_value_loong64_op_div8u(v)
        }
        OP_EQ16 => {
            return rewrite_value_loong64_op_eq16(v)
        }
        OP_EQ32 => {
            return rewrite_value_loong64_op_eq32(v)
        }
        OP_EQ32_F => {
            return rewrite_value_loong64_op_eq32_f(v)
        }
        OP_EQ64 => {
            return rewrite_value_loong64_op_eq64(v)
        }
        OP_EQ64_F => {
            return rewrite_value_loong64_op_eq64_f(v)
        }
        OP_EQ8 => {
            return rewrite_value_loong64_op_eq8(v)
        }
        OP_EQ_B => {
            return rewrite_value_loong64_op_eq_b(v)
        }
        OP_EQ_PTR => {
            return rewrite_value_loong64_op_eq_ptr(v)
        }
        OP_FMA => {
            v.op = OP_LOONG64_FMADDD
            return true
        }
        OP_FLOOR => {
            v.op = OP_LOONG64_FRINTMD
            return true
        }
        OP_GET_CALLER_PC => {
            v.op = OP_LOONG64_LOWERED_GET_CALLER_PC
            return true
        }
        OP_GET_CALLER_SP => {
            v.op = OP_LOONG64_LOWERED_GET_CALLER_SP
            return true
        }
        OP_GET_CLOSURE_PTR => {
            v.op = OP_LOONG64_LOWERED_GET_CLOSURE_PTR
            return true
        }
        OP_HMUL32 => {
            v.op = OP_LOONG64_MULH
            return true
        }
        OP_HMUL32U => {
            v.op = OP_LOONG64_MULHU
            return true
        }
        OP_HMUL64 => {
            v.op = OP_LOONG64_MULHV
            return true
        }
        OP_HMUL64U => {
            v.op = OP_LOONG64_MULHVU
            return true
        }
        OP_INTER_CALL => {
            v.op = OP_LOONG64_CAL_LINTER
            return true
        }
        OP_IS_IN_BOUNDS => {
            return rewrite_value_loong64_op_is_in_bounds(v)
        }
        OP_IS_NON_NIL => {
            return rewrite_value_loong64_op_is_non_nil(v)
        }
        OP_IS_SLICE_IN_BOUNDS => {
            return rewrite_value_loong64_op_is_slice_in_bounds(v)
        }
        OP_LOONG64_ADDD => {
            return rewrite_value_loong64_op_loong64_addd(v)
        }
        OP_LOONG64_ADDF => {
            return rewrite_value_loong64_op_loong64_addf(v)
        }
        OP_LOONG64_ADDV => {
            return rewrite_value_loong64_op_loong64_addv(v)
        }
        OP_LOONG64_ADD_VCONST => {
            return rewrite_value_loong64_op_loong64_add_vconst(v)
        }
        OP_LOONG64_AD_DSHIFT_LLV => {
            return rewrite_value_loong64_op_loong64_ad_dshift_llv(v)
        }
        OP_LOONG64_AND => {
            return rewrite_value_loong64_op_loong64_and(v)
        }
        OP_LOONG64_AN_DCONST => {
            return rewrite_value_loong64_op_loong64_an_dconst(v)
        }
        OP_LOONG64_DIVV => {
            return rewrite_value_loong64_op_loong64_divv(v)
        }
        OP_LOONG64_DIVVU => {
            return rewrite_value_loong64_op_loong64_divvu(v)
        }
        OP_LOONG64_LOWERED_PANIC_BOUNDS_CR => {
            return rewrite_value_loong64_op_loong64_lowered_panic_bounds_cr(v)
        }
        OP_LOONG64_LOWERED_PANIC_BOUNDS_RC => {
            return rewrite_value_loong64_op_loong64_lowered_panic_bounds_rc(v)
        }
        OP_LOONG64_LOWERED_PANIC_BOUNDS_RR => {
            return rewrite_value_loong64_op_loong64_lowered_panic_bounds_rr(v)
        }
        OP_LOONG64_MASKEQZ => {
            return rewrite_value_loong64_op_loong64_maskeqz(v)
        }
        OP_LOONG64_MASKNEZ => {
            return rewrite_value_loong64_op_loong64_masknez(v)
        }
        OP_LOONG64_MOVB_ULOAD => {
            return rewrite_value_loong64_op_loong64_movb_uload(v)
        }
        OP_LOONG64_MOVB_ULOADIDX => {
            return rewrite_value_loong64_op_loong64_movb_uloadidx(v)
        }
        OP_LOONG64_MOVB_UREG => {
            return rewrite_value_loong64_op_loong64_movb_ureg(v)
        }
        OP_LOONG64_MOV_BLOAD => {
            return rewrite_value_loong64_op_loong64_mov_bload(v)
        }
        OP_LOONG64_MOV_BLOADIDX => {
            return rewrite_value_loong64_op_loong64_mov_bloadidx(v)
        }
        OP_LOONG64_MOV_BREG => {
            return rewrite_value_loong64_op_loong64_mov_breg(v)
        }
        OP_LOONG64_MOV_BSTORE => {
            return rewrite_value_loong64_op_loong64_mov_bstore(v)
        }
        OP_LOONG64_MOV_BSTOREIDX => {
            return rewrite_value_loong64_op_loong64_mov_bstoreidx(v)
        }
        OP_LOONG64_MOVDF => {
            return rewrite_value_loong64_op_loong64_movdf(v)
        }
        OP_LOONG64_MOV_DLOAD => {
            return rewrite_value_loong64_op_loong64_mov_dload(v)
        }
        OP_LOONG64_MOV_DLOADIDX => {
            return rewrite_value_loong64_op_loong64_mov_dloadidx(v)
        }
        OP_LOONG64_MOV_DSTORE => {
            return rewrite_value_loong64_op_loong64_mov_dstore(v)
        }
        OP_LOONG64_MOV_DSTOREIDX => {
            return rewrite_value_loong64_op_loong64_mov_dstoreidx(v)
        }
        OP_LOONG64_MOV_FLOAD => {
            return rewrite_value_loong64_op_loong64_mov_fload(v)
        }
        OP_LOONG64_MOV_FLOADIDX => {
            return rewrite_value_loong64_op_loong64_mov_floadidx(v)
        }
        OP_LOONG64_MOV_FSTORE => {
            return rewrite_value_loong64_op_loong64_mov_fstore(v)
        }
        OP_LOONG64_MOV_FSTOREIDX => {
            return rewrite_value_loong64_op_loong64_mov_fstoreidx(v)
        }
        OP_LOONG64_MOVH_ULOAD => {
            return rewrite_value_loong64_op_loong64_movh_uload(v)
        }
        OP_LOONG64_MOVH_ULOADIDX => {
            return rewrite_value_loong64_op_loong64_movh_uloadidx(v)
        }
        OP_LOONG64_MOVH_UREG => {
            return rewrite_value_loong64_op_loong64_movh_ureg(v)
        }
        OP_LOONG64_MOV_HLOAD => {
            return rewrite_value_loong64_op_loong64_mov_hload(v)
        }
        OP_LOONG64_MOV_HLOADIDX => {
            return rewrite_value_loong64_op_loong64_mov_hloadidx(v)
        }
        OP_LOONG64_MOV_HREG => {
            return rewrite_value_loong64_op_loong64_mov_hreg(v)
        }
        OP_LOONG64_MOV_HSTORE => {
            return rewrite_value_loong64_op_loong64_mov_hstore(v)
        }
        OP_LOONG64_MOV_HSTOREIDX => {
            return rewrite_value_loong64_op_loong64_mov_hstoreidx(v)
        }
        OP_LOONG64_MOV_VLOAD => {
            return rewrite_value_loong64_op_loong64_mov_vload(v)
        }
        OP_LOONG64_MOV_VLOADIDX => {
            return rewrite_value_loong64_op_loong64_mov_vloadidx(v)
        }
        OP_LOONG64_MOV_VNOP => {
            return rewrite_value_loong64_op_loong64_mov_vnop(v)
        }
        OP_LOONG64_MOV_VREG => {
            return rewrite_value_loong64_op_loong64_mov_vreg(v)
        }
        OP_LOONG64_MOV_VSTORE => {
            return rewrite_value_loong64_op_loong64_mov_vstore(v)
        }
        OP_LOONG64_MOV_VSTOREIDX => {
            return rewrite_value_loong64_op_loong64_mov_vstoreidx(v)
        }
        OP_LOONG64_MOVW_ULOAD => {
            return rewrite_value_loong64_op_loong64_movw_uload(v)
        }
        OP_LOONG64_MOVW_ULOADIDX => {
            return rewrite_value_loong64_op_loong64_movw_uloadidx(v)
        }
        OP_LOONG64_MOVW_UREG => {
            return rewrite_value_loong64_op_loong64_movw_ureg(v)
        }
        OP_LOONG64_MOV_WLOAD => {
            return rewrite_value_loong64_op_loong64_mov_wload(v)
        }
        OP_LOONG64_MOV_WLOADIDX => {
            return rewrite_value_loong64_op_loong64_mov_wloadidx(v)
        }
        OP_LOONG64_MOV_WREG => {
            return rewrite_value_loong64_op_loong64_mov_wreg(v)
        }
        OP_LOONG64_MOV_WSTORE => {
            return rewrite_value_loong64_op_loong64_mov_wstore(v)
        }
        OP_LOONG64_MOV_WSTOREIDX => {
            return rewrite_value_loong64_op_loong64_mov_wstoreidx(v)
        }
        OP_LOONG64_MULV => {
            return rewrite_value_loong64_op_loong64_mulv(v)
        }
        OP_LOONG64_NEGV => {
            return rewrite_value_loong64_op_loong64_negv(v)
        }
        OP_LOONG64_NOR => {
            return rewrite_value_loong64_op_loong64_nor(v)
        }
        OP_LOONG64_NO_RCONST => {
            return rewrite_value_loong64_op_loong64_no_rconst(v)
        }
        OP_LOONG64_OR => {
            return rewrite_value_loong64_op_loong64_or(v)
        }
        OP_LOONG64_ORN => {
            return rewrite_value_loong64_op_loong64_orn(v)
        }
        OP_LOONG64_O_RCONST => {
            return rewrite_value_loong64_op_loong64_o_rconst(v)
        }
        OP_LOONG64_REMV => {
            return rewrite_value_loong64_op_loong64_remv(v)
        }
        OP_LOONG64_REMVU => {
            return rewrite_value_loong64_op_loong64_remvu(v)
        }
        OP_LOONG64_ROTR => {
            return rewrite_value_loong64_op_loong64_rotr(v)
        }
        OP_LOONG64_ROTRV => {
            return rewrite_value_loong64_op_loong64_rotrv(v)
        }
        OP_LOONG64_SGT => {
            return rewrite_value_loong64_op_loong64_sgt(v)
        }
        OP_LOONG64_SGTU => {
            return rewrite_value_loong64_op_loong64_sgtu(v)
        }
        OP_LOONG64_SGT_UCONST => {
            return rewrite_value_loong64_op_loong64_sgt_uconst(v)
        }
        OP_LOONG64_SG_TCONST => {
            return rewrite_value_loong64_op_loong64_sg_tconst(v)
        }
        OP_LOONG64_SLL => {
            return rewrite_value_loong64_op_loong64_sll(v)
        }
        OP_LOONG64_SLLV => {
            return rewrite_value_loong64_op_loong64_sllv(v)
        }
        OP_LOONG64_SLL_VCONST => {
            return rewrite_value_loong64_op_loong64_sll_vconst(v)
        }
        OP_LOONG64_SL_LCONST => {
            return rewrite_value_loong64_op_loong64_sl_lconst(v)
        }
        OP_LOONG64_SRA => {
            return rewrite_value_loong64_op_loong64_sra(v)
        }
        OP_LOONG64_SRAV => {
            return rewrite_value_loong64_op_loong64_srav(v)
        }
        OP_LOONG64_SRA_VCONST => {
            return rewrite_value_loong64_op_loong64_sra_vconst(v)
        }
        OP_LOONG64_SRL => {
            return rewrite_value_loong64_op_loong64_srl(v)
        }
        OP_LOONG64_SRLV => {
            return rewrite_value_loong64_op_loong64_srlv(v)
        }
        OP_LOONG64_SRL_VCONST => {
            return rewrite_value_loong64_op_loong64_srl_vconst(v)
        }
        OP_LOONG64_SUBD => {
            return rewrite_value_loong64_op_loong64_subd(v)
        }
        OP_LOONG64_SUBF => {
            return rewrite_value_loong64_op_loong64_subf(v)
        }
        OP_LOONG64_SUBV => {
            return rewrite_value_loong64_op_loong64_subv(v)
        }
        OP_LOONG64_SUB_VCONST => {
            return rewrite_value_loong64_op_loong64_sub_vconst(v)
        }
        OP_LOONG64_XOR => {
            return rewrite_value_loong64_op_loong64_xor(v)
        }
        OP_LOONG64_XO_RCONST => {
            return rewrite_value_loong64_op_loong64_xo_rconst(v)
        }
        OP_LEQ16 => {
            return rewrite_value_loong64_op_leq16(v)
        }
        OP_LEQ16_U => {
            return rewrite_value_loong64_op_leq16_u(v)
        }
        OP_LEQ32 => {
            return rewrite_value_loong64_op_leq32(v)
        }
        OP_LEQ32_F => {
            return rewrite_value_loong64_op_leq32_f(v)
        }
        OP_LEQ32_U => {
            return rewrite_value_loong64_op_leq32_u(v)
        }
        OP_LEQ64 => {
            return rewrite_value_loong64_op_leq64(v)
        }
        OP_LEQ64_F => {
            return rewrite_value_loong64_op_leq64_f(v)
        }
        OP_LEQ64_U => {
            return rewrite_value_loong64_op_leq64_u(v)
        }
        OP_LEQ8 => {
            return rewrite_value_loong64_op_leq8(v)
        }
        OP_LEQ8_U => {
            return rewrite_value_loong64_op_leq8_u(v)
        }
        OP_LESS16 => {
            return rewrite_value_loong64_op_less16(v)
        }
        OP_LESS16_U => {
            return rewrite_value_loong64_op_less16_u(v)
        }
        OP_LESS32 => {
            return rewrite_value_loong64_op_less32(v)
        }
        OP_LESS32_F => {
            return rewrite_value_loong64_op_less32_f(v)
        }
        OP_LESS32_U => {
            return rewrite_value_loong64_op_less32_u(v)
        }
        OP_LESS64 => {
            return rewrite_value_loong64_op_less64(v)
        }
        OP_LESS64_F => {
            return rewrite_value_loong64_op_less64_f(v)
        }
        OP_LESS64_U => {
            return rewrite_value_loong64_op_less64_u(v)
        }
        OP_LESS8 => {
            return rewrite_value_loong64_op_less8(v)
        }
        OP_LESS8_U => {
            return rewrite_value_loong64_op_less8_u(v)
        }
        OP_LOAD => {
            return rewrite_value_loong64_op_load(v)
        }
        OP_LOCAL_ADDR => {
            return rewrite_value_loong64_op_local_addr(v)
        }
        OP_LSH16X16 => {
            return rewrite_value_loong64_op_lsh16x16(v)
        }
        OP_LSH16X32 => {
            return rewrite_value_loong64_op_lsh16x32(v)
        }
        OP_LSH16X64 => {
            return rewrite_value_loong64_op_lsh16x64(v)
        }
        OP_LSH16X8 => {
            return rewrite_value_loong64_op_lsh16x8(v)
        }
        OP_LSH32X16 => {
            return rewrite_value_loong64_op_lsh32x16(v)
        }
        OP_LSH32X32 => {
            return rewrite_value_loong64_op_lsh32x32(v)
        }
        OP_LSH32X64 => {
            return rewrite_value_loong64_op_lsh32x64(v)
        }
        OP_LSH32X8 => {
            return rewrite_value_loong64_op_lsh32x8(v)
        }
        OP_LSH64X16 => {
            return rewrite_value_loong64_op_lsh64x16(v)
        }
        OP_LSH64X32 => {
            return rewrite_value_loong64_op_lsh64x32(v)
        }
        OP_LSH64X64 => {
            return rewrite_value_loong64_op_lsh64x64(v)
        }
        OP_LSH64X8 => {
            return rewrite_value_loong64_op_lsh64x8(v)
        }
        OP_LSH8X16 => {
            return rewrite_value_loong64_op_lsh8x16(v)
        }
        OP_LSH8X32 => {
            return rewrite_value_loong64_op_lsh8x32(v)
        }
        OP_LSH8X64 => {
            return rewrite_value_loong64_op_lsh8x64(v)
        }
        OP_LSH8X8 => {
            return rewrite_value_loong64_op_lsh8x8(v)
        }
        OP_MAX32_F => {
            v.op = OP_LOONG64_FMAXF
            return true
        }
        OP_MAX64_F => {
            v.op = OP_LOONG64_FMAXD
            return true
        }
        OP_MIN32_F => {
            v.op = OP_LOONG64_FMINF
            return true
        }
        OP_MIN64_F => {
            v.op = OP_LOONG64_FMIND
            return true
        }
        OP_MOD16 => {
            return rewrite_value_loong64_op_mod16(v)
        }
        OP_MOD16U => {
            return rewrite_value_loong64_op_mod16u(v)
        }
        OP_MOD32 => {
            return rewrite_value_loong64_op_mod32(v)
        }
        OP_MOD32U => {
            return rewrite_value_loong64_op_mod32u(v)
        }
        OP_MOD64 => {
            return rewrite_value_loong64_op_mod64(v)
        }
        OP_MOD64U => {
            v.op = OP_LOONG64_REMVU
            return true
        }
        OP_MOD8 => {
            return rewrite_value_loong64_op_mod8(v)
        }
        OP_MOD8U => {
            return rewrite_value_loong64_op_mod8u(v)
        }
        OP_MOVE => {
            return rewrite_value_loong64_op_move(v)
        }
        OP_MUL16 => {
            v.op = OP_LOONG64_MULV
            return true
        }
        OP_MUL32 => {
            v.op = OP_LOONG64_MULV
            return true
        }
        OP_MUL32_F => {
            v.op = OP_LOONG64_MULF
            return true
        }
        OP_MUL64 => {
            v.op = OP_LOONG64_MULV
            return true
        }
        OP_MUL64_F => {
            v.op = OP_LOONG64_MULD
            return true
        }
        OP_MUL8 => {
            v.op = OP_LOONG64_MULV
            return true
        }
        OP_NEG16 => {
            v.op = OP_LOONG64_NEGV
            return true
        }
        OP_NEG32 => {
            v.op = OP_LOONG64_NEGV
            return true
        }
        OP_NEG32_F => {
            v.op = OP_LOONG64_NEGF
            return true
        }
        OP_NEG64 => {
            v.op = OP_LOONG64_NEGV
            return true
        }
        OP_NEG64_F => {
            v.op = OP_LOONG64_NEGD
            return true
        }
        OP_NEG8 => {
            v.op = OP_LOONG64_NEGV
            return true
        }
        OP_NEQ16 => {
            return rewrite_value_loong64_op_neq16(v)
        }
        OP_NEQ32 => {
            return rewrite_value_loong64_op_neq32(v)
        }
        OP_NEQ32_F => {
            return rewrite_value_loong64_op_neq32_f(v)
        }
        OP_NEQ64 => {
            return rewrite_value_loong64_op_neq64(v)
        }
        OP_NEQ64_F => {
            return rewrite_value_loong64_op_neq64_f(v)
        }
        OP_NEQ8 => {
            return rewrite_value_loong64_op_neq8(v)
        }
        OP_NEQ_B => {
            v.op = OP_LOONG64_XOR
            return true
        }
        OP_NEQ_PTR => {
            return rewrite_value_loong64_op_neq_ptr(v)
        }
        OP_NIL_CHECK => {
            v.op = OP_LOONG64_LOWERED_NIL_CHECK
            return true
        }
        OP_NOT => {
            return rewrite_value_loong64_op_not(v)
        }
        OP_OFF_PTR => {
            return rewrite_value_loong64_op_off_ptr(v)
        }
        OP_OR16 => {
            v.op = OP_LOONG64_OR
            return true
        }
        OP_OR32 => {
            v.op = OP_LOONG64_OR
            return true
        }
        OP_OR64 => {
            v.op = OP_LOONG64_OR
            return true
        }
        OP_OR8 => {
            v.op = OP_LOONG64_OR
            return true
        }
        OP_OR_B => {
            v.op = OP_LOONG64_OR
            return true
        }
        OP_PANIC_BOUNDS => {
            v.op = OP_LOONG64_LOWERED_PANIC_BOUNDS_RR
            return true
        }
        OP_POP_COUNT16 => {
            return rewrite_value_loong64_op_pop_count16(v)
        }
        OP_POP_COUNT32 => {
            return rewrite_value_loong64_op_pop_count32(v)
        }
        OP_POP_COUNT64 => {
            return rewrite_value_loong64_op_pop_count64(v)
        }
        OP_PREFETCH_CACHE => {
            return rewrite_value_loong64_op_prefetch_cache(v)
        }
        OP_PREFETCH_CACHE_STREAMED => {
            return rewrite_value_loong64_op_prefetch_cache_streamed(v)
        }
        OP_PUB_BARRIER => {
            v.op = OP_LOONG64_LOWERED_PUB_BARRIER
            return true
        }
        OP_ROTATE_LEFT16 => {
            return rewrite_value_loong64_op_rotate_left16(v)
        }
        OP_ROTATE_LEFT32 => {
            return rewrite_value_loong64_op_rotate_left32(v)
        }
        OP_ROTATE_LEFT64 => {
            return rewrite_value_loong64_op_rotate_left64(v)
        }
        OP_ROTATE_LEFT8 => {
            return rewrite_value_loong64_op_rotate_left8(v)
        }
        OP_ROUND32_F => {
            v.op = OP_LOONG64_LOWERED_ROUND32_F
            return true
        }
        OP_ROUND64_F => {
            v.op = OP_LOONG64_LOWERED_ROUND64_F
            return true
        }
        OP_ROUND_TO_EVEN => {
            v.op = OP_LOONG64_FRINTND
            return true
        }
        OP_RSH16_UX16 => {
            return rewrite_value_loong64_op_rsh16_ux16(v)
        }
        OP_RSH16_UX32 => {
            return rewrite_value_loong64_op_rsh16_ux32(v)
        }
        OP_RSH16_UX64 => {
            return rewrite_value_loong64_op_rsh16_ux64(v)
        }
        OP_RSH16_UX8 => {
            return rewrite_value_loong64_op_rsh16_ux8(v)
        }
        OP_RSH16X16 => {
            return rewrite_value_loong64_op_rsh16x16(v)
        }
        OP_RSH16X32 => {
            return rewrite_value_loong64_op_rsh16x32(v)
        }
        OP_RSH16X64 => {
            return rewrite_value_loong64_op_rsh16x64(v)
        }
        OP_RSH16X8 => {
            return rewrite_value_loong64_op_rsh16x8(v)
        }
        OP_RSH32_UX16 => {
            return rewrite_value_loong64_op_rsh32_ux16(v)
        }
        OP_RSH32_UX32 => {
            return rewrite_value_loong64_op_rsh32_ux32(v)
        }
        OP_RSH32_UX64 => {
            return rewrite_value_loong64_op_rsh32_ux64(v)
        }
        OP_RSH32_UX8 => {
            return rewrite_value_loong64_op_rsh32_ux8(v)
        }
        OP_RSH32X16 => {
            return rewrite_value_loong64_op_rsh32x16(v)
        }
        OP_RSH32X32 => {
            return rewrite_value_loong64_op_rsh32x32(v)
        }
        OP_RSH32X64 => {
            return rewrite_value_loong64_op_rsh32x64(v)
        }
        OP_RSH32X8 => {
            return rewrite_value_loong64_op_rsh32x8(v)
        }
        OP_RSH64_UX16 => {
            return rewrite_value_loong64_op_rsh64_ux16(v)
        }
        OP_RSH64_UX32 => {
            return rewrite_value_loong64_op_rsh64_ux32(v)
        }
        OP_RSH64_UX64 => {
            return rewrite_value_loong64_op_rsh64_ux64(v)
        }
        OP_RSH64_UX8 => {
            return rewrite_value_loong64_op_rsh64_ux8(v)
        }
        OP_RSH64X16 => {
            return rewrite_value_loong64_op_rsh64x16(v)
        }
        OP_RSH64X32 => {
            return rewrite_value_loong64_op_rsh64x32(v)
        }
        OP_RSH64X64 => {
            return rewrite_value_loong64_op_rsh64x64(v)
        }
        OP_RSH64X8 => {
            return rewrite_value_loong64_op_rsh64x8(v)
        }
        OP_RSH8_UX16 => {
            return rewrite_value_loong64_op_rsh8_ux16(v)
        }
        OP_RSH8_UX32 => {
            return rewrite_value_loong64_op_rsh8_ux32(v)
        }
        OP_RSH8_UX64 => {
            return rewrite_value_loong64_op_rsh8_ux64(v)
        }
        OP_RSH8_UX8 => {
            return rewrite_value_loong64_op_rsh8_ux8(v)
        }
        OP_RSH8X16 => {
            return rewrite_value_loong64_op_rsh8x16(v)
        }
        OP_RSH8X32 => {
            return rewrite_value_loong64_op_rsh8x32(v)
        }
        OP_RSH8X64 => {
            return rewrite_value_loong64_op_rsh8x64(v)
        }
        OP_RSH8X8 => {
            return rewrite_value_loong64_op_rsh8x8(v)
        }
        OP_SELECT0 => {
            return rewrite_value_loong64_op_select0(v)
        }
        OP_SELECT1 => {
            return rewrite_value_loong64_op_select1(v)
        }
        OP_SELECT_N => {
            return rewrite_value_loong64_op_select_n(v)
        }
        OP_SIGN_EXT16TO32 => {
            v.op = OP_LOONG64_MOV_HREG
            return true
        }
        OP_SIGN_EXT16TO64 => {
            v.op = OP_LOONG64_MOV_HREG
            return true
        }
        OP_SIGN_EXT32TO64 => {
            v.op = OP_LOONG64_MOV_WREG
            return true
        }
        OP_SIGN_EXT8TO16 => {
            v.op = OP_LOONG64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO32 => {
            v.op = OP_LOONG64_MOV_BREG
            return true
        }
        OP_SIGN_EXT8TO64 => {
            v.op = OP_LOONG64_MOV_BREG
            return true
        }
        OP_SLICEMASK => {
            return rewrite_value_loong64_op_slicemask(v)
        }
        OP_SQRT => {
            v.op = OP_LOONG64_SQRTD
            return true
        }
        OP_SQRT32 => {
            v.op = OP_LOONG64_SQRTF
            return true
        }
        OP_STATIC_CALL => {
            v.op = OP_LOONG64_CAL_LSTATIC
            return true
        }
        OP_STORE => {
            return rewrite_value_loong64_op_store(v)
        }
        OP_SUB16 => {
            v.op = OP_LOONG64_SUBV
            return true
        }
        OP_SUB32 => {
            v.op = OP_LOONG64_SUBV
            return true
        }
        OP_SUB32_F => {
            v.op = OP_LOONG64_SUBF
            return true
        }
        OP_SUB64 => {
            v.op = OP_LOONG64_SUBV
            return true
        }
        OP_SUB64_F => {
            v.op = OP_LOONG64_SUBD
            return true
        }
        OP_SUB8 => {
            v.op = OP_LOONG64_SUBV
            return true
        }
        OP_SUB_PTR => {
            v.op = OP_LOONG64_SUBV
            return true
        }
        OP_TAIL_CALL => {
            v.op = OP_LOONG64_CAL_LTAIL
            return true
        }
        OP_TAIL_CALL_INTER => {
            v.op = OP_LOONG64_CAL_LTAILINTER
            return true
        }
        OP_TRUNC => {
            v.op = OP_LOONG64_FRINTZD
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
            v.op = OP_LOONG64_LOWERED_WB
            return true
        }
        OP_XOR16 => {
            v.op = OP_LOONG64_XOR
            return true
        }
        OP_XOR32 => {
            v.op = OP_LOONG64_XOR
            return true
        }
        OP_XOR64 => {
            v.op = OP_LOONG64_XOR
            return true
        }
        OP_XOR8 => {
            v.op = OP_LOONG64_XOR
            return true
        }
        OP_ZERO => {
            return rewrite_value_loong64_op_zero(v)
        }
        OP_ZERO_EXT16TO32 => {
            v.op = OP_LOONG64_MOVH_UREG
            return true
        }
        OP_ZERO_EXT16TO64 => {
            v.op = OP_LOONG64_MOVH_UREG
            return true
        }
        OP_ZERO_EXT32TO64 => {
            v.op = OP_LOONG64_MOVW_UREG
            return true
        }
        OP_ZERO_EXT8TO16 => {
            v.op = OP_LOONG64_MOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO32 => {
            v.op = OP_LOONG64_MOVB_UREG
            return true
        }
        OP_ZERO_EXT8TO64 => {
            v.op = OP_LOONG64_MOVB_UREG
            return true
        }
    }
    return false
}

//go:linkname rewrite_value_loong64_op_addr cmd/compile/internal/ssa.rewriteValueLOONG64_OpAddr
function rewrite_value_loong64_op_addr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let sym = aux_to_sym(v.aux)
        let base = v_0
        v.reset(OP_LOONG64_MOV_VADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_atomic_and8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpAtomicAnd8
function rewrite_value_loong64_op_atomic_and8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_LOONG64_LOWERED_ATOMIC_AND32)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_AND, typ.uintptr)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(~3)
        v0.add_arg2(v1, ptr)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NO_RCONST, typ.u_int32)
        v2.aux_int = int64_to_aux_int(0)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SLLV, typ.u_int32)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_XO_RCONST, typ.u_int32)
        v4.aux_int = int64_to_aux_int(0xff)
        let mutable v5 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v5.add_arg(val)
        v4.add_arg(v5)
        let mutable v6 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.u_int64)
        v6.aux_int = int64_to_aux_int(3)
        let mutable v7 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, typ.u_int64)
        v7.aux_int = int64_to_aux_int(3)
        v7.add_arg(ptr)
        v6.add_arg(v7)
        v3.add_arg2(v4, v6)
        v2.add_arg(v3)
        v.add_arg3(v0, v2, mem)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_atomic_compare_and_swap32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpAtomicCompareAndSwap32
function rewrite_value_loong64_op_atomic_compare_and_swap32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_LOWERED_ATOMIC_CAS32)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(old)
        v.add_arg4(ptr, v0, new, mem)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_atomic_compare_and_swap32_variant cmd/compile/internal/ssa.rewriteValueLOONG64_OpAtomicCompareAndSwap32Variant
function rewrite_value_loong64_op_atomic_compare_and_swap32_variant(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_LOWERED_ATOMIC_CAS32_VARIANT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(old)
        v.add_arg4(ptr, v0, new, mem)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_atomic_or8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpAtomicOr8
function rewrite_value_loong64_op_atomic_or8(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        let val = v_1
        let mem = v_2
        v.reset(OP_LOONG64_LOWERED_ATOMIC_OR32)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_AND, typ.uintptr)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(~3)
        v0.add_arg2(v1, ptr)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SLLV, typ.u_int32)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO32, typ.u_int32)
        v3.add_arg(val)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(3)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(3)
        v5.add_arg(ptr)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg3(v0, v2, mem)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_avg64u cmd/compile/internal/ssa.rewriteValueLOONG64_OpAvg64u
function rewrite_value_loong64_op_avg64u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_ADDV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRL_VCONST, t)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SUBV, t)
        v1.add_arg2(x, y)
        v0.add_arg(v1)
        v.add_arg2(v0, y)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_bit_len16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpBitLen16
function rewrite_value_loong64_op_bit_len16(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_loong64_op_bit_len32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpBitLen32
function rewrite_value_loong64_op_bit_len32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_NEGV)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SUB_VCONST, t)
        v0.aux_int = int64_to_aux_int(32)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_CLZW, t)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_bit_len64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpBitLen64
function rewrite_value_loong64_op_bit_len64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_NEGV)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SUB_VCONST, t)
        v0.aux_int = int64_to_aux_int(64)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_CLZV, t)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_bit_len8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpBitLen8
function rewrite_value_loong64_op_bit_len8(mutable v: &Value) -> boolean {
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

//go:linkname rewrite_value_loong64_op_bit_rev16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpBitRev16
function rewrite_value_loong64_op_bit_rev16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_REVB2_H)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_BITREV4_B, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_com16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpCom16
function rewrite_value_loong64_op_com16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_LOONG64_NOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_com32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpCom32
function rewrite_value_loong64_op_com32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_LOONG64_NOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_com64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpCom64
function rewrite_value_loong64_op_com64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_LOONG64_NOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_com8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpCom8
function rewrite_value_loong64_op_com8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_LOONG64_NOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_cond_select cmd/compile/internal/ssa.rewriteValueLOONG64_OpCondSelect
function rewrite_value_loong64_op_cond_select(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        let cond = v_2
        v.reset(OP_LOONG64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MASKEQZ, t)
        v0.add_arg2(x, cond)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MASKNEZ, t)
        v1.add_arg2(y, cond)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpConst16
function rewrite_value_loong64_op_const16(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int16(v.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpConst32
function rewrite_value_loong64_op_const32(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int32(v.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const32_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpConst32F
function rewrite_value_loong64_op_const32_f(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_float32(v.aux_int)
        v.reset(OP_LOONG64_MOV_FCONST)
        v.aux_int = float64_to_aux_int(val as float)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpConst64
function rewrite_value_loong64_op_const64(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int64(v.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const64_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpConst64F
function rewrite_value_loong64_op_const64_f(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_float64(v.aux_int)
        v.reset(OP_LOONG64_MOV_DCONST)
        v.aux_int = float64_to_aux_int(val as float)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpConst8
function rewrite_value_loong64_op_const8(mutable v: &Value) -> boolean {
    loop {
        let val = aux_int_to_int8(v.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(val as int64)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const_bool cmd/compile/internal/ssa.rewriteValueLOONG64_OpConstBool
function rewrite_value_loong64_op_const_bool(mutable v: &Value) -> boolean {
    loop {
        let t = aux_int_to_bool(v.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(b2i(t) as int64)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_const_nil cmd/compile/internal/ssa.rewriteValueLOONG64_OpConstNil
function rewrite_value_loong64_op_const_nil(mutable v: &Value) -> boolean {
    loop {
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_ctz16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpCtz16
function rewrite_value_loong64_op_ctz16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_LOONG64_CTZV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1 << 16)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_ctz8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpCtz8
function rewrite_value_loong64_op_ctz8(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        v.reset(OP_LOONG64_CTZV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(1 << 8)
        v0.add_arg2(x, v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv16
function rewrite_value_loong64_op_div16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div16u cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv16u
function rewrite_value_loong64_op_div16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVVU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv32
function rewrite_value_loong64_op_div32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div32u cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv32u
function rewrite_value_loong64_op_div32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVVU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv64
function rewrite_value_loong64_op_div64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVV)
        v.add_arg2(x, y)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv8
function rewrite_value_loong64_op_div8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_div8u cmd/compile/internal/ssa.rewriteValueLOONG64_OpDiv8u
function rewrite_value_loong64_op_div8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_DIVVU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpEq16
function rewrite_value_loong64_op_eq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpEq32
function rewrite_value_loong64_op_eq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq32_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpEq32F
function rewrite_value_loong64_op_eq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPEQF, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpEq64
function rewrite_value_loong64_op_eq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        v1.add_arg2(x, y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq64_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpEq64F
function rewrite_value_loong64_op_eq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPEQD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpEq8
function rewrite_value_loong64_op_eq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq_b cmd/compile/internal/ssa.rewriteValueLOONG64_OpEqB
function rewrite_value_loong64_op_eq_b(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.bool)
        v1.add_arg2(x, y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_eq_ptr cmd/compile/internal/ssa.rewriteValueLOONG64_OpEqPtr
function rewrite_value_loong64_op_eq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        v1.add_arg2(x, y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_is_in_bounds cmd/compile/internal/ssa.rewriteValueLOONG64_OpIsInBounds
function rewrite_value_loong64_op_is_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_LOONG64_SGTU)
        v.add_arg2(len, idx)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_is_non_nil cmd/compile/internal/ssa.rewriteValueLOONG64_OpIsNonNil
function rewrite_value_loong64_op_is_non_nil(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let ptr = v_0
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg2(ptr, v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_is_slice_in_bounds cmd/compile/internal/ssa.rewriteValueLOONG64_OpIsSliceInBounds
function rewrite_value_loong64_op_is_slice_in_bounds(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let idx = v_0
        let len = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        v1.add_arg2(idx, len)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_loong64_addd cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ADDD
function rewrite_value_loong64_op_loong64_addd(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_LOONG64_MULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_0.args[1]
                let x = v_0.args[0]
                let mutable z = v_1
                if not z.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_FMADDD)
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
                let mutable z = v_0
                if v_1.op != OP_LOONG64_NEGD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_LOONG64_MULD {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1_0.args[1]
                let x = v_1_0.args[0]
                if not z.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_FNMSUBD)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_addf cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ADDF
function rewrite_value_loong64_op_loong64_addf(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_LOONG64_MULF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_0.args[1]
                let x = v_0.args[0]
                let mutable z = v_1
                if not z.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_FMADDF)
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
                let mutable z = v_0
                if v_1.op != OP_LOONG64_NEGF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_LOONG64_MULF {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1_0.args[1]
                let x = v_1_0.args[0]
                if not z.block.func.use_fma(v) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_FNMSUBF)
                v.add_arg3(x, y, z)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_addv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ADDV
function rewrite_value_loong64_op_loong64_addv(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v.type != typ.u_int16 {
            break
        }
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_LOONG64_SRL_VCONST or v_0.type != typ.u_int16 or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_LOONG64_SLL_VCONST or v_1.type != typ.u_int16 or aux_int_to_int64(v_1.aux_int) != 8 or x != v_1.args[0] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_REVB2_H)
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
                if v_0.op != OP_LOONG64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c1 = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_0.args[0]
                if v_1.op != OP_LOONG64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_LOONG64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c2 = aux_int_to_int64(v_1_0.aux_int)
                if x != v_1_0.args[0] or not (c1 as uint32 == 0xff00ff00 and c2 as uint32 == 0x00ff00ff) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_REVB2_H)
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
                if v_0.op != OP_LOONG64_SRL_VCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_0_0_0.op != OP_LOONG64_MOV_VCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c1 = aux_int_to_int64(v_0_0_0.aux_int)
                        let x = v_0_0_1
                        if v_1.op != OP_LOONG64_SLL_VCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let v_1_0 = v_1.args[0]
                        if v_1_0.op != OP_LOONG64_AND {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        let mutable v_1_0_0 = v_1_0.args[0]
                        let mutable v_1_0_1 = v_1_0.args[1]
                        {
                            let mutable i2 = 0
                            while i2 <= 1 {
                                if v_1_0_0.op != OP_LOONG64_MOV_VCONST {
                                    (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                                    continue
                                }
                                let c2 = aux_int_to_int64(v_1_0_0.aux_int)
                                if x != v_1_0_1 or not (c1 as uint64 == 0xff00ff00ff00ff00 and c2 as uint64 == 0x00ff00ff00ff00ff) {
                                    (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                                    continue
                                }
                                v.reset(OP_LOONG64_REVB4_H)
                                v.add_arg(x)
                                return true
                                (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                            }
                        }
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
                if v_0.op != OP_LOONG64_SRL_VCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_0_0_0.op != OP_LOONG64_MOV_VCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c1 = aux_int_to_int64(v_0_0_0.aux_int)
                        let x = v_0_0_1
                        if v_1.op != OP_LOONG64_SLL_VCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let v_1_0 = v_1.args[0]
                        if v_1_0.op != OP_LOONG64_AN_DCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c2 = aux_int_to_int64(v_1_0.aux_int)
                        if x != v_1_0.args[0] or not (c1 as uint64 == 0xff00ff00 and c2 as uint64 == 0x00ff00ff) {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        v.reset(OP_LOONG64_REVB4_H)
                        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, x.type)
                        v0.aux_int = int64_to_aux_int(0xffffffff)
                        v0.add_arg(x)
                        v.add_arg(v0)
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
                let x = v_0
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let mutable t = v_1.type
                let c = aux_int_to_int64(v_1.aux_int)
                if not (is32_bit(c) and not t.is_ptr()) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_ADD_VCONST)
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
                let x0 = v_0
                let x1 = v_1
                if x1.op != OP_LOONG64_SLL_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(x1.aux_int)
                let y = x1.args[0]
                if not (x1.uses == 1 and c > 0 and c <= 4) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_AD_DSHIFT_LLV)
                v.aux_int = int64_to_aux_int(c)
                v.add_arg2(x0, y)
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
                if v_1.op != OP_LOONG64_NEGV {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_LOONG64_SUBV)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_add_vconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ADDVconst
function rewrite_value_loong64_op_loong64_add_vconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off1 = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        if not is32_bit(off1 + (off2 as int64)) {
            break
        }
        v.reset(OP_LOONG64_MOV_VADDR)
        v.aux_int = int32_to_aux_int((off1 as int32) + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg(ptr)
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
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c + d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c + d) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(c + d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_SUB_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c - d) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        let x = v_0
        if not (is32_bit(c) and c & 0xffff == 0 and c != 0) {
            break
        }
        v.reset(OP_LOONG64_ADDV16CONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_ad_dshift_llv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ADDshiftLLV
function rewrite_value_loong64_op_loong64_ad_dshift_llv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let d = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is12_bit(c << d) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(c << d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_and cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64AND
function rewrite_value_loong64_op_loong64_and(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_AN_DCONST)
                v.aux_int = int64_to_aux_int(c)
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
                let x = v_0
                if v_1.op != OP_LOONG64_NO_RCONST or aux_int_to_int64(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_LOONG64_ANDN)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_an_dconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ANDconst
function rewrite_value_loong64_op_loong64_an_dconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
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
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c & d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_AN_DCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_LOONG64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_divv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64DIVV
function rewrite_value_loong64_op_loong64_divv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c / d)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_divvu cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64DIVVU
function rewrite_value_loong64_op_loong64_divvu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_LOONG64_SRL_VCONST)
        v.aux_int = int64_to_aux_int(log64(c))
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) / (d as uint64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_lowered_panic_bounds_cr cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64LoweredPanicBoundsCR
function rewrite_value_loong64_op_loong64_lowered_panic_bounds_cr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_LOONG64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: p.c, cy: c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_lowered_panic_bounds_rc cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64LoweredPanicBoundsRC
function rewrite_value_loong64_op_loong64_lowered_panic_bounds_rc(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let p = aux_to_panic_bounds_c(v.aux)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let mem = v_1
        v.reset(OP_LOONG64_LOWERED_PANIC_BOUNDS_CC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_cc_to_aux(PanicBoundsCC { cx: c, cy: p.c })
        v.add_arg(mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_lowered_panic_bounds_rr cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64LoweredPanicBoundsRR
function rewrite_value_loong64_op_loong64_lowered_panic_bounds_rr(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        v.reset(OP_LOONG64_LOWERED_PANIC_BOUNDS_RC)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(x, mem)
        return true
    }
    loop {
        let kind = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let y = v_1
        let mem = v_2
        v.reset(OP_LOONG64_LOWERED_PANIC_BOUNDS_CR)
        v.aux_int = int64_to_aux_int(kind)
        v.aux = panic_bounds_c_to_aux(PanicBoundsC { c: c })
        v.add_arg2(y, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_maskeqz cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MASKEQZ
function rewrite_value_loong64_op_loong64_maskeqz(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c == 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c != 0) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_masknez cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MASKNEZ
function rewrite_value_loong64_op_loong64_masknez(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movb_uload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBUload
function rewrite_value_loong64_op_loong64_movb_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_BSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOVB_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read8(sym, off as int64) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movb_uloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBUloadidx
function rewrite_value_loong64_op_loong64_movb_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movb_ureg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBUreg
function rewrite_value_loong64_op_loong64_movb_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_SRL_VCONST {
            break
        }
        let rc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (rc < 8) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc + ((7 + rc) << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_SGT {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_SGTU {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_XOR {
            break
        }
        _ = x.args[1]
        let mutable x_0 = x.args[0]
        let mutable x_1 = x.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if x_0.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(x_0.aux_int) != 1 or x_1.op != OP_LOONG64_SGT {
                    (i0, x_0, x_1) = (i0 + 1, x_1, x_0)
                    continue
                }
                v.copy_of(x)
                return true
                (i0, x_0, x_1) = (i0 + 1, x_1, x_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_XOR {
            break
        }
        _ = x.args[1]
        let mutable x_0 = x.args[0]
        let mutable x_1 = x.args[1]
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if x_0.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(x_0.aux_int) != 1 or x_1.op != OP_LOONG64_SGTU {
                    (i0, x_0, x_1) = (i0 + 1, x_1, x_0)
                    continue
                }
                v.copy_of(x)
                return true
                (i0, x_0, x_1) = (i0 + 1, x_1, x_0)
            }
        }
        break
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_SLL_VCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        if not (lc >= 8) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c as uint8 as int64)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        v.reset(OP_LOONG64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c & 0xff)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 24) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as uint8 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_bload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBload
function rewrite_value_loong64_op_loong64_mov_bload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_BSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_BREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_BLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_BLOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read8(sym, off as int64) as int8 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_bloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBloadidx
function rewrite_value_loong64_op_loong64_mov_bloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_BLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_breg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBreg
function rewrite_value_loong64_op_loong64_mov_breg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BLOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BLOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c as int8 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as int8 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_bstore cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBstore
function rewrite_value_loong64_op_loong64_mov_bstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_BREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOVB_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_BSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_BSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg4(ptr, v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_bstoreidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVBstoreidx
function rewrite_value_loong64_op_loong64_mov_bstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movdf cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVDF
function rewrite_value_loong64_op_loong64_movdf(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_ABSD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_LOONG64_MOVFD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_LOONG64_ABSF)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_SQRTD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_LOONG64_MOVFD {
            break
        }
        let x = v_0_0.args[0]
        v.reset(OP_LOONG64_SQRTF)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_dload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVDload
function rewrite_value_loong64_op_loong64_mov_dload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_VGPFP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_DLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_DLOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_dloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVDloadidx
function rewrite_value_loong64_op_loong64_mov_dloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_DLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_dstore cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVDstore
function rewrite_value_loong64_op_loong64_mov_dstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VGPFP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_DSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_DSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg4(ptr, v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_dstoreidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVDstoreidx
function rewrite_value_loong64_op_loong64_mov_dstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_fload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVFload
function rewrite_value_loong64_op_loong64_mov_fload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_WGPFP)
        v.add_arg(val)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_FLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_FLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_FLOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_floadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVFloadidx
function rewrite_value_loong64_op_loong64_mov_floadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_FLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_FLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_fstore cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVFstore
function rewrite_value_loong64_op_loong64_mov_fstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WGPFP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_FSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_FSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_FSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg4(ptr, v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_fstoreidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVFstoreidx
function rewrite_value_loong64_op_loong64_mov_fstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_FSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_FSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movh_uload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHUload
function rewrite_value_loong64_op_loong64_movh_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_HSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOVH_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOVH_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOVH_ULOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movh_uloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHUloadidx
function rewrite_value_loong64_op_loong64_movh_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOVH_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movh_ureg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHUreg
function rewrite_value_loong64_op_loong64_movh_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_SRL_VCONST {
            break
        }
        let rc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (rc < 16) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc + ((15 + rc) << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_SLL_VCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        if not (lc >= 16) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c as uint16 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_SR_LCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 16) {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as uint16 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_hload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHload
function rewrite_value_loong64_op_loong64_mov_hload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_HSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_HREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_HLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_HLOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read16(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int16 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_hloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHloadidx
function rewrite_value_loong64_op_loong64_mov_hloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_HLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_hreg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHreg
function rewrite_value_loong64_op_loong64_mov_hreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BLOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_HLOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BLOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_HLOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_HREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c as int16 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as int16 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_hstore cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHstore
function rewrite_value_loong64_op_loong64_mov_hstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_HREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOVH_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_HSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_HSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg4(ptr, v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_hstoreidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVHstoreidx
function rewrite_value_loong64_op_loong64_mov_hstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_vload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVVload
function rewrite_value_loong64_op_loong64_mov_vload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_DSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_VFPGP)
        v.add_arg(val)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_VLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_VLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_VLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_VLOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read64(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_vloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVVloadidx
function rewrite_value_loong64_op_loong64_mov_vloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_vnop cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVVnop
function rewrite_value_loong64_op_loong64_mov_vnop(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_vreg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVVreg
function rewrite_value_loong64_op_loong64_mov_vreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if not (x.uses == 1) {
            break
        }
        v.reset(OP_LOONG64_MOV_VNOP)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_vstore cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVVstore
function rewrite_value_loong64_op_loong64_mov_vstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VFPGP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_DSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_VSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_VSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg4(ptr, v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_vstoreidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVVstoreidx
function rewrite_value_loong64_op_loong64_mov_vstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movw_uload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWUload
function rewrite_value_loong64_op_loong64_movw_uload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_FSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let val = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_ZERO_EXT32TO64)
        let mutable v0 = b.new_value0(v_1.pos, OP_LOONG64_MOV_WFPGP, typ.float32)
        v0.add_arg(val)
        v.add_arg(v0)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOVW_UREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOVW_ULOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOVW_ULOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read32(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movw_uloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWUloadidx
function rewrite_value_loong64_op_loong64_movw_uloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOVW_ULOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_movw_ureg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWUreg
function rewrite_value_loong64_op_loong64_movw_ureg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_SRL_VCONST {
            break
        }
        let rc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (rc < 32) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc + ((31 + rc) << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVW_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVW_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVW_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_SLL_VCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        if not (lc >= 32) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c as uint32 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_SR_LCONST {
            break
        }
        v.copy_of(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as uint32 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_wload cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWload
function rewrite_value_loong64_op_loong64_mov_wload(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WSTORE or aux_int_to_int32(v_1.aux_int) != off or aux_to_sym(v_1.aux) != sym {
            break
        }
        let x = v_1.args[1]
        if ptr != v_1.args[0] {
            break
        }
        v.reset(OP_LOONG64_MOV_WREG)
        v.add_arg(x)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let mem = v_1
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_WLOADIDX)
        v.add_arg3(ptr, idx, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let mem = v_1
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_WLOADIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_SB or not sym_is_ro(sym) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(read32(sym, off as int64, config.ctxt_field.arch.arch.byte_order) as int32 as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_wloadidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWloadidx
function rewrite_value_loong64_op_loong64_mov_wloadidx(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let ptr = v_1
        let mem = v_2
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_WLOAD)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_wreg cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWreg
function rewrite_value_loong64_op_loong64_mov_wreg(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BLOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_HLOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_ULOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_WLOAD {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BLOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_HLOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVH_ULOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_WLOADIDX {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_BREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOVB_UREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_HREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_MOV_WREG {
            break
        }
        v.reset(OP_LOONG64_MOV_VREG)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c as int32 as int64)
        return true
    }
    loop {
        let x = v_0
        if x.op != OP_LOONG64_AN_DCONST {
            break
        }
        let c = aux_int_to_int64(x.aux_int)
        if not (c >= 0 and c as int32 as int64 == c) {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_wstore cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWstore
function rewrite_value_loong64_op_loong64_mov_wstore(mutable v: &Value) -> boolean {
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let config = b.func.config
    let typ = &b.func.config.types
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WFPGP {
            break
        }
        let val = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_FSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let off2 = aux_int_to_int64(v_0.aux_int)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (is32_bit((off1 as int64) + off2) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off1 = aux_int_to_int32(v.aux_int)
        let sym1 = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_MOV_VADDR {
            break
        }
        let off2 = aux_int_to_int32(v_0.aux_int)
        let sym2 = aux_to_sym(v_0.aux)
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (can_merge_sym(sym1, sym2) and is32_bit((off1 as int64) + (off2 as int64)) and (ptr.op != OP_SB or not config.ctxt_field.flag_dynlink)) {
            break
        }
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off1 + (off2 as int32))
        v.aux = sym_to_aux(merge_sym(sym1, sym2))
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_WREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOVW_UREG {
            break
        }
        let x = v_1.args[0]
        let mem = v_2
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(off)
        v.aux = sym_to_aux(sym)
        v.add_arg3(ptr, x, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_WSTOREIDX)
        v.add_arg4(ptr, idx, val, mem)
        return true
    }
    loop {
        let off = aux_int_to_int32(v.aux_int)
        let sym = aux_to_sym(v.aux)
        if v_0.op != OP_LOONG64_AD_DSHIFT_LLV {
            break
        }
        let shift = aux_int_to_int64(v_0.aux_int)
        let idx = v_0.args[1]
        let ptr = v_0.args[0]
        let val = v_1
        let mem = v_2
        if not (off == 0 and sym == nil) {
            break
        }
        v.reset(OP_LOONG64_MOV_WSTOREIDX)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, typ.int64)
        v0.aux_int = int64_to_aux_int(shift)
        v0.add_arg(idx)
        v.add_arg4(ptr, v0, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mov_wstoreidx cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MOVWstoreidx
function rewrite_value_loong64_op_loong64_mov_wstoreidx(mutable v: &Value) -> boolean {
    let v_3 = v.args[3]
    let v_2 = v.args[2]
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let ptr = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(ptr, val, mem)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let idx = v_1
        let val = v_2
        let mem = v_3
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(c as int32)
        v.add_arg3(idx, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_mulv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64MULV
function rewrite_value_loong64_op_loong64_mulv(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let r = v_0
                if r.op != OP_LOONG64_MOVW_UREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = r.args[0]
                let s = v_1
                if s.op != OP_LOONG64_MOVW_UREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = s.args[0]
                if not (r.uses == 1 and s.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_MULWVWU)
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
                let r = v_0
                if r.op != OP_LOONG64_MOV_WREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = r.args[0]
                let s = v_1
                if s.op != OP_LOONG64_MOV_WREG {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = s.args[0]
                if not (r.uses == 1 and s.uses == 1) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_MULWVW)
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
                if v_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_MOV_VCONST)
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
                let x = v_0
                if v_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_1.aux_int) != 1 {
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
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not can_mul_strength_reduce(config, c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.copy_of(mul_strength_reduce(v, x, c))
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
                if v_0.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_0.aux_int)
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let d = aux_int_to_int64(v_1.aux_int)
                v.reset(OP_LOONG64_MOV_VCONST)
                v.aux_int = int64_to_aux_int(c * d)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_negv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64NEGV
function rewrite_value_loong64_op_loong64_negv(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_LOONG64_SUBV {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_LOONG64_SUBV)
        v.add_arg2(y, x)
        return true
    }
    loop {
        let t = v.type
        let s = v_0
        if s.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let c = aux_int_to_int64(s.aux_int)
        let s_0 = s.args[0]
        if s_0.op != OP_LOONG64_SUBV {
            break
        }
        let y = s_0.args[1]
        let x = s_0.args[0]
        if not (s.uses == 1 and is12_bit(-c)) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(-c)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SUBV, t)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_NEGV {
            break
        }
        let x = v_0.args[0]
        v.copy_of(x)
        return true
    }
    loop {
        let s = v_0
        if s.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let c = aux_int_to_int64(s.aux_int)
        let s_0 = s.args[0]
        if s_0.op != OP_LOONG64_NEGV {
            break
        }
        let x = s_0.args[0]
        if not (s.uses == 1 and is12_bit(-c)) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(-c)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(-c)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_nor cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64NOR
function rewrite_value_loong64_op_loong64_nor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    loop {
        {
            let mutable i0 = 0
            while i0 <= 1 {
                let x = v_0
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_NO_RCONST)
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

//go:linkname rewrite_value_loong64_op_loong64_no_rconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64NORconst
function rewrite_value_loong64_op_loong64_no_rconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(~(c | d))
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_or cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64OR
function rewrite_value_loong64_op_loong64_or(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v.type != typ.u_int16 {
            break
        }
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_LOONG64_SRL_VCONST or v_0.type != typ.u_int16 or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_LOONG64_SLL_VCONST or v_1.type != typ.u_int16 or aux_int_to_int64(v_1.aux_int) != 8 or x != v_1.args[0] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_REVB2_H)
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
                if v_0.op != OP_LOONG64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c1 = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_0.args[0]
                if v_1.op != OP_LOONG64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_LOONG64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c2 = aux_int_to_int64(v_1_0.aux_int)
                if x != v_1_0.args[0] or not (c1 as uint32 == 0xff00ff00 and c2 as uint32 == 0x00ff00ff) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_REVB2_H)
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
                if v_0.op != OP_LOONG64_SRL_VCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_0_0_0.op != OP_LOONG64_MOV_VCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c1 = aux_int_to_int64(v_0_0_0.aux_int)
                        let x = v_0_0_1
                        if v_1.op != OP_LOONG64_SLL_VCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let v_1_0 = v_1.args[0]
                        if v_1_0.op != OP_LOONG64_AND {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        let mutable v_1_0_0 = v_1_0.args[0]
                        let mutable v_1_0_1 = v_1_0.args[1]
                        {
                            let mutable i2 = 0
                            while i2 <= 1 {
                                if v_1_0_0.op != OP_LOONG64_MOV_VCONST {
                                    (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                                    continue
                                }
                                let c2 = aux_int_to_int64(v_1_0_0.aux_int)
                                if x != v_1_0_1 or not (c1 as uint64 == 0xff00ff00ff00ff00 and c2 as uint64 == 0x00ff00ff00ff00ff) {
                                    (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                                    continue
                                }
                                v.reset(OP_LOONG64_REVB4_H)
                                v.add_arg(x)
                                return true
                                (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                            }
                        }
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
                if v_0.op != OP_LOONG64_SRL_VCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_0_0_0.op != OP_LOONG64_MOV_VCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c1 = aux_int_to_int64(v_0_0_0.aux_int)
                        let x = v_0_0_1
                        if v_1.op != OP_LOONG64_SLL_VCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let v_1_0 = v_1.args[0]
                        if v_1_0.op != OP_LOONG64_AN_DCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c2 = aux_int_to_int64(v_1_0.aux_int)
                        if x != v_1_0.args[0] or not (c1 as uint64 == 0xff00ff00 and c2 as uint64 == 0x00ff00ff) {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        v.reset(OP_LOONG64_REVB4_H)
                        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, x.type)
                        v0.aux_int = int64_to_aux_int(0xffffffff)
                        v0.add_arg(x)
                        v.add_arg(v0)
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
                let x = v_0
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_O_RCONST)
                v.aux_int = int64_to_aux_int(c)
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
                let x = v_0
                if v_1.op != OP_LOONG64_NO_RCONST or aux_int_to_int64(v_1.aux_int) != 0 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let y = v_1.args[0]
                v.reset(OP_LOONG64_ORN)
                v.add_arg2(x, y)
                return true
                (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
            }
        }
        break
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_orn cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ORN
function rewrite_value_loong64_op_loong64_orn(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_1.aux_int) != -1 {
            break
        }
        v.copy_of(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_o_rconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ORconst
function rewrite_value_loong64_op_loong64_o_rconst(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(-1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c | d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_O_RCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c | d) {
            break
        }
        v.reset(OP_LOONG64_O_RCONST)
        v.aux_int = int64_to_aux_int(c | d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_remv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64REMV
function rewrite_value_loong64_op_loong64_remv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c % d)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_remvu cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64REMVU
function rewrite_value_loong64_op_loong64_remvu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_1.aux_int) != 1 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is_power_of_two(c) {
            break
        }
        v.reset(OP_LOONG64_AN_DCONST)
        v.aux_int = int64_to_aux_int(c - 1)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_1.aux_int)
        if not (d != 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(((c as uint64) % (d as uint64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_rotr cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ROTR
function rewrite_value_loong64_op_loong64_rotr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_LOONG64_ROT_RCONST)
        v.aux_int = int64_to_aux_int(c & 31)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_rotrv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64ROTRV
function rewrite_value_loong64_op_loong64_rotrv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_LOONG64_ROTR_VCONST)
        v.aux_int = int64_to_aux_int(c & 63)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sgt cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SGT
function rewrite_value_loong64_op_loong64_sgt(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_LOONG64_NEGV {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_LOONG64_SUB_VCONST {
            break
        }
        let d = aux_int_to_int64(v_1_0.aux_int)
        let x = v_1_0.args[0]
        if not is32_bit(d - c) {
            break
        }
        v.reset(OP_LOONG64_SGT)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(d - c)
        v.add_arg2(x, v0)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_SG_TCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sgtu cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SGTU
function rewrite_value_loong64_op_loong64_sgtu(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        let x = v_1
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_SGT_UCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sgt_uconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SGTUconst
function rewrite_value_loong64_op_loong64_sgt_uconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        if not (c as uint64 > d as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        if not (c as uint64 <= d as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVB_UREG or not (0xff < c as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVH_UREG or not (0xffff < c as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_AN_DCONST {
            break
        }
        let m = aux_int_to_int64(v_0.aux_int)
        if not (m as uint64 < c as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_SRL_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        if not (0 < d and d <= 63 and 0xffffffffffffffff >> (d as uint64) < c as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sg_tconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SGTconst
function rewrite_value_loong64_op_loong64_sg_tconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        if not (c > d) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        if not (c <= d) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_BREG or not (0x7f < c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_BREG or not (c <= -0x80) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVB_UREG or not (0xff < c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVB_UREG or not (c < 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_HREG or not (0x7fff < c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_HREG or not (c <= -0x8000) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVH_UREG or not (0xffff < c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVH_UREG or not (c < 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVW_UREG or not (c < 0) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_AN_DCONST {
            break
        }
        let m = aux_int_to_int64(v_0.aux_int)
        if not (0 <= m and m < c) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_SRL_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        if not (0 <= c and 0 < d and d <= 63 and 0xffffffffffffffff >> (d as uint64) < c as uint64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sll cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SLL
function rewrite_value_loong64_op_loong64_sll(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 0 and c as uint64 <= 31) {
            break
        }
        v.reset(OP_LOONG64_SL_LCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 31 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_SLL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sllv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SLLV
function rewrite_value_loong64_op_loong64_sllv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_LOONG64_SLL_VCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 63 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sll_vconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SLLVconst
function rewrite_value_loong64_op_loong64_sll_vconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c < t.size() * 8 - 1) {
            break
        }
        v.reset(OP_LOONG64_SLL_VCONST)
        v.aux_int = int64_to_aux_int(c + 1)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c >= t.size() * 8 - 1) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(d << (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sl_lconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SLLconst
function rewrite_value_loong64_op_loong64_sl_lconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c < t.size() * 8 - 1) {
            break
        }
        v.reset(OP_LOONG64_SL_LCONST)
        v.aux_int = int64_to_aux_int(c + 1)
        v.add_arg(x)
        return true
    }
    loop {
        let mutable t = v.type
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_ADDV {
            break
        }
        let x = v_0.args[1]
        if x != v_0.args[0] or not (c >= t.size() * 8 - 1) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sra cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SRA
function rewrite_value_loong64_op_loong64_sra(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP_LOONG64_SR_ACONST)
        v.aux_int = int64_to_aux_int(31)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 0 and c as uint64 <= 31) {
            break
        }
        v.reset(OP_LOONG64_SR_ACONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 31 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_SRA)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_srav cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SRAV
function rewrite_value_loong64_op_loong64_srav(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_LOONG64_SRA_VCONST)
        v.aux_int = int64_to_aux_int(63)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_LOONG64_SRA_VCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 63 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_SRAV)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sra_vconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SRAVconst
function rewrite_value_loong64_op_loong64_sra_vconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_WREG {
            break
        }
        let y = v_0.args[0]
        if not (rc >= 0 and rc <= 31) {
            break
        }
        v.reset(OP_LOONG64_SR_ACONST)
        v.aux_int = int64_to_aux_int(rc as int64)
        v.add_arg(y)
        return true
    }
    loop {
        let t = v.type
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_BREG {
            break
        }
        let y = v_0.args[0]
        if not (rc >= 8) {
            break
        }
        v.reset(OP_LOONG64_SRA_VCONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, t)
        v0.aux_int = int64_to_aux_int(56)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let t = v.type
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_HREG {
            break
        }
        let y = v_0.args[0]
        if not (rc >= 16) {
            break
        }
        v.reset(OP_LOONG64_SRA_VCONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, t)
        v0.aux_int = int64_to_aux_int(48)
        v0.add_arg(y)
        v.add_arg(v0)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_WREG {
            break
        }
        let y = v_0.args[0]
        if not (rc >= 32) {
            break
        }
        v.reset(OP_LOONG64_SR_ACONST)
        v.aux_int = int64_to_aux_int(31)
        v.add_arg(y)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(d >> (c as uint64))
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_srl cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SRL
function rewrite_value_loong64_op_loong64_srl(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 32) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 0 and c as uint64 <= 31) {
            break
        }
        v.reset(OP_LOONG64_SR_LCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 31 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_SRL)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_srlv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SRLV
function rewrite_value_loong64_op_loong64_srlv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not (c as uint64 >= 64) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_LOONG64_SRL_VCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_AN_DCONST or aux_int_to_int64(v_1.aux_int) != 63 {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_SRLV)
        v.add_arg2(x, y)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_srl_vconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SRLVconst
function rewrite_value_loong64_op_loong64_srl_vconst(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_SLL_VCONST {
            break
        }
        let lc = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not (lc <= rc) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc - lc + ((64 - lc - 1) << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVW_UREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 32) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc + (31 << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVH_UREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 16) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc + (15 << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVB_UREG {
            break
        }
        let x = v_0.args[0]
        if not (rc < 8) {
            break
        }
        v.reset(OP_LOONG64_BSTRPICKV)
        v.aux_int = int64_to_aux_int(rc + (7 << 6))
        v.add_arg(x)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVW_UREG {
            break
        }
        let y = v_0.args[0]
        if not (rc >= 0 and rc <= 31) {
            break
        }
        v.reset(OP_LOONG64_SR_LCONST)
        v.aux_int = int64_to_aux_int(rc as int64)
        v.add_arg(y)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVW_UREG {
            break
        }
        if not (rc >= 32) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVH_UREG {
            break
        }
        if not (rc >= 16) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let rc = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOVB_UREG {
            break
        }
        if not (rc >= 8) {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(((d as uint64) >> (c as uint64)) as int64)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_subd cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SUBD
function rewrite_value_loong64_op_loong64_subd(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MULD {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable z = v_1
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FMSUBD)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let mutable z = v_0
        if v_1.op != OP_LOONG64_MULD {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FNMSUBD)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let mutable z = v_0
        if v_1.op != OP_LOONG64_NEGD {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_LOONG64_MULD {
            break
        }
        let y = v_1_0.args[1]
        let x = v_1_0.args[0]
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FMADDD)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_NEGD {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_LOONG64_MULD {
            break
        }
        let y = v_0_0.args[1]
        let x = v_0_0.args[0]
        let mutable z = v_1
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FNMADDD)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_subf cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SUBF
function rewrite_value_loong64_op_loong64_subf(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        if v_0.op != OP_LOONG64_MULF {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        let mutable z = v_1
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FMSUBF)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let mutable z = v_0
        if v_1.op != OP_LOONG64_MULF {
            break
        }
        let y = v_1.args[1]
        let x = v_1.args[0]
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FNMSUBF)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        let mutable z = v_0
        if v_1.op != OP_LOONG64_NEGF {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_LOONG64_MULF {
            break
        }
        let y = v_1_0.args[1]
        let x = v_1_0.args[0]
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FMADDF)
        v.add_arg3(x, y, z)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_NEGF {
            break
        }
        let v_0_0 = v_0.args[0]
        if v_0_0.op != OP_LOONG64_MULF {
            break
        }
        let y = v_0_0.args[1]
        let x = v_0_0.args[0]
        let mutable z = v_1
        if not z.block.func.use_fma(v) {
            break
        }
        v.reset(OP_LOONG64_FNMADDF)
        v.add_arg3(x, y, z)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_subv cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SUBV
function rewrite_value_loong64_op_loong64_subv(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        if not is32_bit(c) {
            break
        }
        v.reset(OP_LOONG64_SUB_VCONST)
        v.aux_int = int64_to_aux_int(c)
        v.add_arg(x)
        return true
    }
    loop {
        let x = v_0
        if v_1.op != OP_LOONG64_NEGV {
            break
        }
        let y = v_1.args[0]
        v.reset(OP_LOONG64_ADDV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let x = v_0
        if x != v_1 {
            break
        }
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0.aux_int) != 0 {
            break
        }
        let x = v_1
        v.reset(OP_LOONG64_NEGV)
        v.add_arg(x)
        return true
    }
    loop {
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_0.aux_int)
        if v_1.op != OP_LOONG64_NEGV {
            break
        }
        let v_1_0 = v_1.args[0]
        if v_1_0.op != OP_LOONG64_SUB_VCONST {
            break
        }
        let d = aux_int_to_int64(v_1_0.aux_int)
        let x = v_1_0.args[0]
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(c - d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_sub_vconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64SUBVconst
function rewrite_value_loong64_op_loong64_sub_vconst(mutable v: &Value) -> boolean {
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
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(d - c)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_SUB_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(-c - d) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(-c - d)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_ADD_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(-c + d) {
            break
        }
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(-c + d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_xor cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64XOR
function rewrite_value_loong64_op_loong64_xor(mutable v: &Value) -> boolean {
    let mutable v_1 = v.args[1]
    let mutable v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v.type != typ.u_int16 {
            break
        }
        {
            let mutable i0 = 0
            while i0 <= 1 {
                if v_0.op != OP_LOONG64_SRL_VCONST or v_0.type != typ.u_int16 or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let x = v_0.args[0]
                if v_1.op != OP_LOONG64_SLL_VCONST or v_1.type != typ.u_int16 or aux_int_to_int64(v_1.aux_int) != 8 or x != v_1.args[0] {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_REVB2_H)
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
                if v_0.op != OP_LOONG64_SR_LCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c1 = aux_int_to_int64(v_0_0.aux_int)
                let x = v_0_0.args[0]
                if v_1.op != OP_LOONG64_SL_LCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_1_0 = v_1.args[0]
                if v_1_0.op != OP_LOONG64_AN_DCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c2 = aux_int_to_int64(v_1_0.aux_int)
                if x != v_1_0.args[0] or not (c1 as uint32 == 0xff00ff00 and c2 as uint32 == 0x00ff00ff) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_REVB2_H)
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
                if v_0.op != OP_LOONG64_SRL_VCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_0_0_0.op != OP_LOONG64_MOV_VCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c1 = aux_int_to_int64(v_0_0_0.aux_int)
                        let x = v_0_0_1
                        if v_1.op != OP_LOONG64_SLL_VCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let v_1_0 = v_1.args[0]
                        if v_1_0.op != OP_LOONG64_AND {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        _ = v_1_0.args[1]
                        let mutable v_1_0_0 = v_1_0.args[0]
                        let mutable v_1_0_1 = v_1_0.args[1]
                        {
                            let mutable i2 = 0
                            while i2 <= 1 {
                                if v_1_0_0.op != OP_LOONG64_MOV_VCONST {
                                    (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                                    continue
                                }
                                let c2 = aux_int_to_int64(v_1_0_0.aux_int)
                                if x != v_1_0_1 or not (c1 as uint64 == 0xff00ff00ff00ff00 and c2 as uint64 == 0x00ff00ff00ff00ff) {
                                    (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                                    continue
                                }
                                v.reset(OP_LOONG64_REVB4_H)
                                v.add_arg(x)
                                return true
                                (i2, v_1_0_0, v_1_0_1) = (i2 + 1, v_1_0_1, v_1_0_0)
                            }
                        }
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
                if v_0.op != OP_LOONG64_SRL_VCONST or aux_int_to_int64(v_0.aux_int) != 8 {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_AND {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                _ = v_0_0.args[1]
                let mutable v_0_0_0 = v_0_0.args[0]
                let mutable v_0_0_1 = v_0_0.args[1]
                {
                    let mutable i1 = 0
                    while i1 <= 1 {
                        if v_0_0_0.op != OP_LOONG64_MOV_VCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c1 = aux_int_to_int64(v_0_0_0.aux_int)
                        let x = v_0_0_1
                        if v_1.op != OP_LOONG64_SLL_VCONST or aux_int_to_int64(v_1.aux_int) != 8 {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let v_1_0 = v_1.args[0]
                        if v_1_0.op != OP_LOONG64_AN_DCONST {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        let c2 = aux_int_to_int64(v_1_0.aux_int)
                        if x != v_1_0.args[0] or not (c1 as uint64 == 0xff00ff00 and c2 as uint64 == 0x00ff00ff) {
                            (i1, v_0_0_0, v_0_0_1) = (i1 + 1, v_0_0_1, v_0_0_0)
                            continue
                        }
                        v.reset(OP_LOONG64_REVB4_H)
                        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, x.type)
                        v0.aux_int = int64_to_aux_int(0xffffffff)
                        v0.add_arg(x)
                        v.add_arg(v0)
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
                let x = v_0
                if v_1.op != OP_LOONG64_MOV_VCONST {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                let c = aux_int_to_int64(v_1.aux_int)
                if not is32_bit(c) {
                    (i0, v_0, v_1) = (i0 + 1, v_1, v_0)
                    continue
                }
                v.reset(OP_LOONG64_XO_RCONST)
                v.aux_int = int64_to_aux_int(c)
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
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_loong64_xo_rconst cmd/compile/internal/ssa.rewriteValueLOONG64_OpLOONG64XORconst
function rewrite_value_loong64_op_loong64_xo_rconst(mutable v: &Value) -> boolean {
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
        let x = v_0
        v.reset(OP_LOONG64_NO_RCONST)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg(x)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        v.reset(OP_LOONG64_MOV_VCONST)
        v.aux_int = int64_to_aux_int(c ^ d)
        return true
    }
    loop {
        let c = aux_int_to_int64(v.aux_int)
        if v_0.op != OP_LOONG64_XO_RCONST {
            break
        }
        let d = aux_int_to_int64(v_0.aux_int)
        let x = v_0.args[0]
        if not is32_bit(c ^ d) {
            break
        }
        v.reset(OP_LOONG64_XO_RCONST)
        v.aux_int = int64_to_aux_int(c ^ d)
        v.add_arg(x)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_leq16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq16
function rewrite_value_loong64_op_leq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGT, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq16_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq16U
function rewrite_value_loong64_op_leq16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq32
function rewrite_value_loong64_op_leq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGT, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq32_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq32F
function rewrite_value_loong64_op_leq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPGEF, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq32_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq32U
function rewrite_value_loong64_op_leq32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq64
function rewrite_value_loong64_op_leq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGT, typ.bool)
        v1.add_arg2(x, y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq64_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq64F
function rewrite_value_loong64_op_leq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPGED, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq64_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq64U
function rewrite_value_loong64_op_leq64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        v1.add_arg2(x, y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq8
function rewrite_value_loong64_op_leq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGT, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_leq8_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLeq8U
function rewrite_value_loong64_op_leq8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_XOR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(1)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v2.add_arg(x)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        v1.add_arg2(v2, v3)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess16
function rewrite_value_loong64_op_less16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less16_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess16U
function rewrite_value_loong64_op_less16_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess32
function rewrite_value_loong64_op_less32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less32_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess32F
function rewrite_value_loong64_op_less32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPGTF, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less32_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess32U
function rewrite_value_loong64_op_less32_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess64
function rewrite_value_loong64_op_less64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGT)
        v.add_arg2(y, x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less64_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess64F
function rewrite_value_loong64_op_less64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_TRUE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPGTD, types::type_flags)
        v0.add_arg2(y, x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less64_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess64U
function rewrite_value_loong64_op_less64_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        v.add_arg2(y, x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess8
function rewrite_value_loong64_op_less8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGT)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_less8_u cmd/compile/internal/ssa.rewriteValueLOONG64_OpLess8U
function rewrite_value_loong64_op_less8_u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(y)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_load cmd/compile/internal/ssa.rewriteValueLOONG64_OpLoad
function rewrite_value_loong64_op_load(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let mutable t = v.type
        let ptr = v_0
        let mem = v_1
        if not t.is_boolean() {
            break
        }
        v.reset(OP_LOONG64_MOVB_ULOAD)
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
        v.reset(OP_LOONG64_MOV_BLOAD)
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
        v.reset(OP_LOONG64_MOVB_ULOAD)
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
        v.reset(OP_LOONG64_MOV_HLOAD)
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
        v.reset(OP_LOONG64_MOVH_ULOAD)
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
        v.reset(OP_LOONG64_MOV_WLOAD)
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
        v.reset(OP_LOONG64_MOVW_ULOAD)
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
        v.reset(OP_LOONG64_MOV_VLOAD)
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
        v.reset(OP_LOONG64_MOV_FLOAD)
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
        v.reset(OP_LOONG64_MOV_DLOAD)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_local_addr cmd/compile/internal/ssa.rewriteValueLOONG64_OpLocalAddr
function rewrite_value_loong64_op_local_addr(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_MOV_VADDR)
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
        v.reset(OP_LOONG64_MOV_VADDR)
        v.aux = sym_to_aux(sym)
        v.add_arg(base)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh16x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh16x16
function rewrite_value_loong64_op_lsh16x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh16x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh16x32
function rewrite_value_loong64_op_lsh16x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh16x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh16x64
function rewrite_value_loong64_op_lsh16x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(64)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh16x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh16x8
function rewrite_value_loong64_op_lsh16x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh32x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh32x16
function rewrite_value_loong64_op_lsh32x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh32x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh32x32
function rewrite_value_loong64_op_lsh32x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh32x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh32x64
function rewrite_value_loong64_op_lsh32x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(32)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh32x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh32x8
function rewrite_value_loong64_op_lsh32x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh64x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh64x16
function rewrite_value_loong64_op_lsh64x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh64x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh64x32
function rewrite_value_loong64_op_lsh64x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh64x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh64x64
function rewrite_value_loong64_op_lsh64x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(64)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh64x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh64x8
function rewrite_value_loong64_op_lsh64x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh8x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh8x16
function rewrite_value_loong64_op_lsh8x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh8x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh8x32
function rewrite_value_loong64_op_lsh8x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh8x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh8x64
function rewrite_value_loong64_op_lsh8x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(64)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_lsh8x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpLsh8x8
function rewrite_value_loong64_op_lsh8x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SLLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_mod16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod16
function rewrite_value_loong64_op_mod16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_mod16u cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod16u
function rewrite_value_loong64_op_mod16u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMVU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_mod32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod32
function rewrite_value_loong64_op_mod32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT32TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_mod32u cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod32u
function rewrite_value_loong64_op_mod32u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMVU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_mod64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod64
function rewrite_value_loong64_op_mod64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMV)
        v.add_arg2(x, y)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_mod8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod8
function rewrite_value_loong64_op_mod8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_mod8u cmd/compile/internal/ssa.rewriteValueLOONG64_OpMod8u
function rewrite_value_loong64_op_mod8u(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_REMVU)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_move cmd/compile/internal/ssa.rewriteValueLOONG64_OpMove
function rewrite_value_loong64_op_move(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVB_ULOAD, typ.u_int8)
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
        v.reset(OP_LOONG64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(2)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_HSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOVH_ULOAD, typ.u_int16)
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
        v.reset(OP_LOONG64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVW_ULOAD, typ.u_int32)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVH_ULOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(4)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVW_ULOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(3)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOVW_ULOAD, typ.u_int32)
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
        v.reset(OP_LOONG64_MOV_VSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v0.add_arg2(src, mem)
        v.add_arg3(dst, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 9 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVB_ULOAD, typ.u_int8)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 10 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVH_ULOAD, typ.u_int16)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 11 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(7)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_WLOAD, typ.int32)
        v0.aux_int = int32_to_aux_int(7)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 12 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOVW_ULOAD, typ.u_int32)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 13 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(5)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(5)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 14 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(6)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 15 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(7)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(7)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v2.add_arg2(src, mem)
        v1.add_arg3(dst, v2, mem)
        v.add_arg3(dst, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let dst = v_0
        let src = v_1
        let mem = v_2
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
        v0.aux_int = int32_to_aux_int(8)
        v0.add_arg2(src, mem)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VLOAD, typ.u_int64)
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
        if not (s > 16 and s < 192 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_LOONG64_LOWERED_MOVE)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let dst = v_0
        let src = v_1
        let mem = v_2
        if not (s >= 192 and log_large_copy_inner(v, s)) {
            break
        }
        v.reset(OP_LOONG64_LOWERED_MOVE_LOOP)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg3(dst, src, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_neq16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeq16
function rewrite_value_loong64_op_neq16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_neq32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeq32
function rewrite_value_loong64_op_neq32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_neq32_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeq32F
function rewrite_value_loong64_op_neq32_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_FALSE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPEQF, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_neq64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeq64
function rewrite_value_loong64_op_neq64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_neq64_f cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeq64F
function rewrite_value_loong64_op_neq64_f(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_FP_FLAG_FALSE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_CMPEQD, types::type_flags)
        v0.add_arg2(x, y)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_neq8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeq8
function rewrite_value_loong64_op_neq8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_neq_ptr cmd/compile/internal/ssa.rewriteValueLOONG64_OpNeqPtr
function rewrite_value_loong64_op_neq_ptr(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_SGTU)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_XOR, typ.u_int64)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, v1)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_not cmd/compile/internal/ssa.rewriteValueLOONG64_OpNot
function rewrite_value_loong64_op_not(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let x = v_0
        v.reset(OP_LOONG64_XO_RCONST)
        v.aux_int = int64_to_aux_int(1)
        v.add_arg(x)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_off_ptr cmd/compile/internal/ssa.rewriteValueLOONG64_OpOffPtr
function rewrite_value_loong64_op_off_ptr(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        if ptr.op != OP_SP {
            break
        }
        v.reset(OP_LOONG64_MOV_VADDR)
        v.aux_int = int32_to_aux_int(off as int32)
        v.add_arg(ptr)
        return true
    }
    loop {
        let off = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        v.reset(OP_LOONG64_ADD_VCONST)
        v.aux_int = int64_to_aux_int(off)
        v.add_arg(ptr)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_pop_count16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpPopCount16
function rewrite_value_loong64_op_pop_count16(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_MOV_WFPGP)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_VPCNT16, typ.float32)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WGPFP, typ.float32)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v2.add_arg(x)
        v1.add_arg(v2)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_pop_count32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpPopCount32
function rewrite_value_loong64_op_pop_count32(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_MOV_WFPGP)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_VPCNT32, typ.float32)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WGPFP, typ.float32)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_pop_count64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpPopCount64
function rewrite_value_loong64_op_pop_count64(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_MOV_VFPGP)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_VPCNT64, typ.float64)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VGPFP, typ.float64)
        v1.add_arg(x)
        v0.add_arg(v1)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_prefetch_cache cmd/compile/internal/ssa.rewriteValueLOONG64_OpPrefetchCache
function rewrite_value_loong64_op_prefetch_cache(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let addr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_PRELD)
        v.aux_int = int64_to_aux_int(0)
        v.add_arg2(addr, mem)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_prefetch_cache_streamed cmd/compile/internal/ssa.rewriteValueLOONG64_OpPrefetchCacheStreamed
function rewrite_value_loong64_op_prefetch_cache_streamed(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    loop {
        let addr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_PRELDX)
        v.aux_int = int64_to_aux_int((((512 << 1) + (1 << 12)) << 5) + 2)
        v.add_arg2(addr, mem)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_rotate_left16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRotateLeft16
function rewrite_value_loong64_op_rotate_left16(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR16)
        let mutable v0 = b.new_value0(v.pos, OP_LSH16X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(c & 15)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH16_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(-c & 15)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_ROTR)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, typ.u_int32)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO32, typ.u_int32)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SLL_VCONST, t)
        v2.aux_int = int64_to_aux_int(16)
        v2.add_arg(v1)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_NEGV, typ.int64)
        v3.add_arg(y)
        v.add_arg2(v0, v3)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_rotate_left32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRotateLeft32
function rewrite_value_loong64_op_rotate_left32(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_ROTR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_NEGV, y.type)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_rotate_left64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRotateLeft64
function rewrite_value_loong64_op_rotate_left64(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_ROTRV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_NEGV, y.type)
        v0.add_arg(y)
        v.add_arg2(x, v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_rotate_left8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRotateLeft8
function rewrite_value_loong64_op_rotate_left8(mutable v: &Value) -> boolean {
    let v_1 = v.args[1]
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        let t = v.type
        let x = v_0
        if v_1.op != OP_LOONG64_MOV_VCONST {
            break
        }
        let c = aux_int_to_int64(v_1.aux_int)
        v.reset(OP_OR8)
        let mutable v0 = b.new_value0(v.pos, OP_LSH8X64, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(c & 7)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_RSH8_UX64, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(-c & 7)
        v2.add_arg2(x, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        v.reset(OP_LOONG64_OR)
        v.type = t
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SLLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, typ.int64)
        v1.aux_int = int64_to_aux_int(7)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(x)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_AN_DCONST, typ.int64)
        v4.aux_int = int64_to_aux_int(7)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_NEGV, typ.int64)
        v5.add_arg(y)
        v4.add_arg(v5)
        v2.add_arg2(v3, v4)
        v.add_arg2(v0, v2)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_rsh16_ux16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16Ux16
function rewrite_value_loong64_op_rsh16_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(v4, v2)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16_ux32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16Ux32
function rewrite_value_loong64_op_rsh16_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(v4, v2)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16_ux64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16Ux64
function rewrite_value_loong64_op_rsh16_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, y)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16_ux8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16Ux8
function rewrite_value_loong64_op_rsh16_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(v4, v2)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16x16
function rewrite_value_loong64_op_rsh16x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v4.add_arg(y)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(v2, v4)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16x32
function rewrite_value_loong64_op_rsh16x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v4.add_arg(y)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(v2, v4)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16x64
function rewrite_value_loong64_op_rsh16x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(63)
        v3.add_arg2(y, v4)
        v2.add_arg(v3)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh16x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh16x8
function rewrite_value_loong64_op_rsh16x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT16TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v4.add_arg(y)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(v2, v4)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32_ux16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32Ux16
function rewrite_value_loong64_op_rsh32_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32_ux32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32Ux32
function rewrite_value_loong64_op_rsh32_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32_ux64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32Ux64
function rewrite_value_loong64_op_rsh32_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRL, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(32)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32_ux8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32Ux8
function rewrite_value_loong64_op_rsh32_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRL)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRL, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(32)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32x16
function rewrite_value_loong64_op_rsh32x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRA)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(31)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32x32
function rewrite_value_loong64_op_rsh32x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRA)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(31)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32x64
function rewrite_value_loong64_op_rsh32x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRA)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(31)
        v2.add_arg2(y, v3)
        v1.add_arg(v2)
        v0.add_arg2(v1, y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh32x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh32x8
function rewrite_value_loong64_op_rsh32x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRA)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRA)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(31)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64_ux16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64Ux16
function rewrite_value_loong64_op_rsh64_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64_ux32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64Ux32
function rewrite_value_loong64_op_rsh64_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64_ux64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64Ux64
function rewrite_value_loong64_op_rsh64_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v2.aux_int = int64_to_aux_int(64)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64_ux8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64Ux8
function rewrite_value_loong64_op_rsh64_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(y)
        v0.add_arg2(x, v1)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, v1)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64x16
function rewrite_value_loong64_op_rsh64x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v3.add_arg(y)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(63)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64x32
function rewrite_value_loong64_op_rsh64x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v3.add_arg(y)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(63)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64x64
function rewrite_value_loong64_op_rsh64x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(63)
        v2.add_arg2(y, v3)
        v1.add_arg(v2)
        v0.add_arg2(v1, y)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh64x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh64x8
function rewrite_value_loong64_op_rsh64x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v3.add_arg(y)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(63)
        v2.add_arg2(v3, v4)
        v1.add_arg(v2)
        v0.add_arg2(v1, v3)
        v.add_arg2(x, v0)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8_ux16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8Ux16
function rewrite_value_loong64_op_rsh8_ux16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(v4, v2)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8_ux32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8Ux32
function rewrite_value_loong64_op_rsh8_ux32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(v4, v2)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8_ux64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8Ux64
function rewrite_value_loong64_op_rsh8_ux64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        v0.add_arg2(v1, y)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v3.aux_int = int64_to_aux_int(64)
        v2.add_arg2(v3, y)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8_ux8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8Ux8
function rewrite_value_loong64_op_rsh8_ux8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRLV)
        let mutable v0 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_MASKEQZ)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SRLV, t)
        let mutable v1 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v1.add_arg(x)
        let mutable v2 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v2.add_arg(y)
        v0.add_arg2(v1, v2)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(64)
        v3.add_arg2(v4, v2)
        v.add_arg2(v0, v3)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8x16 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8x16
function rewrite_value_loong64_op_rsh8x16(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT16TO64, typ.u_int64)
        v4.add_arg(y)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(v2, v4)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8x32 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8x32
function rewrite_value_loong64_op_rsh8x32(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT32TO64, typ.u_int64)
        v4.add_arg(y)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(v2, v4)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8x64 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8x64
function rewrite_value_loong64_op_rsh8x64(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v4.aux_int = int64_to_aux_int(63)
        v3.add_arg2(y, v4)
        v2.add_arg(v3)
        v1.add_arg2(v2, y)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_rsh8x8 cmd/compile/internal/ssa.rewriteValueLOONG64_OpRsh8x8
function rewrite_value_loong64_op_rsh8x8(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        v.add_arg2(v0, y)
        return true
    }
    loop {
        let t = v.type
        let x = v_0
        let y = v_1
        if not (not shift_is_bounded(v)) {
            break
        }
        v.reset(OP_LOONG64_SRAV)
        let mutable v0 = b.new_value0(v.pos, OP_SIGN_EXT8TO64, typ.int64)
        v0.add_arg(x)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_OR, t)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SGTU, typ.bool)
        let mutable v4 = b.new_value0(v.pos, OP_ZERO_EXT8TO64, typ.u_int64)
        v4.add_arg(y)
        let mutable v5 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v5.aux_int = int64_to_aux_int(63)
        v3.add_arg2(v4, v5)
        v2.add_arg(v3)
        v1.add_arg2(v2, v4)
        v.add_arg2(v0, v1)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_select0 cmd/compile/internal/ssa.rewriteValueLOONG64_OpSelect0
function rewrite_value_loong64_op_select0(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_LOONG64_MULHVU)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_MUL64UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_LOONG64_MULV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_ADD64CARRY {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_LOONG64_ADDV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_ADDV, t)
        v0.add_arg2(x, y)
        v.add_arg2(v0, c)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_LOONG64_SUBV)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SUBV, t)
        v0.add_arg2(x, y)
        v.add_arg2(v0, c)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_select1 cmd/compile/internal/ssa.rewriteValueLOONG64_OpSelect1
function rewrite_value_loong64_op_select1(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    let typ = &b.func.config.types
    loop {
        if v_0.op != OP_MUL64UHILO {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_LOONG64_MULV)
        v.add_arg2(x, y)
        return true
    }
    loop {
        if v_0.op != OP_MUL64UOVER {
            break
        }
        let y = v_0.args[1]
        let x = v_0.args[0]
        v.reset(OP_LOONG64_SGTU)
        v.type = typ.bool
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MULHVU, typ.u_int64)
        v0.add_arg2(x, y)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v1.aux_int = int64_to_aux_int(0)
        v.add_arg2(v0, v1)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_ADD64CARRY {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_LOONG64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SGTU, t)
        let mutable s = b.new_value0(v.pos, OP_LOONG64_ADDV, t)
        s.add_arg2(x, y)
        v0.add_arg2(x, s)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_ADDV, t)
        v3.add_arg2(s, c)
        v2.add_arg2(s, v3)
        v.add_arg2(v0, v2)
        return true
    }
    loop {
        let t = v.type
        if v_0.op != OP_SUB64BORROW {
            break
        }
        let c = v_0.args[2]
        let x = v_0.args[0]
        let y = v_0.args[1]
        v.reset(OP_LOONG64_OR)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_SGTU, t)
        let mutable s = b.new_value0(v.pos, OP_LOONG64_SUBV, t)
        s.add_arg2(x, y)
        v0.add_arg2(s, x)
        let mutable v2 = b.new_value0(v.pos, OP_LOONG64_SGTU, t)
        let mutable v3 = b.new_value0(v.pos, OP_LOONG64_SUBV, t)
        v3.add_arg2(s, c)
        v2.add_arg2(v3, s)
        v.add_arg2(v0, v2)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_select_n cmd/compile/internal/ssa.rewriteValueLOONG64_OpSelectN
function rewrite_value_loong64_op_select_n(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let b = v.block
    let config = b.func.config
    loop {
        if aux_int_to_int64(v.aux_int) != 0 {
            break
        }
        let call = v_0
        if call.op != OP_LOONG64_CAL_LSTATIC or call.args.length() != 4 {
            break
        }
        let sym = aux_to_call(call.aux)
        let mem = call.args[3]
        let dst = call.args[0]
        let src = call.args[1]
        let call_2 = call.args[2]
        if call_2.op != OP_LOONG64_MOV_VCONST {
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

//go:linkname rewrite_value_loong64_op_slicemask cmd/compile/internal/ssa.rewriteValueLOONG64_OpSlicemask
function rewrite_value_loong64_op_slicemask(mutable v: &Value) -> boolean {
    let v_0 = v.args[0]
    let mutable b = v.block
    loop {
        let t = v.type
        let x = v_0
        v.reset(OP_LOONG64_SRA_VCONST)
        v.aux_int = int64_to_aux_int(63)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_NEGV, t)
        v0.add_arg(x)
        v.add_arg(v0)
        return true
    }
}

//go:linkname rewrite_value_loong64_op_store cmd/compile/internal/ssa.rewriteValueLOONG64_OpStore
function rewrite_value_loong64_op_store(mutable v: &Value) -> boolean {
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
        v.reset(OP_LOONG64_MOV_BSTORE)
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
        v.reset(OP_LOONG64_MOV_HSTORE)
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
        v.reset(OP_LOONG64_MOV_WSTORE)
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
        v.reset(OP_LOONG64_MOV_VSTORE)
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
        v.reset(OP_LOONG64_MOV_FSTORE)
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
        v.reset(OP_LOONG64_MOV_DSTORE)
        v.add_arg3(ptr, val, mem)
        return true
    }
    return false
}

//go:linkname rewrite_value_loong64_op_zero cmd/compile/internal/ssa.rewriteValueLOONG64_OpZero
function rewrite_value_loong64_op_zero(mutable v: &Value) -> boolean {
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
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_BSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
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
        v.reset(OP_LOONG64_MOV_HSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 3 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(2)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_HSTORE, types::type_mem)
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
        v.reset(OP_LOONG64_MOV_WSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 5 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 6 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(4)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 7 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(3)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_WSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 8 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_VSTORE)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        v.add_arg3(ptr, v0, mem)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 9 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_BSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 10 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_HSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 11 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(7)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 12 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_WSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 13 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(5)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 14 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(6)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 15 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(7)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        if aux_int_to_int64(v.aux_int) != 16 {
            break
        }
        let ptr = v_0
        let mem = v_1
        v.reset(OP_LOONG64_MOV_VSTORE)
        v.aux_int = int32_to_aux_int(8)
        let mutable v0 = b.new_value0(v.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
        v0.aux_int = int64_to_aux_int(0)
        let mutable v1 = b.new_value0(v.pos, OP_LOONG64_MOV_VSTORE, types::type_mem)
        v1.add_arg3(ptr, v0, mem)
        v.add_arg3(ptr, v0, v1)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (s > 16 and s < 192) {
            break
        }
        v.reset(OP_LOONG64_LOWERED_ZERO)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    loop {
        let s = aux_int_to_int64(v.aux_int)
        let ptr = v_0
        let mem = v_1
        if not (s >= 192) {
            break
        }
        v.reset(OP_LOONG64_LOWERED_ZERO_LOOP)
        v.aux_int = int64_to_aux_int(s)
        v.add_arg2(ptr, mem)
        return true
    }
    return false
}

//go:linkname rewrite_block_loong64 cmd/compile/internal/ssa.rewriteBlockLOONG64
function rewrite_block_loong64(mutable b: &Block) -> boolean {
    let typ = &b.func.config.types
    when b.kind is {
        BLOCK_LOONG64_BEQ => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_LOONG64_EQZ, cond)
                return true
            }
            while b.controls[1].op == OP_LOONG64_MOV_VCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_EQZ, cond)
                return true
            }
        }
        BLOCK_LOONG64_BGE => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_LOONG64_LEZ, cond)
                return true
            }
            while b.controls[1].op == OP_LOONG64_MOV_VCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_GEZ, cond)
                return true
            }
        }
        BLOCK_LOONG64_BGEU => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_LOONG64_EQZ, cond)
                return true
            }
        }
        BLOCK_LOONG64_BLT => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_LOONG64_GTZ, cond)
                return true
            }
            while b.controls[1].op == OP_LOONG64_MOV_VCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_LTZ, cond)
                return true
            }
        }
        BLOCK_LOONG64_BLTU => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_LOONG64_NEZ, cond)
                return true
            }
        }
        BLOCK_LOONG64_BNE => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let cond = b.controls[1]
                b.reset_with_control(BLOCK_LOONG64_NEZ, cond)
                return true
            }
            while b.controls[1].op == OP_LOONG64_MOV_VCONST {
                let cond = b.controls[0]
                let v_1 = b.controls[1]
                if aux_int_to_int64(v_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_NEZ, cond)
                return true
            }
        }
        BLOCK_LOONG64_EQZ => {
            while b.controls[0].op == OP_LOONG64_FP_FLAG_TRUE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_FPF, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_FP_FLAG_FALSE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_FPT, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SGT {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_NEZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SGTU {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_NEZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SG_TCONST {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_NEZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SGT_UCONST {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_NEZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_NEZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGTU {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_EQZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SG_TCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_GEZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_LEZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGTU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_MOV_VCONST {
                    break
                }
                let c = aux_int_to_int64(v_0_0.aux_int)
                if not (c >= -2048 and c <= 2047) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_LOONG64_SGT_UCONST, typ.bool)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_LOONG64_EQZ, v0)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SUBV {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_LOONG64_BEQ, x, y)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_LOONG64_BGE, y, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGTU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_LOONG64_BGEU, y, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SG_TCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(c)
                b.reset_with_control2(BLOCK_LOONG64_BGE, y, v0)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT_UCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(c)
                b.reset_with_control2(BLOCK_LOONG64_BGEU, y, v0)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_LOONG64_NEGV {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_EQZ, x)
                return true
            }
        }
        BLOCK_LOONG64_GEZ => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c >= 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c < 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_LOONG64_GTZ => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c > 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c <= 0) {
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
                let mutable v0 = b.new_value0(cond.pos, OP_LOONG64_MOVB_UREG, typ.u_int64)
                v0.add_arg(cond)
                b.reset_with_control(BLOCK_LOONG64_NEZ, v0)
                return true
            }
        }
        BLOCK_JUMP_TABLE => {
            loop {
                let idx = b.controls[0]
                let mutable v0 = b.new_value0(b.pos, OP_LOONG64_MOV_VADDR, typ.uintptr)
                v0.aux = sym_to_aux(make_jump_table_sym(b))
                let v1 = b.new_value0(b.pos, OP_SB, typ.uintptr)
                v0.add_arg(v1)
                b.reset_with_control2(BLOCK_LOONG64_JUMPTABLE, idx, v0)
                b.aux = sym_to_aux(make_jump_table_sym(b))
                return true
            }
        }
        BLOCK_LOONG64_LEZ => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c <= 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c > 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_LOONG64_LTZ => {
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c < 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c >= 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
        }
        BLOCK_LOONG64_NEZ => {
            while b.controls[0].op == OP_LOONG64_FP_FLAG_TRUE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_FPT, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_FP_FLAG_FALSE {
                let v_0 = b.controls[0]
                let cmp = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_FPF, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SGT {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_EQZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SGTU {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_EQZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SG_TCONST {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_EQZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_XO_RCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let cmp = v_0.args[0]
                if cmp.op != OP_LOONG64_SGT_UCONST {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_EQZ, cmp)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT_UCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 1 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_EQZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGTU {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_NEZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SG_TCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_LTZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT {
                let v_0 = b.controls[0]
                _ = v_0.args[1]
                let x = v_0.args[0]
                let v_0_1 = v_0.args[1]
                if v_0_1.op != OP_LOONG64_MOV_VCONST or aux_int_to_int64(v_0_1.aux_int) != 0 {
                    break
                }
                b.reset_with_control(BLOCK_LOONG64_GTZ, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGTU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let v_0_0 = v_0.args[0]
                if v_0_0.op != OP_LOONG64_MOV_VCONST {
                    break
                }
                let c = aux_int_to_int64(v_0_0.aux_int)
                if not (c >= -2048 and c <= 2047) {
                    break
                }
                let mutable v0 = b.new_value0(v_0.pos, OP_LOONG64_SGT_UCONST, typ.bool)
                v0.aux_int = int64_to_aux_int(c)
                v0.add_arg(y)
                b.reset_with_control(BLOCK_LOONG64_NEZ, v0)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SUBV {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_LOONG64_BNE, x, y)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_LOONG64_BLT, y, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGTU {
                let v_0 = b.controls[0]
                let y = v_0.args[1]
                let x = v_0.args[0]
                b.reset_with_control2(BLOCK_LOONG64_BLTU, y, x)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SG_TCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(c)
                b.reset_with_control2(BLOCK_LOONG64_BLT, y, v0)
                return true
            }
            while b.controls[0].op == OP_LOONG64_SGT_UCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                let y = v_0.args[0]
                let mutable v0 = b.new_value0(b.pos, OP_LOONG64_MOV_VCONST, typ.u_int64)
                v0.aux_int = int64_to_aux_int(c)
                b.reset_with_control2(BLOCK_LOONG64_BLTU, y, v0)
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                if aux_int_to_int64(v_0.aux_int) != 0 {
                    break
                }
                b.reset(BLOCK_FIRST)
                b.swap_successors()
                return true
            }
            while b.controls[0].op == OP_LOONG64_MOV_VCONST {
                let v_0 = b.controls[0]
                let c = aux_int_to_int64(v_0.aux_int)
                if not (c != 0) {
                    break
                }
                b.reset(BLOCK_FIRST)
                return true
            }
            while b.controls[0].op == OP_LOONG64_NEGV {
                let v_0 = b.controls[0]
                let x = v_0.args[0]
                b.reset_with_control(BLOCK_LOONG64_NEZ, x)
                return true
            }
        }
    }
    return false
}
